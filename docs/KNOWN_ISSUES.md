# Known Issues and Verification Gaps

## Blocking before staging

- `supabase/migrations/004_sync_conflict_protection.sql` and `supabase/migrations/20261219120000_paired_transfer_integrity.sql` have not been executed against PostgreSQL. Migration syntax, RLS interaction, concurrency behavior, and RPC permissions need validation in an approved staging project.
- No staging project reference has been supplied or approved. Production access is prohibited.
- No real network test has simulated a request timeout after the server committed a mutation. SQLite queue durability and stable retry IDs are tested locally, but server acknowledgement recovery is not.
- Multi-device simultaneous edit/conflict behavior and RLS account isolation have not been tested against PostgreSQL.

## Remaining local/device work

- File-backed regression tests use SQLite FFI, not `sqflite_sqlcipher`; actual encrypted database close/reopen, restart recovery, and key-loss behavior need an Android device or emulator.
- The environment has no connected Android device/emulator, so APK install and core mobile workflows remain unverified.
- Transaction and paired-transfer conflicts have explicit local/server choices with local SQLite balance adjustment and stable-ID rebasing. Paired choices are available only for complete matching pairs; PostgreSQL behavior and concurrent-device outcomes remain unverified.
- Transaction editing is covered locally, but server acknowledgement/version behavior under network failures and concurrent edits still requires approved staging validation.
- Android automatic backup is disabled. A secure backup/restore strategy is not implemented.

## Quality

- Re-run `flutter analyze` and record current info-level diagnostics after the reliability changes; do not treat info findings as errors or silently suppress them.
- No PostgreSQL integration test result is claimed.
