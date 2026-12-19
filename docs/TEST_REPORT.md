# Test Report

## Final verification — staging configuration preparation

- Full `flutter test` without Supabase defines: passed (74 tests), including fail-closed login/configuration coverage.
- `flutter test test/config/env_config_test.dart` with the supplied staging compile-time defines: passed (4 tests).
- `flutter analyze`: 55 info-level diagnostics, zero warnings, and zero errors. The command exits nonzero because info-level diagnostics remain.
- `dart analyze lib/data_sources/remote/supabase_client_provider.dart`: passed with no issues.
- `git diff --check`: passed (exit code 0).
- `flutter build apk --debug` with `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` supplied using `--dart-define`: passed; output at `build/app/outputs/flutter-apk/app-debug.apk`.
- The existing `.env` is ignored by `.gitignore` and is not tracked. Flutter does not load it automatically; no local config file or staging key was added to tracked files.
- Checked-in migrations, including `20261219130000_protect_authenticated_ledger_writes.sql`, were executed against an isolated local PostgreSQL 18 instance. Local checks covered account row isolation, rejection of direct ledger writes, versioned income sync and duplicate replay, atomic transfer balances, and paired deletion.
- Supabase Auth, Data API/RPC, network retry, SQLCipher device restart, and multi-device integration tests: not run.
- No Supabase project was contacted and no remote migration was applied.

## Notes

SQLite restart tests use `sqflite_common_ffi` with a temporary local database file. They prove persistence and DAO/repository behavior on SQLite, not SQLCipher encryption.

The PostgreSQL fixture used a minimal Auth schema/role setup. It does not reproduce Supabase-managed Auth, PostgREST, Realtime, or project privileges and is not evidence that Supabase integration passed.

## Ledger security migration regression — PostgreSQL 17.12

- `flutter test`: passed (74 tests).
- `flutter analyze`: 55 info-level diagnostics, zero warnings, and zero errors;
  exited nonzero because informational diagnostics remain.
- `git diff --cached --check`: passed for the nine reviewed files before commit.
- Applied all six repository migrations to a fresh local PostgreSQL 17.12
  cluster using `supabase/tests/fixtures/local_auth.sql`.
- Executed `supabase/tests/ledger_security_regression.sql`: passed.
- Covered authenticated and anonymous forged-receipt rejection; authenticated
  private-schema/RPC boundaries; cross-account RLS and wallet-delete
  authorization; restricted wallet columns with metadata updates still allowed;
  wallet tombstone UPSERT rejection for the last-wallet and active-transfer
  cases; failed mutation receipt absence and rollback of a partially processed batch;
  successful/idempotent transaction sync; transfer balances and paired delete;
  active-transfer wallet-delete rejection; valid wallet tombstoning; and
  last-wallet protection.
- No hosted Supabase connection or remote schema/data change was made.
- This is not a Supabase integration test; the local fixture does not implement
  Supabase Auth, PostgREST, Realtime, or managed project privileges.
