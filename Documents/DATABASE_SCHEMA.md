# InOut — Dual-Layer Database Architecture & ERD

This document defines both database layers for **InOut**:
- **Local Layer:** Encrypted **SQLite (`sqflite_sqlcipher`)** as the primary offline-first read/write store.
- **Cloud Layer:** Centralized **Supabase PostgreSQL** secured with **UUIDs**, strict constraints, and **Row Level Security (RLS)**.

---

## 1. Monetary Precision Strategy (Integer Minor Units)

InOut tracks Philippine Pesos (`₱`) and must never store authoritative balances or transaction amounts as IEEE-754 floating-point values (`double` / `REAL`), which suffer from binary rounding errors (`0.1 + 0.2 != 0.3`).

- **Standard:** Store all monetary quantities as **64-bit signed integers representing centavos** (`INTEGER` in SQLite, `BIGINT` in PostgreSQL, `int` in Dart).
  - Example: `₱14,820.50` -> `1482050` centavos.
  - Conversion happens strictly via string decimal parsing (`Money.fromMajorString`), never `double * 100`.
- **Trade-offs vs. `NUMERIC(14,2)`:**
  - PostgreSQL supports `NUMERIC(14,2)`, **but SQLite does not have native fixed-point decimals** (SQLite `NUMERIC` converts fractional numbers to `REAL` float). Using integer centavos on **both** SQLite and PostgreSQL guarantees bit-for-bit identical arithmetic across Dart, SQLite, PostgreSQL, JSON APIs, and sync conflict checks.

---

## 2. Table Evaluation & Normalization Decisions

| Candidate Table | Decision | Rationale |
| :--- | :--- | :--- |
| `profiles` | **Keep** | Maps 1:1 to `auth.users(id)` (`full_name`, `email`, `initials`). |
| `user_settings` | **Add (Split)** | Separates syncable UI preferences (`currency`, `notifications_enabled`, `dark_mode`, `hide_balance`) from local hardware security flags (`biometric_enabled`, `pin_enabled` in Secure Storage). |
| `wallets` | **Keep** | Maps to `WalletModel` (`theme`, `account_mask`, `balance_centavos`, `total_received_centavos`, `total_spent_centavos`, `sort_order` keeping `Cash` first, `deleted_at`). |
| `categories` | **Keep** | Normalizes categories across `AddTransactionView` and `BudgetView` (`is_system` protects `Transfer` and `Income`). |
| `budgets` | **Keep** | Stores monthly limit per `(user_id, category_id, period_month)` (`limit_centavos >= 50000` / `₱500.00`). Monthly spent is computed dynamically from `transactions` instead of hardcoded `baselineSpent`. |
| `transactions` | **Keep** | Stores expenses, income, and paired internal transfers (`transfer_group_id`), `tx_date`, `occurred_at`, `time_label`, `notes`, `is_seed`, and `deleted_at`. |
| `transaction_attachments` | **Exclude (v1)** | Existing frontend has no receipt upload or camera UI; can be added cleanly in v2 via SQLite migration + Supabase Storage bucket. |
| `sync_queue` & `sync_metadata` | **Keep (Local-only)** | Tracks offline mutations (`client_mutation_id`, retry/backoff state) and `last_synced_at` delta watermark. |
| `processed_mutations` | **Add (Cloud-only)** | Stores `client_mutation_id` UUIDs processed by PostgreSQL RPCs to guarantee strict idempotency on retry. |

---

## 3. PostgreSQL Entity Relationship Diagram (ERD)

