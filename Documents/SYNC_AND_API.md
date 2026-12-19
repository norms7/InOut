# InOut — Synchronization Engine & API Specification

SQLite **does not** synchronize automatically with Supabase PostgreSQL. All replication, idempotency, retry scheduling, and conflict handling are explicitly governed by `SyncEngine`.

---

## 1. Hybrid Supabase Integration Strategy

| Capability | Integration Mechanism | Why This Layer Fits Best |
| :--- | :--- | :--- |
| **User Authentication** | `supabase_flutter` (`client.auth.*` -> `/auth/v1/*`) | Handles JWT storage hooks, PKCE/refresh rotation, password reset, and rate-limited auth flows. |
| **Simple CRUD & Delta Reads** | Supabase **PostgREST** (`/rest/v1/*`) | Auto-generated REST endpoints protected by PostgreSQL RLS; supports `updated_at=gt.<watermark>` delta sync. |
| **Atomic Financial Writes & Batch Sync** | **PostgreSQL RPC Functions** (`/rest/v1/rpc/*`, `SECURITY INVOKER`) | Guarantees ACID transactions (e.g., insert transaction + update wallet balance, dual-entry transfers, idempotency check in `processed_mutations`). |
| **Privileged Account Actions** | **Supabase Edge Functions** (`/functions/v1/*`) | Account deletion (`auth.admin.deleteUser`) and consolidated RA 10173 data export require `service_role` on the server—never inside Flutter. |

---

## 2. Synchronization Flowchart

```mermaid
flowchart TD
    Trigger["Trigger:<br/>App Resume · Connectivity Restored · Local Write · Manual Refresh"] --> Guard{"Authenticated &amp;<br/>Internet Reachable?"}
    Guard -- No --> Keep["Retain in sync_queue<br/>Wait for connectivity / next retry window"]
    Guard -- Yes --> Lock{"Acquire single-flight<br/>sync lock"}
    Lock -- Busy --> Exit([Skip / Coalesce])
    Lock -- Acquired --> Recover

    Recover["Recover stale in_flight rows to queued<br/>preserve mutation IDs and payloads"] --> Push
    Push["1. Push Phase: Select sync_queue WHERE status='queued'<br/>AND (next_retry_at IS NULL OR next_retry_at &lt;= now) ORDER BY created_at ASC"] --> HasBatch{"Items in<br/>batch?"}
    HasBatch -- Yes --> CallRPC["POST /rest/v1/rpc/rpc_sync_batch_v2<br/>with client_mutation_id UUIDs"]
    CallRPC --> Resp{"HTTP / RPC Result"}
    Resp -- "Network / 5xx" --> Retry["retry_count++<br/>next_retry_at = now + min(15m, 2^retry * 2s + jitter)"]
    Resp -- "401 Unauthorized" --> Refresh["Attempt refreshSession()<br/>If revoked -> Halt &amp; require login"]
    Resp -- "conflict status" --> Resolve["Preserve local and remote snapshots<br/>hold mutation for user resolution"]
    Resp -- "insufficient_balance" --> KeepLocal["Keep local record and mark mutation failed<br/>do not silently discard it"]
    Resp -- "applied / already_applied" --> Pop["SQLite TX: Delete acknowledged queue item<br/>Update affected local entity sync_status"]
    Pop --> Push

    HasBatch -- No --> Pull["2. Pull Phase: GET delta records WHERE updated_at &gt; last_synced_at"]
    Pull --> Merge["SQLite TX: Upsert server records<br/>(Never overwrite local rows with sync_status='pending')<br/>Save new sync_metadata['last_synced_at']"]
    Merge --> Done([Release Lock &amp; Notify UI Controllers])
```

---

## 3. Required Synchronization Scenarios

