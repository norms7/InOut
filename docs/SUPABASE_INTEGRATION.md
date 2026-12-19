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
| Database access | Forward-only migration makes policies role-specific, limits wallet updates to metadata, and keeps ledger writes and mutation receipts behind trusted RPCs | Executed with regressions on isolated PostgreSQL 17.12; Supabase-managed Auth/PostgREST are not reproduced fully |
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
- Removes authenticated and anonymous INSERT access and the INSERT policy on
  `processed_mutations`; authenticated users retain owner-scoped SELECT only.
- Restricts direct wallet UPDATE to metadata columns, withholding access to
  `deleted_at`, balances, ownership, and version fields. Wallet tombstoning
  remains available through the ownership-checked wallet-deletion RPC, which
  protects the final wallet and rejects active transfer legs.
- Rejects wallet UPSERT sync mutations carrying a non-null `deleted_at`, so a
  client cannot route around safe deletion by using the general batch endpoint.
  Wallet deletion syncs must use the dedicated DELETE operation and RPC.
- Blocks authenticated direct transaction writes and direct wallet-balance
  changes; the sync, transfer, paired-transfer-delete, and wallet-delete RPC
  entry points use a pinned `pg_catalog` search path and trusted
  `SECURITY DEFINER` execution to perform their atomic writes. Their call
  chain continues to bind mutations to `auth.uid()`.
- Revokes client access to the private schema and its helper functions.

All six migrations were applied to a fresh, isolated PostgreSQL 17.12 cluster.
`supabase/tests/ledger_security_regression.sql` passed using the local-only
fixture in `supabase/tests/fixtures/local_auth.sql`. It verifies authenticated
and anonymous receipt-forgery rejection, RPC authorization and account
isolation, private-schema denial, wallet protected-column denial and safe
metadata updates, cross-account deletion rejection, rejected wallet UPSERT
tombstones for last-wallet and active-transfer cases, rollback of partially
processed batches, failed-write receipts, legitimate duplicate replay,
transfer pair balances/deletion, active-transfer wallet deletion blocking,
successful wallet tombstoning, and last-wallet protection.

The fixture implements only the Auth roles, user table, and `auth.uid()` needed
for these checks. This is local PostgreSQL evidence, not a Supabase integration
test: it does not reproduce Supabase Auth, PostgREST, Realtime, managed grants,
or project-specific configuration.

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