```mermaid
erDiagram
    AUTH_USERS ||--|| PROFILES : "1:1 (id = auth.uid)"
    PROFILES ||--|| USER_SETTINGS : "1:1"
    PROFILES ||--o{ WALLETS : "1:N"
    PROFILES ||--o{ CATEGORIES : "1:N"
    PROFILES ||--o{ BUDGETS : "1:N"
    PROFILES ||--o{ TRANSACTIONS : "1:N"
    PROFILES ||--o{ PROCESSED_MUTATIONS : "1:N"
    WALLETS ||--o{ TRANSACTIONS : "1:N"
    CATEGORIES ||--o{ TRANSACTIONS : "1:N"
    CATEGORIES ||--o{ BUDGETS : "1:N"

    PROFILES {
        uuid id PK
        text full_name
        text email
        varchar initials
        timestamptz updated_at
        int version
    }
    USER_SETTINGS {
        uuid user_id PK,FK
        varchar currency
        boolean notifications_enabled
        boolean dark_mode
        boolean hide_balance
        timestamptz updated_at
        int version
    }
    WALLETS {
        uuid id PK
        uuid user_id FK
        varchar name
        varchar short_name
        varchar account_mask
        varchar type_label
        varchar compact_type_label
        varchar theme
        bigint balance_centavos
        bigint total_received_centavos
        bigint total_spent_centavos
        int sort_order
        timestamptz deleted_at
        int version
    }
    CATEGORIES {
        uuid id PK
        uuid user_id FK
        varchar name
        varchar kind
        varchar icon_key
        boolean is_system
        timestamptz deleted_at
        int version
    }
    BUDGETS {
        uuid id PK
        uuid user_id FK
        uuid category_id FK
        char period_month
        bigint limit_centavos
        timestamptz deleted_at
        int version
    }
    TRANSACTIONS {
        uuid id PK
        uuid user_id FK
        uuid wallet_id FK
        uuid category_id FK
        varchar title
        bigint amount_centavos
        varchar type
        date tx_date
        varchar time_label
        timestamptz occurred_at
        varchar notes
        uuid transfer_group_id
        boolean is_seed
        timestamptz deleted_at
        int version
    }
```

---

## 4. Local Database Schema — SQLite (SQLCipher)

Each authenticated user gets an isolated, AES-256 encrypted database file: `inout_<user_uuid>.db`.