1. **Create Expense:** `TransactionRepository` writes the row + updates wallet balance + inserts `sync_queue` in **one SQLite transaction** -> the UI reads local state -> `SyncEngine` invokes `rpc_sync_batch_v2` -> PostgreSQL applies & logs `client_mutation_id` -> the acknowledged local row is marked `synced`.
2. **Create Expense Offline:** Same local SQLite transaction runs cleanly; `ConnectivityService` detects offline, so `sync_queue` holds the mutation (`status = 'queued'`). As soon as connectivity returns, `SyncEngine` pushes automatically.
3. **Transaction Editing:** The local repository atomically reverses the prior wallet effect, applies the edited transaction effect, and updates the durable outbox. Repeated queued edits coalesce under one stable mutation ID; edits are blocked while a mutation is in flight or an unresolved conflict exists. Transfer legs cannot be edited one at a time.
4. **Delete Wallet Offline:** Local wallet deletion is rejected while any live transfer leg uses that wallet. The server RPC repeats this guard under a wallet-row lock; transfer rows must be deleted as a pair first.
5. **Delete Transfer Offline:** One SQLite transaction reverses the source and destination wallet effects, soft-deletes both legs, and enqueues one `transfer_pair/DELETE` mutation containing both transaction IDs and base versions. The server checks both versions and updates both legs and balances atomically.
6. **Sync Fails Halfway:** `processed_mutations` makes confirmed RPC writes idempotent. Local outbox rows retain stable mutation IDs and survive close/reopen; a network timeout after server acceptance has not yet been integration-tested.
7. **Multi-Device Financial Conflict:** Transaction writes use version checks. Conflicting transaction snapshots are retained locally and are not silently replaced. The Profile settings UI offers explicit local/server choices for single-transaction conflicts; linked-transfer conflicts remain blocked until pair-level resolution exists. Wallet balance deltas are applied by the server RPCs, not reconstructed by a reconciliation job.
8. **Account Switching:** Auth transitions wait for an active sync, the sync engine verifies local and authenticated account IDs, and each user opens a distinct local database path. Account switching is covered by local tests but not by multi-device/RLS integration tests.
9. **App Reinstall:** [TODO] Verify how secure-storage key retention and local data restoration behave on supported Android versions before promising encrypted database recovery after reinstall.

---

## 4. API Reference (Postman-Testable)

### Global Headers
- `apikey: {{SUPABASE_ANON_KEY}}`
- `Authorization: Bearer {{ACCESS_TOKEN}}` *(all endpoints except login/signup/recover)*
- `Content-Type: application/json`

### A. Authentication API (`/auth/v1/*`)

| Operation | Method & Endpoint | Request Example | Success (`200`) | Validation & Error Codes |
| :--- | :--- | :--- | :--- | :--- |
| **Register** | `POST /auth/v1/signup` | `{"email":"marco@inout.ph","password":"Str0ng!Pass2026","data":{"full_name":"Marco Reyes"}}` | `{"access_token":"...","refresh_token":"...","user":{"id":"uuid"}}` | `400` bad email; `422` weak password (`< 8` chars) or duplicate email; `429` rate limit |
| **Login** | `POST /auth/v1/token?grant_type=password` | `{"email":"marco@inout.ph","password":"Str0ng!Pass2026"}` | `{"access_token":"...","expires_in":3600,"refresh_token":"...","user":{...}}` | `400` invalid login / unverified email; `429` rate limit |
| **Refresh** | `POST /auth/v1/token?grant_type=refresh_token` | `{"refresh_token":"{{REFRESH_TOKEN}}"}` | Rotated `access_token` + `refresh_token` | `400`/`401` revoked refresh token -> trigger re-login |
| **Password Reset** | `POST /auth/v1/recover` | `{"email":"marco@inout.ph"}` | `{}` (`200` generic to prevent enumeration) | `429` rate limit |
| **Logout** | `POST /auth/v1/logout` | *(Auth header only)* | `204 No Content` | `401` invalid JWT |

### B. Profile & Settings API (PostgREST `/rest/v1/*`)

- **Get Profile & Settings:** `GET /rest/v1/profiles?id=eq.{{USER_ID}}&select=*,user_settings(*)` (`200`, `401`)
- **Update Profile:** `PATCH /rest/v1/profiles?id=eq.{{USER_ID}}` (`Prefer: return=representation`)
  ```json
  { "full_name": "Marco R. Reyes", "initials": "MR" }
  ```
  *Validation:* `full_name` trimmed `1..100` chars (`400`, `401`, `403`).
- **Update Settings:** `PATCH /rest/v1/user_settings?user_id=eq.{{USER_ID}}`
  ```json
  { "dark_mode": true, "notifications_enabled": true, "currency": "PHP (₱)", "hide_balance": false }
  ```

### C. Wallet API (PostgREST + RPC)

- **Delta Fetch Wallets:** `GET /rest/v1/wallets?updated_at=gt.{{LAST_SYNC}}&order=sort_order.asc`
- **Create Wallet:** `POST /rest/v1/wallets` (`Prefer: return=representation`)
  ```json
  {
    "id": "550e8400-e29b-41d4-a716-446655440010",
    "user_id": "{{USER_ID}}",
    "name": "UnionBank",
    "short_name": "UnionBank",
    "account_mask": "•••• 6192",
    "type_label": "ATM / Debit",
    "compact_type_label": "Debit",
    "theme": "unionbank",
    "balance_centavos": 500000,
    "total_received_centavos": 500000,
    "total_spent_centavos": 0,
    "sort_order": 100
  }
  ```
  *Validation:* `theme` in 9 allowed values; `total_* >= 0` (`400`, `409` duplicate UUID).
