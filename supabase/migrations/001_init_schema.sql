-- InOut — Phase 2 Migration 001: Cloud PostgreSQL Schema, Indexes & Triggers
-- Currency quantities use 64-bit signed integer centavos (BIGINT) for zero float drift.

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- 1. Profiles (1:1 with auth.users)
CREATE TABLE IF NOT EXISTS public.profiles (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  full_name TEXT NOT NULL CHECK (char_length(trim(full_name)) BETWEEN 1 AND 100),
  email TEXT NOT NULL,
  initials VARCHAR(4) NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  version INTEGER NOT NULL DEFAULT 1
);

-- 2. Syncable User Settings
CREATE TABLE IF NOT EXISTS public.user_settings (
  user_id UUID PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
  currency VARCHAR(16) NOT NULL DEFAULT 'PHP (₱)',
  notifications_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  dark_mode BOOLEAN NOT NULL DEFAULT FALSE,
  hide_balance BOOLEAN NOT NULL DEFAULT FALSE,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  version INTEGER NOT NULL DEFAULT 1
);

-- 3. Wallets (Cash-first sort_order support)
CREATE TABLE IF NOT EXISTS public.wallets (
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

-- 4. Categories
CREATE TABLE IF NOT EXISTS public.categories (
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

-- 5. Monthly Budgets
CREATE TABLE IF NOT EXISTS public.budgets (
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

-- 6. Transactions (Expenses, Income, and Paired Transfers)
CREATE TABLE IF NOT EXISTS public.transactions (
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

-- 7. Idempotency Log for Replay-Safe RPC Mutations
CREATE TABLE IF NOT EXISTS public.processed_mutations (
  client_mutation_id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  entity_type VARCHAR(24) NOT NULL,
  entity_id UUID NOT NULL,
  processed_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Performance & Sync Watermark Indexes
CREATE UNIQUE INDEX IF NOT EXISTS idx_pg_categories_unique
  ON public.categories (user_id, lower(name)) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_pg_wallets_sync ON public.wallets (user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_pg_categories_sync ON public.categories (user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_pg_budgets_sync ON public.budgets (user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_pg_tx_sync ON public.transactions (user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_pg_tx_date ON public.transactions (user_id, tx_date DESC) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_pg_tx_transfer ON public.transactions (transfer_group_id) WHERE transfer_group_id IS NOT NULL;

-- Automatic updated_at + version bump trigger
CREATE OR REPLACE FUNCTION public.touch_updated_at_and_version()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at := now();
  IF TG_OP = 'UPDATE' THEN
    NEW.version := COALESCE(OLD.version, 1) + 1;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_profiles_touch ON public.profiles;
CREATE TRIGGER trg_profiles_touch BEFORE UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.touch_updated_at_and_version();

DROP TRIGGER IF EXISTS trg_user_settings_touch ON public.user_settings;
CREATE TRIGGER trg_user_settings_touch BEFORE UPDATE ON public.user_settings
  FOR EACH ROW EXECUTE FUNCTION public.touch_updated_at_and_version();

DROP TRIGGER IF EXISTS trg_wallets_touch ON public.wallets;
CREATE TRIGGER trg_wallets_touch BEFORE UPDATE ON public.wallets
  FOR EACH ROW EXECUTE FUNCTION public.touch_updated_at_and_version();

DROP TRIGGER IF EXISTS trg_categories_touch ON public.categories;
CREATE TRIGGER trg_categories_touch BEFORE UPDATE ON public.categories
  FOR EACH ROW EXECUTE FUNCTION public.touch_updated_at_and_version();

DROP TRIGGER IF EXISTS trg_budgets_touch ON public.budgets;
CREATE TRIGGER trg_budgets_touch BEFORE UPDATE ON public.budgets
  FOR EACH ROW EXECUTE FUNCTION public.touch_updated_at_and_version();

DROP TRIGGER IF EXISTS trg_transactions_touch ON public.transactions;
CREATE TRIGGER trg_transactions_touch BEFORE UPDATE ON public.transactions
  FOR EACH ROW EXECUTE FUNCTION public.touch_updated_at_and_version();

-- Provision profile, user_settings, Cash-first wallet, and default categories on new signup
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_full_name TEXT;
  v_initials VARCHAR(4);
  v_parts TEXT[];
  v_month CHAR(7);
  v_cat_food UUID := gen_random_uuid();
  v_cat_grocery UUID := gen_random_uuid();
  v_cat_shopping UUID := gen_random_uuid();
  v_cat_transport UUID := gen_random_uuid();
  v_cat_others UUID := gen_random_uuid();
BEGIN
  v_full_name := COALESCE(
    NULLIF(trim(NEW.raw_user_meta_data ->> 'full_name'), ''),
    split_part(COALESCE(NEW.email, 'User'), '@', 1)
  );
  v_parts := regexp_split_to_array(trim(v_full_name), '\s+');
  IF array_length(v_parts, 1) >= 2 THEN
    v_initials := upper(substr(v_parts[1], 1, 1) || substr(v_parts[array_length(v_parts, 1)], 1, 1));
  ELSIF char_length(v_full_name) >= 2 THEN
    v_initials := upper(substr(v_full_name, 1, 2));
  ELSE
    v_initials := 'IO';
  END IF;

  INSERT INTO public.profiles (id, full_name, email, initials)
  VALUES (NEW.id, v_full_name, COALESCE(NEW.email, ''), v_initials)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.user_settings (user_id)
  VALUES (NEW.id)
  ON CONFLICT (user_id) DO NOTHING;

  -- Cash-first default wallet (sort_order = 0)
  INSERT INTO public.wallets (
    id, user_id, name, short_name, account_mask, type_label, compact_type_label,
    theme, balance_centavos, total_received_centavos, total_spent_centavos, sort_order
  ) VALUES (
    gen_random_uuid(), NEW.id, 'Cash Wallet', 'Cash', 'Physical PHP',
    'On Hand', 'Physical', 'cash', 0, 0, 0, 0
  );

  INSERT INTO public.categories (id, user_id, name, kind, icon_key, is_system) VALUES
    (v_cat_food, NEW.id, 'Food', 'expense', 'restaurant', FALSE),
    (v_cat_grocery, NEW.id, 'Grocery', 'expense', 'shopping_cart', FALSE),
    (v_cat_shopping, NEW.id, 'Shopping', 'expense', 'shopping_bag', FALSE),
    (v_cat_transport, NEW.id, 'Transportation', 'expense', 'directions_car', FALSE),
    (v_cat_others, NEW.id, 'Others', 'expense', 'category', FALSE),
    (gen_random_uuid(), NEW.id, 'Income', 'income', 'payments', TRUE),
    (gen_random_uuid(), NEW.id, 'Transfer', 'transfer', 'swap_horiz', TRUE);

  v_month := to_char(now() AT TIME ZONE 'UTC', 'YYYY-MM');
  INSERT INTO public.budgets (user_id, category_id, period_month, limit_centavos) VALUES
    (NEW.id, v_cat_food, v_month, 750000),
    (NEW.id, v_cat_grocery, v_month, 700000),
    (NEW.id, v_cat_shopping, v_month, 400000),
    (NEW.id, v_cat_transport, v_month, 400000),
    (NEW.id, v_cat_others, v_month, 250000);

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();
