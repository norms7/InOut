# Test Report

## Targeted tests run during implementation

- `flutter test test/data_sources/local/daos/sync_queue_dao_sqlite_test.dart`: passed (3 tests).
- `flutter test test/repositories/transaction_repository_test.dart test/controllers/finance_controller_test.dart test/data_sources/local/daos/sync_queue_dao_sqlite_test.dart`: passed (14 tests before the final stable-ID collision assertion was added).

## Final verification

- Full `flutter test`: passed (61 tests), including atomic paired-transfer conflict resolution and UI coverage.
- `flutter analyze`: 56 info-level diagnostics; zero warnings and zero errors. The command exits nonzero because the repository reports info diagnostics.
- `git diff --check`: passed (exit code 0).
- `flutter build apk --debug`: passed; output at `build/app/outputs/flutter-apk/app-debug.apk`.
- PostgreSQL/Supabase integration tests: not run; migrations were not applied.
- SQLCipher device restart/install tests: not run; no Android device or emulator is connected.

## Notes

The SQLite restart tests use `sqflite_common_ffi` with a temporary local database file. They prove persistence and DAO/repository behavior on SQLite, not SQLCipher encryption or Supabase/PostgreSQL behavior.

Paired-transfer conflict tests use file-backed local SQLite and fixtures. They do not validate PostgreSQL migration execution, server-side locking/version behavior, RLS policies, or simultaneous device edits.

The full test suite is local-only. It does not validate production SQLCipher key storage, PostgreSQL migration execution, RLS policies, server-side conflict handling, or real network timeout-after-acceptance behavior.