- **Soft Delete Wallet:** `POST /rest/v1/rpc/rpc_soft_delete_wallet` -> `{"p_client_mutation_id":"uuid","p_wallet_id":"uuid"}` (`422` if last remaining active wallet).
- Wallet deletion is rejected while an active transfer leg uses that wallet.

### D. Transaction & Transfer API (Atomic RPCs & PostgREST)

- **Delta Fetch Transactions:** `GET /rest/v1/transactions?updated_at=gt.{{LAST_SYNC}}&order=tx_date.desc,occurred_at.desc`
- **Upsert Expense / Income:** `POST /rest/v1/rpc/rpc_upsert_transaction`
  ```json
  {
    "p_client_mutation_id": "a7f9c1b2-3d4e-4f5a-8b9c-0d1e2f3a4b5c",
    "p_id": "b1c2d3e4-5f6a-4789-9012-3456789abcdef0",
    "p_wallet_id": "550e8400-e29b-41d4-a716-446655440010",
    "p_category_id": "c3d4e5f6-1111-4222-8333-444455556666",
    "p_title": "Jollibee Bonifacio",
    "p_amount_centavos": 24500,
    "p_type": "expense",
    "p_tx_date": "2026-12-03",
    "p_time_label": "12:40 PM",
    "p_occurred_at": "2026-12-03T12:40:00Z",
    "p_notes": "Lunch combo"
  }
  ```
  *Response (`200`):* `{"status":"applied","transaction":{...},"wallet":{"id":"...","balance_centavos":475500,"version":2}}`  
  *Validation:* `p_amount_centavos > 0`, `p_type IN ('expense','income')`, `wallet_id` & `category_id` owned by `auth.uid()` (`403`, `422`).
- **Delete Transaction:** `POST /rest/v1/rpc/rpc_soft_delete_transaction` -> `{"p_client_mutation_id":"uuid","p_transaction_id":"uuid"}`
- **Delete Transfer Pair:** The app sends one `transfer_pair` + `DELETE` item through `rpc_sync_batch_v2`; the local migration's `rpc_delete_transfer_pair` checks both leg versions, reverses both wallet effects, and records a tombstone so a delayed create cannot resurrect the pair. One-leg transaction deletes of transfer rows are rejected as conflicts.
- **Transfer Between Wallets:** `POST /rest/v1/rpc/rpc_transfer_funds`
  ```json
  {
    "p_client_mutation_id": "d4e5f6a7-1234-4567-89ab-cdef01234567",
    "p_transfer_group_id": "e5f6a7b8-1234-4567-89ab-cdef01234568",
    "p_from_wallet_id": "{{BPI_WALLET_ID}}",
    "p_to_wallet_id": "{{GCASH_WALLET_ID}}",
    "p_out_tx_id": "{{UUID_1}}",
    "p_in_tx_id": "{{UUID_2}}",
    "p_amount_centavos": 150000,
    "p_tx_date": "2026-12-03",
    "p_time_label": "04:30 PM",
    "p_note": "Cash-in for weekly bills"
  }
  ```
  *Validation:* `from != to`, `amount > 0`, source wallet balance >= amount (`422 INSUFFICIENT_BALANCE`).

### E. Category & Budget API (PostgREST `/rest/v1/*`)

- **Create Category:** `POST /rest/v1/categories` -> `{"id":"uuid","user_id":"{{USER_ID}}","name":"Bills","kind":"expense","icon_key":"receipt"}`
- **Upsert Monthly Budget:** `POST /rest/v1/budgets` (`Prefer: resolution=merge-duplicates,return=representation`) -> `{"id":"uuid","user_id":"{{USER_ID}}","category_id":"uuid","period_month":"2026-12","limit_centavos":750000}` (`limit_centavos >= 50000`).
- **Soft Delete Budget/Category:** `PATCH /rest/v1/budgets?id=eq.{{ID}}` -> `{"deleted_at":"2026-12-12T04:36:00Z"}`

### F. Batch Sync & Edge Functions

- **Batch Sync RPC:** `POST /rest/v1/rpc/rpc_sync_batch_v2` -> `{"p_mutations":[...]}` (`max 50` items/batch; returns per-mutation status + `server_time`).
- **Export User Data (Edge Function):** `GET /functions/v1/export-user-data` -> returns JSON/CSV archive of user's data (`200`, `401`).
- **Delete Account (Edge Function):** `DELETE /functions/v1/delete-user-account` -> requires valid JWT + confirmation; removes `auth.users` row via admin client (`200`, `401`, `403`).

### Migration status

`supabase/migrations/004_sync_conflict_protection.sql` and `supabase/migrations/20261219120000_paired_transfer_integrity.sql` are local preparation only. They have not been applied to any database or tested against PostgreSQL. Do not connect or apply them until a dedicated staging project is identified and explicitly approved.
