---
name: inout-financial-integrity
description: Implement, review, or test InOut financial domain rules, including PHP money precision, wallet balances, income, expenses, transfers, budgets, transaction edits/deletes, and financial analytics. Use whenever code or schema changes can affect a user's recorded money or balance.
---

# InOut Financial Integrity

## Mission

Keep InOut's recorded money mathematically correct, explainable, and consistent across Flutter, SQLite, and Supabase PostgreSQL. InOut is a manual personal-finance tracker, not a bank, payment processor, or source of verified bank balances. Treat all user-entered financial records as sensitive and potentially important.

Preserve the actual project architecture and business rules where they are sound. This skill does not authorize destructive database changes, production writes, or broad refactors.

## Activate this skill when

- Creating or modifying transactions, wallets, categories, or budgets.
- Changing balance calculations, statistics, summaries, or reports.
- Implementing transfers between wallets.
- Editing, deleting, restoring, or importing financial records.
- Changing SQLite/PostgreSQL monetary columns or constraints.
- Changing sync behavior that affects financial records.
- Debugging any mismatch between transaction history and displayed balances.

## Required discovery before editing

1. Inspect actual Dart models, value types, repositories, services/use cases, state management, SQLite schema/migrations, Supabase schema/migrations, and tests.
2. Trace how the application currently represents money, transaction types, wallet ownership, transfer relationships, timestamps, and balances.
3. Determine whether balances are derived from transactions, stored as snapshots, or maintained using a ledger/materialized balance. Do not change this strategy without analyzing correctness and migration impact.
4. Check whether transactions are created locally and synchronized later. Coordinate with `inout-offline-sync` before changing the persistence or sync model.
5. Check `git status`; preserve uncommitted work.
6. State the expected accounting effect of each proposed operation before implementing it.
7. If current behavior is ambiguous, document the ambiguity and ask only for a genuinely necessary product decision. Do not silently invent accounting rules.

## Non-negotiable financial invariants

- Never use binary floating-point (`double`, `REAL`, or floating-point arithmetic) as the authoritative representation of money.
- Represent PHP amounts in integer minor units (centavos) where the current architecture permits. For PHP, 100 centavos = ₱1.00.
- If the existing database uses an exact decimal representation, preserve exactness and define precise Dart mapping; do not perform lossy conversions.
- The same financial operation must have the same result in Dart, SQLite, and PostgreSQL.
- A transfer between wallets is neither income nor expense for the user's overall finances.
- A transfer decreases the source wallet and increases the destination wallet by the same amount, subject to any explicitly supported fee rule.
- A financial operation must not be applied twice because of retries, app restarts, sync replay, or duplicate taps.
- Editing or deleting a transaction must update all affected balances and reports consistently.
- Budget spending must not count wallet transfers as expenses.
- UI totals must reconcile to the underlying eligible records and documented business rules.

## Monetary representation and parsing

### Preferred representation

For new monetary values, prefer integer minor units (`amountMinor`, centavos) throughout Dart and SQLite. For PostgreSQL, use a compatible integer `BIGINT` column when appropriate to the existing schema and expected range. If the repository already uses PostgreSQL `NUMERIC`, retain exact decimal semantics and map it without passing through `double`.

Do not introduce a second representation casually. Inspect existing production/staging data and migrations first.

### Input and display

- Parse user input from text using a decimal-safe approach.
- Reject malformed, non-finite, negative, or out-of-range values according to the relevant operation's rules.
- Define whether zero is allowed for each operation; normally reject zero-value income, expense, and transfer entries unless a documented use case requires otherwise.
- Do not parse text to `double` and multiply by 100.
- Apply rounding only at a documented input boundary, never repeatedly during calculations.
- Format amounts for display using locale-aware currency formatting, while preserving the exact underlying value.
- Keep the currency code explicit if multi-currency is ever supported. Do not assume every wallet uses PHP if the data model later adds other currencies.

## Transaction domain rules

Inspect the actual schema, then apply the following product rules where they match InOut's requirements.

### Income

- Increases the selected wallet by the recorded amount.
- Contributes to income totals for the appropriate date range.
- Does not count as an expense or budget spending.

### Expense

- Decreases the selected wallet by the recorded amount.
- Contributes to expense totals and eligible budget spending.
- Must have a valid wallet, amount, date, and any required category according to the actual product validation rules.

### Transfer

- Moves value between two distinct wallets owned by the same user.
- Source and destination must not be the same wallet.
- Source decreases and destination increases by equal amounts unless a specifically modeled fee exists.
- Must not increase overall income or expense totals.
- Must not count toward expense budgets.
- Must be represented so that edits, deletes, and synchronization cannot apply only one side.
- Validate that both wallets are accessible to the authenticated owner.

Do not model transfer as an expense plus income in analytics. If the schema uses paired ledger entries, explicitly link them with a stable transfer identifier and enforce consistency. If it uses one transfer row, make balance projection and synchronization atomic. Choose based on the existing schema and document the decision.

