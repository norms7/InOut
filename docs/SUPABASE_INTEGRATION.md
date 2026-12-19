# Supabase Integration Readiness

## Current status

The application has real Supabase authentication, PostgREST reads, and RPC-based
outbox writes. It is not yet validated against a Supabase project. No Supabase
project was connected to, and no remote migration was applied.

| Area | Implementation | Remaining verification |
|---|---|---|
| Client configuration | Build-time URL and publishable/legacy anon key; privileged key formats are rejected | Supply approved staging values and verify the resulting build configuration |
| Authentication | Supabase Auth session stored through the secure-storage adapter; registration/sign-in require an active session | Verify signup confirmation settings and auth lifecycle in staging |
| Local writes | SQLite repositories persist data and outbox mutations before network sync | Existing local tests do not prove Android SQLCipher behavior |
| Remote writes | `rpc_sync_batch_v2` processes idempotent batches; transaction and paired-transfer writes use version checks and atomic RPCs | Exercise actual authenticated requests and retry-after-timeout in staging |
| Remote reads | RLS-protected profile/settings and paginated category, wallet, budget, and transaction reads | Verify PostgREST exposure, grants, and row limits in staging |
| Pull cursor | Empty sync RPC supplies a server watermark; pages use a stable ID cursor and fixed upper bound | Exercise pagination and concurrent writes against the staged Data API |
| Database access | Forward-only migration makes policies role-specific and guards ledger mutations behind RPC paths | Reviewed and executed on isolated PostgreSQL 18; Supabase-managed roles/Auth/PostgREST are not reproduced fully |
| Multi-device conflicts | Transaction versions and paired-transfer snapshots are preserved for explicit local resolution | Other entity types do not yet have equivalent user-facing conflict resolution; test simultaneous edits in staging |

## Configuration

`String.fromEnvironment` reads Dart compile-time defines. Flutter does not load
an ignored `.env` file automatically. Use an approved staging URL and a public
client key:

```powershell
flutter run `
  --dart-define=SUPABASE_URL=https://<approved-staging-ref>.supabase.co `
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<staging-publishable-key>
```

For compatibility, `SUPABASE_ANON_KEY` remains accepted when
`SUPABASE_PUBLISHABLE_KEY` is absent. Only a publishable key or legacy `anon`
key is valid. Secret and `service_role` keys must never be supplied to Flutter
or included in an APK. Local development may use HTTP only for loopback or the
Android emulator host (`10.0.2.2`).

If configuration is absent or invalid, sign-in, signup, and password reset fail
with an explicit configuration message. InOut no longer treats those actions as
a successful local preview login.

## Database migration

`supabase/migrations/20261219130000_protect_authenticated_ledger_writes.sql`
is forward-only. It:

- Reasserts RLS and replaces policies with `TO authenticated` ownership checks.
- Revokes `anon`/public table grants and removes direct hard-delete access.
- Blocks authenticated direct transaction writes and direct wallet-balance
  changes; the existing authenticated RPC paths retain atomic ledger access.
- Preserves `SECURITY INVOKER`, version checks, stable mutation IDs, and the
  private schema exclusion from the Data API.

The migration has been executed with all existing migrations against an
isolated local PostgreSQL 18 cluster. SQL checks exercised RLS account
isolation, direct-write rejection, versioned income sync, duplicate mutation
replay, and paired-transfer creation/deletion. This is not a Supabase
integration test: the local cluster used a minimal Auth schema/role fixture and
did not include Supabase Auth, PostgREST, or Realtime.

Do not apply the migration remotely until the user verifies the project
reference and explicitly authorizes staging changes.

## Staging validation checklist

After an approved staging project and key are provided:

1. Verify the project reference, URL, database major version, and migration
   history before applying any migration.
2. Apply migrations only to that staging project and inspect RLS/grants.
3. Sign up/sign in, then create and verify wallet, category, budget, income,
   expense, and transfer records through the app and Data API.
4. Verify transfer legs and wallet totals after duplicate replay and paired
   deletion.
5. Create offline mutations, reconnect, and confirm stable-ID replay and
   server-watermark pull behavior.
6. Interrupt requests after server acceptance and verify the retry does not
   duplicate a record or financial effect.
7. Test a conflict from two devices and confirm both transaction snapshots
   remain resolvable.
8. Test account isolation with two distinct authenticated users.

No staging or production test result is claimed until these actions are
executed against the approved Supabase project.
