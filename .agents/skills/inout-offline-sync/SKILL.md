---
name: inout-offline-sync
description: Design, implement, debug, or test InOut's offline-first data layer and synchronization between local SQLite and Supabase PostgreSQL. Use when changing local persistence, sync queues, retries, conflict handling, account switching, deletions, or multi-device data consistency.
---

# InOut Offline-First Data and Synchronization

## Mission

Protect user-created financial records while allowing InOut to work without a network connection. SQLite is the source used by the mobile UI for local reads and writes; Supabase PostgreSQL is the cloud synchronization target. Preserve the repository's existing architecture where it is sound. Do not replace a working data layer or introduce a new synchronization framework without evidence that it is needed.

This skill is guidance, not permission to make destructive changes. Never drop tables, clear user data, reset a database, rewrite migrations, or modify production resources without explicit authorization.

## Activate this skill when

- Adding or changing SQLite tables, DAOs, repositories, or local migrations.
- Adding or changing Supabase persistence or synchronization.
- Implementing pending writes, retries, deletes, conflict resolution, or sync status.
- Handling offline sign-in/session behavior, logout, or account switching.
- Investigating duplicate, missing, stale, or cross-account records.
- Changing any feature that writes data while offline, especially wallets or transactions.

## Required discovery before editing

1. Inspect the actual project structure, dependency versions, state-management approach, database package, Supabase client setup, repositories, models, migrations, and tests.
2. Trace one existing record end-to-end: UI → domain/business logic → repository → SQLite → synchronization → Supabase → pull/refresh.
3. Identify the authoritative schema and current sync behavior. Do not assume that suggested tables, columns, status names, or architectural patterns already exist.
4. Check `git status` and preserve uncommitted user work.
5. Read `.github/copilot-instructions.md` and any relevant neighboring skills.
6. Write a short impact plan naming the files, schema changes, migration implications, and tests before making broad changes.
7. If the existing design is incomplete, describe the gap and recommend the smallest safe change. Do not silently invent a data model.

## Core invariants

- A locally accepted write must survive app restart and temporary network loss.
- A sync retry must not create a duplicate cloud record or duplicate financial effect.
- Data belonging to one signed-in account must never be displayed or uploaded as another account's data.
- A server acknowledgement must be verified before a local operation is marked synchronized.
- A failed or interrupted synchronization must leave enough durable state to resume safely.
- The UI must distinguish local/pending, synchronized, and failed states where the product displays sync status.
- Transfers and other multi-record financial operations must remain logically atomic; coordinate with `inout-financial-integrity`.
- Do not use the device clock alone as a trusted ordering or authorization mechanism.

## Design and implementation workflow

### 1. Keep persistence behind repository boundaries

- Keep widgets and presentation code independent of SQLite and Supabase details.
- Reuse the current repository/use-case/state-management patterns unless they are demonstrably unsuitable.
- Keep local persistence and remote API concerns in their respective data implementations.
- Use typed models and explicit mapping between domain objects, SQLite rows, and Supabase payloads.
- Avoid passing raw maps or database clients across feature boundaries.

### 2. Make local writes durable first

For an offline-capable user action:

1. Validate the input and business rules.
2. Persist the local domain change and any required sync/outbox record in one SQLite transaction.
3. Commit the local transaction.
4. Update the UI from local persisted state.
5. Attempt synchronization only when a valid network and authenticated session are available.
6. If remote synchronization fails, preserve the local change and pending state; show a useful retry/error state without discarding user input.

Never perform a network request while holding a SQLite transaction open. Keep transactions short.

### 3. Durable synchronization queue / outbox

Inspect whether the project already has a queue, dirty flag, or equivalent mechanism before adding another one.

If a queue is needed, design it around the existing schema and document the chosen fields. A robust design commonly needs:

- A stable operation identifier (UUID or equivalent).
- The affected entity identifier and entity type.
- The owning authenticated user identifier.
- The operation type (create/update/delete) or a similarly explicit change representation.
- A durable payload or a reliable way to reconstruct it.
- Creation/update metadata and retry state.
- A bounded attempt count or retry metadata.
- A lease/claim mechanism or equivalent protection against two workers processing the same operation concurrently.
- A last error suitable for diagnostics that does not expose secrets or sensitive financial details.

Do not copy this list mechanically. Choose the smallest structure that provides crash recovery and idempotency.

### 4. Idempotency and duplicate prevention

- Generate stable IDs before a record is first synchronized, preferably UUIDs generated on the client when compatible with the existing schema.
- Reuse the same entity and operation IDs for every retry. Never generate a new ID merely because a request timed out.
- Enforce uniqueness at the database level where the model requires it.
- Use Supabase upsert or a server-side operation only when its conflict target and semantics are explicit and safe.
- A timeout is an unknown outcome, not proof that the server rejected the write. Reconcile by stable ID or operation ID before retrying a potentially non-idempotent operation.
- Never implement a transfer or other multi-row operation as unrelated, independently retryable inserts unless the server model guarantees atomicity and idempotency.

