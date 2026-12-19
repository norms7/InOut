# InOut — 10-Phase Development Roadmap & Testing Strategy

---

## 1. Phased Implementation Roadmap

### Phase 1 — Backend Foundation & Supabase Setup
- **Objectives:** Provision Supabase project, configure Auth & core Dart domain utilities.
- **Tasks:** Create Supabase project; configure Email/Password Auth, email verification, and password reset URLs; add backend packages to `pubspec.yaml`; create `env_config.dart`, `app_constants.dart`, `money.dart`, `app_exception.dart`, `error_mapper.dart`, `uuid_generator.dart`, `validators.dart`.
- **Files:** `pubspec.yaml`, `lib/config/*`, `lib/core/**`.
- **Expected Output:** Project compiles with `--dart-define=SUPABASE_URL=...` and `--dart-define=SUPABASE_ANON_KEY=...`.
- **Dependencies:** None.
- **Checklist:** [ ] Supabase keys configured via `--dart-define` · [ ] `Money` centavo unit tests pass · [ ] Validators cover all forms.

### Phase 2 — PostgreSQL Database Design
- **Objectives:** Deploy centralized cloud schema, RLS, triggers, and atomic RPCs.
- **Tasks:** Create SQL migrations for `profiles`, `user_settings`, `wallets`, `categories`, `budgets`, `transactions`, `processed_mutations`, indexes, `touch_updated_at_and_version`, `handle_new_user`, RLS policies, and RPCs (`rpc_upsert_transaction`, `rpc_soft_delete_transaction`, `rpc_transfer_funds`, `rpc_soft_delete_wallet`, `rpc_sync_batch`).
- **Files:** `supabase/migrations/001_init_schema.sql`, `002_rls.sql`, `003_rpcs.sql`.
- **Expected Output:** Verified PostgreSQL schema with strict RLS isolation.
- **Dependencies:** Phase 1.
- **Checklist:** [ ] RLS verified with 2 test users · [ ] All `CHECK` constraints active · [ ] RPC idempotency tested.

### Phase 3 — SQLite Local Database
- **Objectives:** Implement AES-256 encrypted local SQLCipher storage and DAOs.
- **Tasks:** Implement `CryptoKeyService`, `SecureStorageService`, `LocalDatabaseManager` (`v1` schema + migrations), update model DTOs (`toSql`/`fromSql`), and build all 6 DAOs (`ProfileDao`, `WalletDao`, `CategoryDao`, `BudgetDao`, `TransactionDao`, `SyncQueueDao`).
- **Files:** `lib/core/security/*`, `lib/models/*`, `lib/data_sources/local/**`.
- **Expected Output:** Encrypted per-user `inout_<user_uuid>.db` supporting ACID local CRUD.
- **Dependencies:** Phase 1, 2.
- **Checklist:** [ ] SQLCipher file encrypted at rest · [ ] Atomic transaction rollback verified · [ ] Migration runner tested.

### Phase 4 — Authentication & Initial Registration
- **Objectives:** Enforce online initial signup/bootstrap and seamless offline subsequent access.
- **Tasks:** Implement `AuthRemoteApi`, `ConnectivityService`, `AuthService`, `AuthRepository`, `AuthController`, `BiometricPinService`; wire `SplashView`, `LoginView`, and `ProfileView` to check session, online requirement on signup, offline grace window, and safe logout.
- **Files:** `lib/data_sources/remote/auth_remote_api.dart`, `lib/services/auth_service.dart`, `lib/services/connectivity_service.dart`, `lib/repositories/auth_repository.dart`, `lib/controllers/auth_controller.dart`, `lib/views/splash_view.dart`, `login_view.dart`, `profile_view.dart`.
- **Expected Output:** Online registration -> cloud + SQLite bootstrap -> offline reopen works without re-login.
- **Dependencies:** Phase 2, 3.
- **Checklist:** [ ] Offline registration blocked cleanly · [ ] Offline launch skips login · [ ] Revoked token re-auth preserves unsynced local data.

### Phase 5 — API Integration
- **Objectives:** Build typed Supabase REST/RPC/Edge API wrappers and Postman suite.
- **Tasks:** Implement `ProfileRemoteApi`, `WalletRemoteApi`, `TransactionRemoteApi`, `BudgetRemoteApi`, `SyncRemoteApi`; deploy Edge Functions `export-user-data` & `delete-user-account`; export Postman collection.
- **Files:** `lib/data_sources/remote/*.dart`, `supabase/functions/**`, `docs/backend/InOut.postman_collection.json`.
- **Expected Output:** Every API endpoint documented and passing in Postman.
- **Dependencies:** Phase 2, 4.
- **Checklist:** [ ] All REST/RPC/Edge requests succeed in Postman · [ ] Error responses mapped cleanly.

### Phase 6 — Repository & Controller Integration
- **Objectives:** Connect existing MVC controllers/views to SQLite Repositories.
- **Tasks:** Implement all domain Repositories + `AnalyticsAggregationService` + `SeedBootstrapService`; refactor `FinanceController` to load from SQLite asynchronously while preserving every existing getter/method signature.
- **Files:** `lib/repositories/*.dart`, `lib/services/analytics_aggregation_service.dart`, `lib/controllers/finance_controller.dart`.
- **Expected Output:** All 10 existing screens render live SQLite data.
- **Dependencies:** Phase 3, 5.
- **Checklist:** [ ] Dashboard, Wallets, Transactions, Stats, Budget, and Profile work from SQLite · [ ] Transfers excluded from spending totals.

