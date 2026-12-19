# Implementation Progress

## Local Reliability Milestone

### File-backed SQLite recovery
- **Status:** Implemented; targeted tests pass.
- **Changes:** Added a test-only SQLite FFI backend; verified close/reopen recovery for in-flight queue entries, retry windows, stable IDs, transaction persistence, and conflict-snapshot preservation when a duplicate ID is enqueued.
- **Files:** `test/support/sqlite_test_database.dart`, `test/data_sources/local/daos/sync_queue_dao_sqlite_test.dart`, `lib/data_sources/local/daos/sync_queue_dao.dart`, `pubspec.yaml`, `pubspec.lock`.
- **Risk:** FFI tests use plaintext SQLite and do not prove SQLCipher restart or key-storage behavior on Android.

### Paired transfer integrity
- **Status:** Implemented locally; PostgreSQL behavior is not verified.
- **Changes:** Pair deletion reverses both cached wallets, soft-deletes both transaction legs, and enqueues one versioned pair delete. Duplicate local transfer creation with stable IDs returns the original pair. Wallet deletion is rejected while a live transfer leg exists. A forward-only SQL migration adds version checks, tombstones, row locking, conflict snapshots, and database guards.
- **Files:** `lib/data_sources/local/daos/transaction_dao.dart`, `lib/repositories/transaction_repository.dart`, `lib/repositories/wallet_repository.dart`, `lib/controllers/finance_controller.dart`, `lib/widgets/transaction_detail_sheet.dart`, `supabase/migrations/20261219120000_paired_transfer_integrity.sql`.
- **Tests:** `test/repositories/transaction_repository_test.dart`, `test/controllers/finance_controller_test.dart`.
- **Risk:** The migration was executed on isolated PostgreSQL during the Supabase preparation milestone, but not against Supabase-managed Auth, PostgREST, or a staged project.

### Existing security and account safeguards
- **Status:** Existing implementation retained; local tests and configuration reviewed.
- **Evidence:** Per-user SQLCipher path/key, secure-storage-backed key generation, fail-closed offline session restoration, account transition barrier, `android:allowBackup="false"`, and data-extraction exclusion rules.
- **Risk:** Device-level SQLCipher/backup behavior and Supabase-managed cross-device RLS remain unverified; an isolated PostgreSQL fixture provides only partial RLS evidence.

### User-facing transaction conflict resolution
- **Status:** Implemented locally for single transactions; staging behavior is unverified.
- **Changes:** Profile settings now displays saved local/server transaction snapshots and requires confirmation before choosing a version. Keeping local rebases the existing stable mutation ID to the saved server version and retries it. Choosing the server applies the integer-centavo wallet delta in the same SQLite transaction and retains the resolved snapshots. Choices that would create a negative balance roll back. Linked transfers are explicitly left unresolved rather than changed one leg at a time.
- **Files:** `lib/models/transaction_conflict_model.dart`, `lib/data_sources/local/daos/sync_queue_dao.dart`, `lib/data_sources/local/daos/transaction_dao.dart`, `lib/repositories/transaction_repository.dart`, `lib/controllers/finance_controller.dart`, `lib/views/profile_view.dart`, `lib/widgets/transaction_conflict_card.dart`, and the repository/widget tests.
- **Tests:** File-backed SQLite tests cover local rebase, remote apply across wallets and transaction types, remote tombstones/absence, negative-balance rollback, account mismatch, and transfer blocking. Widget tests cover the version comparison and supported/unsupported actions.
- **Risk:** Server-side mutation semantics, concurrent edits, and PostgreSQL acknowledgement/retry behavior remain unverified without approved staging.

### Paired-transfer conflict resolution
- **Status:** Implemented locally; full Flutter verification passed; PostgreSQL behavior remains unverified.
- **Changes:** Open transfer-pair conflicts now load both local legs and both server snapshot legs. The UI offers only whole-pair choices when each side has matching IDs, one expense and one income leg, equal positive centavo amounts, distinct wallets, and consistent deletion state. Keeping the local deletion rebases both leg versions on the same mutation ID; if the server pair is already deleted, local legs are marked synchronized without a redundant retry. Choosing the server pair adjusts both cached wallet effects and replaces both legs in one SQLite transaction. Incomplete, mismatched, or malformed remote pairs remain visible and unresolved.
- **Files:** `lib/models/transaction_conflict_model.dart`, `lib/data_sources/local/daos/sync_queue_dao.dart`, `lib/repositories/transaction_repository.dart`, `lib/views/profile_view.dart`, `lib/widgets/transaction_conflict_card.dart`, and the repository/widget tests.
- **Tests:** Covers rebase of both versions, server-pair application and balance totals, already-deleted server pairs, incomplete snapshots, and no one-leg UI actions.
- **Risk:** RPC and PostgreSQL transfer-pair behavior were exercised on isolated PostgreSQL; Supabase-managed RPC permissions and races with simultaneous device edits remain unverified.

