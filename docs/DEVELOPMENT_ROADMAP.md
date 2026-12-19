# InOut Development Roadmap

## Current Milestone: Local Reliability Before Staging

| Priority | Work | Status |
|---|---|---|
| P0 | File-backed SQLite outbox recovery, retry persistence, duplicate-ID protection | Implemented; targeted tests pass |
| P0 | Atomic paired-transfer deletion and wallet-deletion guard | Implemented locally; PostgreSQL migration prepared but not applied |
| P0 | Integer-centavo transaction and transfer balance coverage | Implemented; targeted persistence tests pass |
| P0 | Safe single-transaction editing with atomic wallet and outbox updates | Implemented locally; repository, controller, and widget tests pass |
| P1 | SQLCipher restart/replay on an Android device | Blocked: no Android device or emulator is available in this environment |
| P1 | Timeout-after-server-acceptance and simultaneous multi-device tests | Blocked: requires an isolated, approved staging backend |
| P1 | Conflict-resolution interface | Implemented locally for transactions and atomic transfer pairs; staging behavior remains unverified |
| P1 | PostgreSQL/RLS validation of both prepared migrations | Blocked pending approved staging project identity and authorization |
| P2 | Android install/runtime validation | Not Started; no Android device/emulator is connected |
| P2 | Release APK and release-security evidence | Not Started; staging and device validation remain prerequisites |

## Financial and Data-Safety Invariants

- PHP is stored and calculated as integer centavos.
- Income and expense changes affect only their selected wallet.
- Transfers are linked dual-entry rows; pair deletion reverses both wallet effects and does not change overall income or expense totals.
- Locally accepted mutations and outbox entries are committed in the same SQLite transaction.
- Replayed mutation IDs must not replace prior outbox payloads or apply a transfer balance effect twice.
- Transaction conflicts preserve both snapshots and are not resolved with silent last-write-wins.
- Transfer conflict choices require matching, complete two-leg snapshots. Pair deletion rebases both versions; choosing the server pair applies both records and wallet effects in one local transaction.
- No Supabase project has been connected to or modified. Do not apply migrations before project identity verification and explicit approval.

## Next Eligible Work

1. Validate pair-conflict and migration behavior against PostgreSQL only after receiving an approved staging project reference.
2. Run SQLCipher close/reopen and APK install/core-flow checks on a supported Android device or emulator.
3. Validate timeout replay, RLS, and simultaneous multi-device edits in approved staging.
