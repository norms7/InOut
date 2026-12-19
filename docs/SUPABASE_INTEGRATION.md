# Supabase Integration Readiness

## Current status

The application has real Supabase authentication, PostgREST reads, and RPC-based
outbox writes. A debug APK was built locally with the supplied staging
compile-time values. No Supabase project was contacted, no authenticated cloud
request was tested, and no remote migration was applied.

| Area | Implementation | Remaining verification |
|---|---|---|
| Client configuration | Staging URL and publishable key were supplied and used for a local debug build; privileged key formats are rejected | Validate authenticated requests after the staging database is deployed |
| Authentication | Supabase Auth session stored through the secure-storage adapter; registration/sign-in require an active session | Verify signup confirmation settings and auth lifecycle in staging |
| Local writes | SQLite repositories persist data and outbox mutations before network sync | Existing local tests do not prove Android SQLCipher behavior |
| Remote writes | `rpc_sync_batch_v2` processes idempotent batches; transaction and paired-transfer writes use version checks and atomic RPCs | Exercise actual authenticated requests and retry-after-timeout in staging |
| Remote reads | RLS-protected profile/settings and paginated category, wallet, budget, and transaction reads | Verify PostgREST exposure, grants, and row limits in staging |
| Pull cursor | Empty sync RPC supplies a server watermark; pages use a stable ID cursor and fixed upper bound | Exercise pagination and concurrent writes against the staged Data API |
| Database access | Forward-only migration makes policies role-specific and guards ledger mutations behind RPC paths | Reviewed and executed on isolated PostgreSQL 18; Supabase-managed roles/Auth/PostgREST are not reproduced fully |
| Multi-device conflicts | Transaction versions and paired-transfer snapshots are preserved for explicit local resolution | Other entity types do not yet have equivalent user-facing conflict resolution; test simultaneous edits in staging |

## Configuration

`String.fromEnvironment` reads Dart compile-time defines. Flutter does not load
an ignored `.env` file automatically. `.gitignore` excludes `.env*`; no local
configuration file or staging key is committed. Pass only the staging URL and
publishable key as compile-time defines:

```powershell
flutter run `
  --dart-define=SUPABASE_URL=https://<approved-staging-ref>.supabase.co `
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<staging-publishable-key>
```

For an APK, use the same two defines with `flutter build apk --debug`. These
defines are compiled into the app; the publishable key is intentionally public
and is not a service-role credential.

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

## Next steps for staging database deployment

The project URL and publishable key are configured only through local Flutter
build defines. Do not add them to tracked files. The current migration chain
contains six files: `001_init_schema.sql`, `002_rls.sql`, `003_rpcs.sql`,
`004_sync_conflict_protection.sql`,
`20261219120000_paired_transfer_integrity.sql`, and
`20261219130000_protect_authenticated_ledger_writes.sql`.

Before any remote change, the project owner should:

1. Verify the staging project reference and URL in the Supabase Dashboard and
   check its PostgreSQL major version. `supabase/config.jsonc` currently
   specifies local PostgreSQL 17; align local validation to the staging version.
2. Authenticate the Supabase CLI locally with a scoped token. Never share that
   token, a database password, or a secret/service-role key.
3. Link the CLI to the staging project, then inspect applied migration history
   and pending SQL:

   ```powershell
   supabase link --project-ref <staging-project-ref>
   supabase migration list --linked
   supabase db push --dry-run --linked
   ```

4. Review the dry-run carefully. If the remote history is empty, the CLI may
   propose all six migrations, not only the newest one. Do not use
   `--include-all` or repair migration history to bypass a mismatch. Reconcile
   any pre-existing schema/history deliberately.
5. Obtain explicit authorization before running
   `supabase db push --linked`. No remote migration has been applied by this
   task.
6. After an approved deployment, verify RLS and grants, then run authenticated
   staging checks for signup/sign-in, CRUD, outbox retry, transfers, duplicate
   replay, and account isolation. Use disposable staging accounts and data.

No staging or production test result is claimed until these actions are
executed against the approved Supabase project.
