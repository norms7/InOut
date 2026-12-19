# Test Report

## Final verification — Supabase integration preparation

- Full `flutter test`: passed (73 tests).
- `flutter analyze`: 55 info-level diagnostics, zero warnings, and zero errors. The command exits nonzero because info-level diagnostics remain.
- `git diff --check`: passed (exit code 0).
- `flutter build apk --debug`: passed; output at `build/app/outputs/flutter-apk/app-debug.apk`.
- Checked-in migrations, including `20261219130000_protect_authenticated_ledger_writes.sql`, were executed against an isolated local PostgreSQL 18 instance. Local checks covered account row isolation, rejection of direct ledger writes, versioned income sync and duplicate replay, atomic transfer balances, and paired deletion.
- Supabase Auth, Data API/RPC, network retry, SQLCipher device restart, and multi-device integration tests: not run.
- No Supabase project was contacted and no remote migration was applied.

## Notes

SQLite restart tests use `sqflite_common_ffi` with a temporary local database file. They prove persistence and DAO/repository behavior on SQLite, not SQLCipher encryption.

The PostgreSQL fixture used a minimal Auth schema/role setup. It does not reproduce Supabase-managed Auth, PostgREST, Realtime, or project privileges and is not evidence that Supabase integration passed.