## Balance consistency

First establish how balances are calculated in the current project.

### If balances are derived

- Define one canonical balance calculation and reuse it.
- Ensure every query includes the correct user, wallet, status, date, and transaction-type filters.
- Add indexes only where query patterns justify them.
- Test opening balance plus signed transaction effects.

### If balances are stored or cached

- Define the canonical transaction/ledger source of truth.
- Update the transaction and cached balance atomically in the same database transaction where supported.
- Make replay/idempotency safe.
- Provide a reconciliation method that can compare cached balances with the canonical ledger.
- Never silently patch a balance without identifying and correcting the underlying cause.

For any balance model, test:

- Creating each transaction type.
- Editing amount, wallet, date, and type.
- Deleting and restoring records if supported.
- Repeated submission.
- Offline creation followed by sync replay.
- Transfer interruption and retry.
- Account switching and ownership restrictions.

## Updates, deletions, and reversals

- Define the effect of changing a transaction's type or wallet before coding it.
- An edit must remove the old effect and apply the new effect exactly once.
- A deletion must reverse/remove the original effect exactly once and be represented safely for offline synchronization.
- Prefer an audit/reversal approach only if supported by the existing product/data requirements; do not add an accounting ledger system just for architectural appearance.
- Do not physically delete a record locally if that would lose the information required to synchronize its deletion.
- Never mutate an already-synchronized record in a way that leaves its paired transfer or related balance inconsistent.

## Budgets and statistics

- Define budget periods and timezone boundaries explicitly.
- Present periods using the product's Asia/Manila calendar behavior, while respecting stored timestamp semantics.
- Use half-open date intervals (`start <= timestamp < end`) where appropriate to avoid overlap between adjacent periods.
- Define whether budgets are per wallet, category, or overall before implementing them; follow the actual product scope.
- Count eligible expenses only. Exclude transfers and income from expense spending.
- Define treatment of refunds, recurring transactions, pending records, and deleted records based on actual product rules; do not guess.
- Ensure weekly/monthly/annual analytics use consistent filters and currency units.
- Reconcile displayed totals against a known set of transactions in automated tests.

## Database and transaction safety

- Use database transactions for operations that affect multiple rows or multiple wallet balances.
- Use database constraints and foreign keys where appropriate; UI validation alone is insufficient.
- Enforce ownership at the database layer through Supabase RLS and trusted backend checks.
- Ensure a transfer's source and destination belong to the same authenticated user.
- Keep schema migrations version-controlled and forward-safe.
- Do not edit migrations already applied to shared environments; add a new migration.
- Do not execute destructive migrations or mutate production data without explicit approval.
- Coordinate all multi-row writes with the offline synchronization design.

## Required tests

Write tests using the repository's current test framework. Cover at least:

1. PHP amount parsing and formatting, including ₱0.01, ₱0.10, ₱1.00, and large valid values.
2. Rejection of malformed, negative, zero (where disallowed), and out-of-range input.
3. Income increases only the intended wallet and income total.
4. Expense decreases only the intended wallet and expense total.
5. Transfer decreases source and increases destination by equal amounts.
6. Transfer does not count as income, expense, or budget spending.
7. Same-wallet transfer is rejected.
8. Cross-user or inaccessible wallet transfer is rejected.
9. Updating amount, type, or wallet produces the correct net effect exactly once.
10. Deleting a transaction produces the correct net effect exactly once.
11. Duplicate requests and sync retries do not duplicate financial effects.
12. Failed/interrupted transfer persistence does not leave a one-sided transfer.
13. Monthly/weekly/annual boundaries behave correctly in Asia/Manila.
14. Budget and analytics totals reconcile with known transaction fixtures.
15. Dart, SQLite, and PostgreSQL mappings preserve exact monetary values.

Use property-based or table-driven tests when helpful, but do not add a testing dependency solely for a small test case.

## Security and privacy

- Treat wallets, amounts, categories, transaction descriptions, and dates as private financial data.
- Never log full transaction contents, passwords, session tokens, or secrets.
- Do not collect bank credentials, e-wallet PINs, OTPs, or payment-card secrets.
- Never assume a client-provided user ID proves ownership.
- Enforce user ownership with Supabase RLS and trusted backend authorization.
- Do not expose service-role credentials in Flutter, APK assets, or source control.

## Completion checklist

Before declaring a financial change complete, report:

- The financial rule and expected balance effect.
- The representation used for monetary values and why it is exact.
- Schema/repository/UI files changed.
- Whether balances are derived or cached and how consistency is maintained.
- Transfer atomicity and idempotency behavior where relevant.
- RLS/ownership enforcement where relevant.
- Tests actually executed and their results.
- Known edge cases or unresolved product decisions.

Never claim financial correctness solely because the UI displays the expected number. Prove it through domain and persistence tests.