### 5. Synchronization ordering and pull strategy

- Define and document push/pull ordering for dependent records.
- Ensure parent records exist before dependent child records are uploaded, or use a schema/strategy that safely handles dependencies.
- Use stable pagination and a reliable server-side cursor/watermark for incremental pulls where practical.
- Do not rely solely on a device-generated `updated_at` value to detect all remote changes.
- Account for deletions with tombstones or another explicit synchronization-safe mechanism. Do not physically delete local information before the deletion is safely represented for cloud synchronization.
- Make pull operations repeatable. Reprocessing the same remote page must not duplicate local rows.
- Avoid downloading all user data on every app launch when a safe incremental method exists.

### 6. Conflict resolution

Before implementing conflict resolution, identify which fields can legitimately be edited on multiple devices and whether concurrent edits are expected.

- Document the conflict policy per entity or field group.
- Do not silently apply last-write-wins to financial records without explaining its consequences.
- Prefer explicit version/revision checks or server-confirmed updates where concurrent edits could overwrite user data.
- For conflicts that cannot be resolved safely, preserve both the local pending change and the latest remote value, surface a recoverable conflict, and avoid silent data loss.
- Treat deletions as conflicts when a device may have edited a record after another device deleted it.
- Test clock skew and out-of-order requests.

### 7. Retry and worker reliability

- Use bounded exponential backoff with jitter where appropriate; do not spin in a tight retry loop.
- Retry transient network, timeout, and server errors. Do not blindly retry permanent validation or authorization failures.
- Recover operations left in a processing/claimed state after app termination or worker crash.
- Prevent multiple simultaneous sync workers from processing the same operation unless the design is explicitly concurrency-safe.
- Respect app lifecycle and battery/network constraints. Do not create a complex background scheduler unless the product genuinely requires it.
- Provide manual retry or next-attempt behavior where appropriate.

### 8. Authentication and account isolation

- New account registration requires an online connection.
- Offline access is limited to data previously and legitimately cached for that account.
- Do not treat a cached session as authorization for cloud calls; the server must still validate the session.
- Scope local records and pending operations to the authenticated account.
- On account switch, prevent the previous account's data from appearing in the new account's UI or being synchronized under the new account.
- On logout, define behavior for unsynchronized data explicitly. Do not silently upload it as another user, silently delete it, or silently transfer ownership.
- If offline logout is supported, ensure local account separation and a clear re-authentication requirement before cloud sync resumes.
- Enforce ownership again in PostgreSQL with RLS; client-side filters are not security controls.

### 9. Schema and migration safety

- Use versioned SQLite migrations and version-controlled Supabase migrations.
- Make migrations forward-safe and test them against a copy or disposable development/staging database.
- Never edit an already-applied migration to change deployed schema history; add a new migration.
- Preserve existing user data and include a migration/backfill plan when adding required fields.
- Do not reset staging or production as a shortcut.
- Keep local and cloud schema mappings explicit and tested.

## Observability and user experience

- Report sync state accurately; never show success before server confirmation when the UI means cloud-synchronized.
- Avoid logging tokens, passwords, full transaction payloads, or sensitive personal data.
- Log operation IDs, entity types, outcome categories, and safe diagnostic metadata where useful.
- Make offline mode, pending changes, and recoverable failures understandable without exposing implementation jargon.
- Do not block local reads because the network is unavailable.

## Required tests

Add or update tests at the appropriate layers. At minimum, cover:

1. Local create/update/delete persists after repository recreation or app restart simulation.
2. A local write is saved together with its pending sync representation atomically.
3. Replaying the same operation does not create duplicate cloud or local records.
4. A request timeout after server acceptance is reconciled safely.
5. A failed sync remains pending and can be retried.
6. A crash/worker restart recovers operations left in progress.
7. Pulling the same remote changes twice is idempotent.
8. Tombstones propagate and do not resurrect deleted records.
9. Concurrent edits follow the documented conflict policy.
10. One account cannot read or synchronize another account's cached records.
11. Logout/account switch handles pending operations safely.
12. Network loss during a transfer does not create an incomplete or duplicated financial effect; coordinate with `inout-financial-integrity`.
13. SQLite and Supabase migrations preserve existing data.

Use fakes/mocks for isolated unit tests and a disposable local/staging backend for integration/RLS tests. Do not run destructive tests against production.

## Completion checklist

Before declaring work complete, report:

- Existing behavior and files inspected.
- Architecture and synchronization flow changed (if any).
- Migration files added and how they were tested.
- Conflict and retry policy implemented.
- Account-isolation and RLS evidence.
- Tests actually executed and their results.
- Known limitations and unresolved risks.

Never claim offline reliability, idempotency, or account isolation without tests that exercise those properties.