```sql
PRAGMA foreign_keys = ON;
PRAGMA journal_mode = WAL;

CREATE TABLE profiles (
  id TEXT PRIMARY KEY NOT NULL,
  full_name TEXT NOT NULL,
  email TEXT NOT NULL,
  initials TEXT NOT NULL,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  sync_status TEXT NOT NULL DEFAULT 'synced' CHECK (sync_status IN ('pending','synced','failed')),
  version INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE user_settings (
  user_id TEXT PRIMARY KEY NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  currency TEXT NOT NULL DEFAULT 'PHP (₱)',
  notifications_enabled INTEGER NOT NULL DEFAULT 1 CHECK (notifications_enabled IN (0, 1)),
  dark_mode INTEGER NOT NULL DEFAULT 0 CHECK (dark_mode IN (0, 1)),
  hide_balance INTEGER NOT NULL DEFAULT 0 CHECK (hide_balance IN (0, 1)),
  updated_at TEXT NOT NULL,
  sync_status TEXT NOT NULL DEFAULT 'synced' CHECK (sync_status IN ('pending','synced','failed')),
  version INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE wallets (
  id TEXT PRIMARY KEY NOT NULL,
  user_id TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  short_name TEXT NOT NULL,
  account_mask TEXT NOT NULL,
  type_label TEXT NOT NULL,
  compact_type_label TEXT NOT NULL,
  theme TEXT NOT NULL CHECK (theme IN (
    'gcash','maya','bdo','bpi','cash','unionbank','seabank','gotyme','custom'
  )),
  balance_centavos INTEGER NOT NULL DEFAULT 0,
  total_received_centavos INTEGER NOT NULL DEFAULT 0 CHECK (total_received_centavos >= 0),
  total_spent_centavos INTEGER NOT NULL DEFAULT 0 CHECK (total_spent_centavos >= 0),
  sort_order INTEGER NOT NULL DEFAULT 100,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  deleted_at TEXT,
  sync_status TEXT NOT NULL DEFAULT 'pending' CHECK (sync_status IN ('pending','synced','failed')),
  version INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE categories (
  id TEXT PRIMARY KEY NOT NULL,
  user_id TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  kind TEXT NOT NULL CHECK (kind IN ('expense','income','transfer')),
  icon_key TEXT NOT NULL,
  is_system INTEGER NOT NULL DEFAULT 0 CHECK (is_system IN (0, 1)),
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  deleted_at TEXT,
  sync_status TEXT NOT NULL DEFAULT 'pending' CHECK (sync_status IN ('pending','synced','failed')),
  version INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE budgets (
  id TEXT PRIMARY KEY NOT NULL,
  user_id TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  category_id TEXT NOT NULL REFERENCES categories(id) ON DELETE CASCADE,
  period_month TEXT NOT NULL,
  limit_centavos INTEGER NOT NULL CHECK (limit_centavos >= 50000),
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  deleted_at TEXT,
  sync_status TEXT NOT NULL DEFAULT 'pending' CHECK (sync_status IN ('pending','synced','failed')),
  version INTEGER NOT NULL DEFAULT 1,
  UNIQUE (user_id, category_id, period_month)
);

CREATE TABLE transactions (
  id TEXT PRIMARY KEY NOT NULL,
  user_id TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  wallet_id TEXT NOT NULL REFERENCES wallets(id) ON DELETE RESTRICT,
  category_id TEXT NOT NULL REFERENCES categories(id) ON DELETE RESTRICT,
  title TEXT NOT NULL,
  amount_centavos INTEGER NOT NULL CHECK (amount_centavos > 0),
  type TEXT NOT NULL CHECK (type IN ('expense','income')),
  tx_date TEXT NOT NULL,
  time_label TEXT NOT NULL,
  occurred_at TEXT NOT NULL,
  notes TEXT,
  transfer_group_id TEXT,
  is_seed INTEGER NOT NULL DEFAULT 0 CHECK (is_seed IN (0, 1)),
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  deleted_at TEXT,
  sync_status TEXT NOT NULL DEFAULT 'pending' CHECK (sync_status IN ('pending','synced','failed')),
  version INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE sync_queue (
  id TEXT PRIMARY KEY NOT NULL,                 -- client_mutation_id (UUIDv4)
  entity_type TEXT NOT NULL CHECK (entity_type IN (
    'profile','user_settings','wallet','category','budget','transaction','transfer_pair'
  )),
  entity_id TEXT NOT NULL,
  operation TEXT NOT NULL CHECK (operation IN ('UPSERT','DELETE','TRANSFER')),
  payload_json TEXT NOT NULL,
  base_version INTEGER NOT NULL DEFAULT 1,
  retry_count INTEGER NOT NULL DEFAULT 0,
  next_retry_at TEXT,
  last_error TEXT,
  status TEXT NOT NULL DEFAULT 'queued' CHECK (status IN ('queued','in_flight','failed_permanent')),
  created_at TEXT NOT NULL
);

CREATE TABLE sync_metadata (
  key TEXT PRIMARY KEY NOT NULL,
  value TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

-- Indexes
CREATE INDEX idx_wallets_user_active ON wallets(user_id, deleted_at, sort_order);
CREATE INDEX idx_categories_user_active ON categories(user_id, deleted_at, kind);
CREATE UNIQUE INDEX idx_categories_unique_name ON categories(user_id, lower(name)) WHERE deleted_at IS NULL;
CREATE INDEX idx_tx_user_date ON transactions(user_id, deleted_at, tx_date DESC, occurred_at DESC);
CREATE INDEX idx_tx_wallet ON transactions(wallet_id, deleted_at, tx_date DESC);
CREATE INDEX idx_tx_category ON transactions(category_id, deleted_at, tx_date DESC);
CREATE INDEX idx_tx_transfer_group ON transactions(transfer_group_id) WHERE transfer_group_id IS NOT NULL;
CREATE INDEX idx_budgets_month ON budgets(user_id, period_month, deleted_at);
CREATE INDEX idx_sync_queue_dispatch ON sync_queue(status, next_retry_at, created_at);
```