### Transaction editing
- **Status:** Implemented locally; full Flutter suite and debug APK build pass.
- **Changes:** Single transactions can be edited from transaction details. Repository updates reverse the old wallet effect, apply the new integer-centavo effect, and update the transaction/outbox atomically. Repeated queued edits reuse one stable mutation ID; edits are rejected while the mutation is in flight or an unresolved conflict exists. Transfer legs do not expose one-sided editing.
- **Tests:** Repository coverage verifies wallet/type/amount changes, insufficient-balance rollback, queued edit coalescing, and in-flight/conflict blocking. Controller and widget tests verify balance recalculation, edit form initialization/save, detail-sheet edit actions, and transfer edit suppression.
- **UI correction:** The transaction detail bottom sheet now scrolls on constrained screens instead of overflowing.
- **Risk:** Acknowledgement version semantics and edits under real network retries still require approved staging validation.

### Sync acknowledgement state transitions
- **Status:** Implemented locally; file-backed SQLite tests pass.
- **Changes:** Acknowledgement application now uses a focused transactional helper. Confirmed writes only clear the acknowledged mutation; local entities remain pending while any queued/in-flight mutation for that entity remains. Final transaction acknowledgement advances its local version. Conflicts preserve both snapshots and remain pending for resolution; insufficient-balance rejections keep the local transaction and permanently fail only the mutation.
- **Tests:** File-backed SQLite tests cover `applied`/`already_applied`, later queued mutations, conflict snapshot persistence, and insufficient-balance rejection.
- **Risk:** End-to-end RPC, server commit followed by client timeout, and concurrent-device outcomes require approved staging validation.

## Current blockers

- A dedicated staging project URL and publishable key are available and were used only for a local configured APK build. No remote connection or migration application was performed.
- No Android device/emulator is connected.
- Linked-transfer conflicts are preserved but cannot be resolved through the single-transaction interface.

## Supabase Integration Preparation

### Client configuration and authentication
- **Status:** Implemented locally; targeted tests pass.
- **Changes:** Supports the preferred `SUPABASE_PUBLISHABLE_KEY` and the legacy `SUPABASE_ANON_KEY`; validates HTTPS/local-development URLs and rejects secret/service-role keys. Missing configuration no longer creates a successful local preview login. Signup and sign-in require an active Supabase session.
- **Files:** `lib/config/env_config.dart`, `lib/data_sources/remote/supabase_client_provider.dart`, `lib/controllers/auth_controller.dart`, `lib/services/auth_service.dart`, `lib/views/login_view.dart`.
- **Risk:** The staging values were used in a local build, but no actual Supabase Auth or database request was made. Staging authentication still needs a test account and remote validation.

### Server-bounded and paginated delta pulls
- **Status:** Implemented locally; focused tests pass.
- **Changes:** Sync requests a server watermark after outbox push, bounds all delta tables to that timestamp, and uses stable ID-keyset pages of 500 rows to avoid the PostgREST row cap. A pending local category is no longer overwritten during pull.
- **Files:** `lib/data_sources/remote/remote_pagination.dart`, remote wallet/category/budget/transaction and sync APIs, `lib/sync/sync_engine.dart`, `lib/data_sources/local/daos/category_dao.dart`.
- **Tests:** Covers >1000 paginated rows, cursor progress, server watermark validation, and preserving pending local categories.
- **Risk:** Real PostgREST pagination and concurrent updates still need approved staging validation.

### RLS and ledger-write migration
- **Status:** Implemented; all six migrations and the new regression suite pass on isolated PostgreSQL 17.12; not applied remotely.
- **Changes:** Authenticated users cannot INSERT mutation receipts or access private RPC helpers. Wallet UPDATE grants now permit metadata only, not deletion markers, balances, ownership, or versions. The batch sync endpoint rejects wallet UPSERT tombstones so deletions must use the safe DELETE/RPC path. Trusted sync/transfer/pair-delete/wallet-delete RPC entry points use pinned-search-path `SECURITY DEFINER` execution; their existing `auth.uid()` ownership checks remain in the write path.
- **Files:** `supabase/migrations/001_init_schema.sql`, `supabase/migrations/002_rls.sql`, `supabase/migrations/20261219130000_protect_authenticated_ledger_writes.sql`, `supabase/tests/fixtures/local_auth.sql`, `supabase/tests/ledger_security_regression.sql`, and the four requested integration/security documents.
- **Local database checks:** Verified authenticated and anonymous receipt-forgery denial, private helper denial, RLS isolation, unauthorized cross-account and direct wallet deletion denial, rejected batch wallet-tombstone UPSERTs, allowed metadata changes, no receipt after rejected writes, transaction rollback after a partially processed failing batch, successful and duplicate transaction sync, transfer pair balances and paired deletion, active-transfer protection, valid wallet tombstoning, and last-wallet protection.
- **Flutter verification:** Full suite passed (74 tests). `flutter analyze` reported 55 info-level diagnostics, zero warnings, and zero errors; the command exits nonzero because info diagnostics remain.
- **Risk:** The local Auth fixture is intentionally minimal and does not reproduce Supabase Auth, PostgREST, managed grants, or remote settings. Remote migration and staging validation remain blocked on explicit authorization.

### Remaining entity conflict handling
- **Status:** Not complete.
- **Risk:** Versioned transaction/transfer conflict handling is implemented, but wallet metadata, categories, budgets, profile, and settings lack matching conflict-resolution UX and have not been validated for simultaneous multi-device edits.
