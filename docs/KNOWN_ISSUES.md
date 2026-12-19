# Known Issues and Verification Gaps

## Blocking before staging

- Existing migrations and the new access-control migration execute on an isolated PostgreSQL 18 fixture, but Supabase-managed Auth, PostgREST grants, and deployed project migration history have not been validated.
- No staging project reference has been supplied or approved. Production access is prohibited.
- No real Supabase network test has simulated a request timeout after the server committed a mutation. Stable IDs and local outbox durability are tested, but remote acknowledgement recovery is not.
- Multi-device simultaneous edits and RLS isolation have only been exercised on an isolated PostgreSQL fixture, not through Supabase Auth or the Data API.
- Transaction and paired-transfer conflicts have versioned resolution. Wallet metadata, categories, budgets, profiles, and settings do not yet have equivalent conflict-resolution UX; do not claim all entity types have conflict-safe multi-device edits.
- Staging credentials/configuration are not available. The app now rejects missing or privileged keys instead of silently authenticating a local preview account.

## Remaining local/device work

- File-backed regression tests use SQLite FFI, not `sqflite_sqlcipher`; actual encrypted database close/reopen, restart recovery, and key-loss behavior need an Android device or emulator.
- The environment has no connected Android device/emulator, so APK install and core mobile workflows remain unverified.
- Transaction and paired-transfer conflicts have explicit local/server choices with local SQLite balance adjustment and stable-ID rebasing. Paired choices are available only for complete matching pairs; PostgreSQL behavior and concurrent-device outcomes remain unverified.
- Transaction editing is covered locally, but server acknowledgement/version behavior under network failures and concurrent edits still requires approved staging validation.
- Android automatic backup is disabled. A secure backup/restore strategy is not implemented.

## Quality

- Re-run `flutter analyze` and record current info-level diagnostics after the reliability changes; do not treat info findings as errors or silently suppress them.
- No PostgreSQL integration test result is claimed.