### Phase 7 — Offline CRUD Operations
- **Objectives:** Guarantee transaction-safe offline mutations and outbox queuing.
- **Tasks:** Wrap transaction create/edit/delete, paired transfers, and wallet changes in SQLite ACID transactions that update records, maintain integer-centavo wallet balances, and enqueue `sync_queue` entries atomically.
- **Files:** `lib/repositories/*.dart`, `lib/data_sources/local/daos/*.dart`.
- **Expected Output:** Zero-latency offline CRUD across restarts.
- **Dependencies:** Phase 6.
- **Checklist:** [ ] Verify on-device SQLCipher restart for supported expense, transfer, wallet, and budget operations.

### Phase 8 — Synchronization Engine
- **Objectives:** Deliver reliable background two-way sync and conflict resolution.
- **Tasks:** Build `SyncEngine`, `ConflictResolver`, `BackoffPolicy`, and `SyncController`; wire auto-sync on launch, connectivity restoration, and local writes.
- **Files:** `lib/sync/*.dart`, `lib/controllers/sync_controller.dart`.
- **Expected Output:** Offline queues flush automatically; multi-device edits converge cleanly.
- **Dependencies:** Phase 5, 7.
- **Checklist:** [ ] Mid-sync timeout recovery idempotent · [ ] Multi-device offline spends combine accurately.

### Current Local-Reliability Update

- File-backed SQLite tests now cover in-flight recovery after close/reopen, retained retry timing and IDs, duplicate mutation IDs, acknowledgement handling, conflict snapshots, one-cent amounts, insufficient-balance rejection, stable-ID transfer replay, atomic paired transfer deletion, and transaction editing.
- Paired transfer deletion and wallet guards are implemented locally. The forward-only migration `supabase/migrations/20261219120000_paired_transfer_integrity.sql` has not been applied or tested against PostgreSQL.
- The FFI backend is plain SQLite; it does not verify SQLCipher encryption or Android backup behavior on a device.
- The UI supports explicit local/server resolution for single-transaction conflicts; linked-transfer conflicts remain blocked from one-leg resolution. Timeout-after-server-acceptance, multi-device conflict tests, RLS tests, and approved staging validation remain incomplete.

### Phase 9 — Security & Error Handling
- **Objectives:** Harden device storage, logs, offline auth edges, and RA 10173 privacy rights.
- **Tasks:** Integrate `LogSanitizer`, `ErrorMapper`, Android `allowBackup="false"`, cleartext traffic block, and Profile data export / account deletion flows.
- **Files:** `lib/core/errors/*`, `lib/core/security/log_sanitizer.dart`, `android/app/src/main/AndroidManifest.xml`, `ios/Runner/Info.plist`.
- **Expected Output:** Full pre-production security checklist verified.
- **Dependencies:** Phase 4, 8.
- **Checklist:** [ ] Threat tests pass · [ ] Zero secrets/sensitive logs in release build.

### Phase 10 — Testing & Optimization
- **Objectives:** Validate end-to-end reliability and preserve 60fps mobile UI responsiveness.
- **Tasks:** Write unit, DAO, widget, integration, Postman, and multi-device sync tests; verify `EXPLAIN QUERY PLAN` on SQLite queries and ensure sync runs asynchronously without jank.
- **Files:** `test/**`, `integration_test/**`.
- **Expected Output:** Production-ready offline-first Flutter + Supabase application.
- **Dependencies:** Phase 9.
- **Checklist:** [ ] All test suites green · [ ] 0 RLS leaks · [ ] 60fps verified in `--release` profile.

---

## 2. Comprehensive Testing Strategy

| Test Area | Realistic Test Scenario | Expected Result |
| :--- | :--- | :--- |
| **SQLite Transaction Integrity** | Trigger simulated error mid-way through `addTransaction` before updating wallet balance. | SQLite rolls back both insert and balance change; zero partial state. |
| **SQLCipher Encryption** | Extract `inout_<uuid>.db` from test device and open via `sqlite3` CLI without key. | Fails (`file is not a database`); zero cleartext merchant/balance strings. |
| **PostgreSQL & RLS** | User B calls `GET /rest/v1/transactions` & `PATCH /rest/v1/wallets` targeting User A UUID. | Returns `[]` / `0` rows (`403`/`404`); User A records remain private. |
| **Postman Idempotency** | Replay `POST /rest/v1/rpc/rpc_transfer_funds` twice with identical `p_client_mutation_id`. | First call transfers `₱1,500.00`; second returns `already_applied` with no double debit. |
| **Auth Online/Offline** | Try Sign Up offline -> blocked; Sign Up online -> restart app in Airplane Mode. | Offline signup prompts for internet; offline relaunch loads Dashboard without login. |
| **Revoked Session Offline** | Create 2 offline expenses, revoke refresh token in Supabase, reconnect device. | Sync stops, JWT cleared, 2 encrypted local expenses preserved until same user re-authenticates, then synced. |
| **Half-Failed Batch Sync** | Queue 5 mutations, drop network after #2, then reconnect. | #1–#2 stay idempotent (`synced`); #3–#5 retry via backoff and complete cleanly. |
| **Multi-Device Conflict** | Phone A (offline) spends `₱200` on GCash; Phone B (online) spends `₱300`; Phone A reconnects. | Both transactions sync; GCash balance reduces by `₱500` total on both phones. |
| **Account Switching** | User A logs out; User B logs in on the same device. | User B opens isolated `inout_<userB>.db`; zero trace of User A data. |
| **Delete & Reinstall** | Delete wallet offline -> reconnect -> uninstall & reinstall app -> log in again. | Soft-deleted wallet stays deleted; active wallets and centavo totals restore accurately. |