### Versioning & Migration Strategy
- `LocalDatabaseManager.schemaVersion = 1`.
- Forward-only `onUpgrade(db, oldVersion, newVersion)` runs inside `db.transaction((txn) async { ... })` with sequential version gates (`if (oldVersion < 2) ...`).
- Never drop/recreate financial tables during upgrades unless restoring from verified cloud state.

---

## 5. Cloud Database Schema — Supabase PostgreSQL

```sql
CREATE TABLE public.profiles (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  full_name TEXT NOT NULL CHECK (char_length(trim(full_name)) BETWEEN 1 AND 100),
  email TEXT NOT NULL,
  initials VARCHAR(4) NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  version INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE public.user_settings (
  user_id UUID PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
  currency VARCHAR(16) NOT NULL DEFAULT 'PHP (₱)',
  notifications_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  dark_mode BOOLEAN NOT NULL DEFAULT FALSE,
  hide_balance BOOLEAN NOT NULL DEFAULT FALSE,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  version INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE public.wallets (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  name VARCHAR(60) NOT NULL CHECK (char_length(trim(name)) > 0),
  short_name VARCHAR(24) NOT NULL CHECK (char_length(trim(short_name)) > 0),
  account_mask VARCHAR(32) NOT NULL,
  type_label VARCHAR(32) NOT NULL,
  compact_type_label VARCHAR(24) NOT NULL,
  theme VARCHAR(20) NOT NULL CHECK (theme IN (
    'gcash','maya','bdo','bpi','cash','unionbank','seabank','gotyme','custom'
  )),
  balance_centavos BIGINT NOT NULL DEFAULT 0,
  total_received_centavos BIGINT NOT NULL DEFAULT 0 CHECK (total_received_centavos >= 0),
  total_spent_centavos BIGINT NOT NULL DEFAULT 0 CHECK (total_spent_centavos >= 0),
  sort_order INTEGER NOT NULL DEFAULT 100,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  deleted_at TIMESTAMPTZ,
  version INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE public.categories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  name VARCHAR(40) NOT NULL CHECK (char_length(trim(name)) > 0),
  kind VARCHAR(16) NOT NULL CHECK (kind IN ('expense','income','transfer')),
  icon_key VARCHAR(32) NOT NULL,
  is_system BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  deleted_at TIMESTAMPTZ,
  version INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE public.budgets (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  category_id UUID NOT NULL REFERENCES public.categories(id) ON DELETE CASCADE,
  period_month CHAR(7) NOT NULL CHECK (period_month ~ '^\d{4}-\d{2}$'),
  limit_centavos BIGINT NOT NULL CHECK (limit_centavos >= 50000),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  deleted_at TIMESTAMPTZ,
  version INTEGER NOT NULL DEFAULT 1,
  UNIQUE (user_id, category_id, period_month)
);

CREATE TABLE public.transactions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  wallet_id UUID NOT NULL REFERENCES public.wallets(id) ON DELETE RESTRICT,
  category_id UUID NOT NULL REFERENCES public.categories(id) ON DELETE RESTRICT,
  title VARCHAR(120) NOT NULL CHECK (char_length(trim(title)) > 0),
  amount_centavos BIGINT NOT NULL CHECK (amount_centavos > 0),
  type VARCHAR(10) NOT NULL CHECK (type IN ('expense','income')),
  tx_date DATE NOT NULL,
  time_label VARCHAR(12) NOT NULL,
  occurred_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  notes VARCHAR(500),
  transfer_group_id UUID,
  is_seed BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  deleted_at TIMESTAMPTZ,
  version INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE public.processed_mutations (
  client_mutation_id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  entity_type VARCHAR(24) NOT NULL,
  entity_id UUID NOT NULL,
  processed_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Indexes
CREATE UNIQUE INDEX idx_pg_categories_unique ON public.categories (user_id, lower(name)) WHERE deleted_at IS NULL;
CREATE INDEX idx_pg_wallets_sync ON public.wallets (user_id, updated_at);
CREATE INDEX idx_pg_categories_sync ON public.categories (user_id, updated_at);
CREATE INDEX idx_pg_budgets_sync ON public.budgets (user_id, updated_at);
CREATE INDEX idx_pg_tx_sync ON public.transactions (user_id, updated_at);
CREATE INDEX idx_pg_tx_date ON public.transactions (user_id, tx_date DESC) WHERE deleted_at IS NULL;
CREATE INDEX idx_pg_tx_transfer ON public.transactions (transfer_group_id) WHERE transfer_group_id IS NOT NULL;
```

### Row Level Security (RLS) & Ownership Verification

```sql
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.wallets ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.budgets ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.processed_mutations ENABLE ROW LEVEL SECURITY;

-- Profiles (1:1 with auth.uid())
CREATE POLICY "profiles_select_own" ON public.profiles FOR SELECT USING (auth.uid() = id);
CREATE POLICY "profiles_update_own" ON public.profiles FOR UPDATE USING (auth.uid() = id) WITH CHECK (auth.uid() = id);

-- User-owned tables (user_settings, wallets, categories, budgets, processed_mutations)
CREATE POLICY "wallets_select_own" ON public.wallets FOR SELECT USING (auth.uid() = user_id);
CREATE POLICY "wallets_insert_own" ON public.wallets FOR INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "wallets_update_own" ON public.wallets FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);
CREATE POLICY "wallets_delete_own" ON public.wallets FOR DELETE USING (auth.uid() = user_id);

-- Transactions: Verify owner AND verify referenced wallet/category also belong to auth.uid()
CREATE POLICY "transactions_select_own" ON public.transactions FOR SELECT USING (auth.uid() = user_id);
CREATE POLICY "transactions_insert_own" ON public.transactions FOR INSERT WITH CHECK (
  auth.uid() = user_id
  AND EXISTS (SELECT 1 FROM public.wallets w WHERE w.id = wallet_id AND w.user_id = auth.uid())
  AND EXISTS (SELECT 1 FROM public.categories c WHERE c.id = category_id AND c.user_id = auth.uid())
);
CREATE POLICY "transactions_update_own" ON public.transactions FOR UPDATE
  USING (auth.uid() = user_id)
  WITH CHECK (
    auth.uid() = user_id
    AND EXISTS (SELECT 1 FROM public.wallets w WHERE w.id = wallet_id AND w.user_id = auth.uid())
    AND EXISTS (SELECT 1 FROM public.categories c WHERE c.id = category_id AND c.user_id = auth.uid())
  );
```

### SQLite <-> PostgreSQL Mapping Summary

| Data Aspect | SQLite | PostgreSQL | Compatibility Rule |
| :--- | :--- | :--- | :--- |
| Primary Keys | `TEXT` (UUIDv4) | `UUID` | Client generates UUIDv4 on creation; identical string/UUID value stored in cloud. |
| Currency Amounts | `INTEGER` (centavos) | `BIGINT` (centavos) | Integer JSON fields (`amount_centavos`, `balance_centavos`) — zero float drift. |
| Booleans | `INTEGER` (`0`/`1`) | `BOOLEAN` | Converted at DAO/DTO boundary. |
| Timestamps | `TEXT` (UTC ISO-8601) | `TIMESTAMPTZ` | Always normalized to UTC before storage and comparison. |
| Deletion | `deleted_at` soft delete | `deleted_at` soft delete | Propagates tombstones cleanly across offline devices before optional server purge. |
