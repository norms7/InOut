-- Restrict exposed table access to authenticated owners and keep ledger writes
-- behind the existing versioned, idempotent RPC paths.

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.wallets ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.budgets ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.processed_mutations ENABLE ROW LEVEL SECURITY;

REVOKE ALL PRIVILEGES ON TABLE
  public.profiles,
  public.user_settings,
  public.wallets,
  public.categories,
  public.budgets,
  public.transactions,
  public.processed_mutations
FROM PUBLIC, anon, authenticated;

GRANT SELECT, UPDATE ON TABLE public.profiles TO authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE
  public.user_settings,
  public.categories,
  public.budgets,
  public.transactions
TO authenticated;
GRANT SELECT, INSERT ON TABLE public.wallets TO authenticated;
GRANT SELECT ON TABLE public.processed_mutations TO authenticated;

REVOKE UPDATE ON TABLE public.wallets FROM PUBLIC, anon, authenticated;
REVOKE UPDATE (
  id, user_id, name, short_name, account_mask, type_label,
  compact_type_label, theme, balance_centavos, total_received_centavos,
  total_spent_centavos, sort_order, created_at, updated_at, deleted_at, version
) ON TABLE public.wallets FROM PUBLIC, anon, authenticated;
GRANT UPDATE (
  name, short_name, account_mask, type_label, compact_type_label, theme,
  sort_order
) ON TABLE public.wallets TO authenticated;

DROP POLICY IF EXISTS "profiles_select_own" ON public.profiles;
CREATE POLICY "profiles_select_own" ON public.profiles
  FOR SELECT TO authenticated
  USING ((SELECT auth.uid()) = id);
DROP POLICY IF EXISTS "profiles_update_own" ON public.profiles;
CREATE POLICY "profiles_update_own" ON public.profiles
  FOR UPDATE TO authenticated
  USING ((SELECT auth.uid()) = id)
  WITH CHECK ((SELECT auth.uid()) = id);

DROP POLICY IF EXISTS "user_settings_select_own" ON public.user_settings;
CREATE POLICY "user_settings_select_own" ON public.user_settings
  FOR SELECT TO authenticated
  USING ((SELECT auth.uid()) = user_id);
DROP POLICY IF EXISTS "user_settings_insert_own" ON public.user_settings;
CREATE POLICY "user_settings_insert_own" ON public.user_settings
  FOR INSERT TO authenticated
  WITH CHECK ((SELECT auth.uid()) = user_id);
DROP POLICY IF EXISTS "user_settings_update_own" ON public.user_settings;
CREATE POLICY "user_settings_update_own" ON public.user_settings
  FOR UPDATE TO authenticated
  USING ((SELECT auth.uid()) = user_id)
  WITH CHECK ((SELECT auth.uid()) = user_id);

DROP POLICY IF EXISTS "wallets_select_own" ON public.wallets;
CREATE POLICY "wallets_select_own" ON public.wallets
  FOR SELECT TO authenticated
  USING ((SELECT auth.uid()) = user_id);
DROP POLICY IF EXISTS "wallets_insert_own" ON public.wallets;
CREATE POLICY "wallets_insert_own" ON public.wallets
  FOR INSERT TO authenticated
  WITH CHECK ((SELECT auth.uid()) = user_id);
DROP POLICY IF EXISTS "wallets_update_own" ON public.wallets;
CREATE POLICY "wallets_update_own" ON public.wallets
  FOR UPDATE TO authenticated
  USING ((SELECT auth.uid()) = user_id)
  WITH CHECK ((SELECT auth.uid()) = user_id);
DROP POLICY IF EXISTS "wallets_delete_own" ON public.wallets;

DROP POLICY IF EXISTS "categories_select_own" ON public.categories;
CREATE POLICY "categories_select_own" ON public.categories
  FOR SELECT TO authenticated
  USING ((SELECT auth.uid()) = user_id);
DROP POLICY IF EXISTS "categories_insert_own" ON public.categories;
CREATE POLICY "categories_insert_own" ON public.categories
  FOR INSERT TO authenticated
  WITH CHECK ((SELECT auth.uid()) = user_id);
DROP POLICY IF EXISTS "categories_update_own" ON public.categories;
CREATE POLICY "categories_update_own" ON public.categories
  FOR UPDATE TO authenticated
  USING ((SELECT auth.uid()) = user_id)
  WITH CHECK ((SELECT auth.uid()) = user_id);
DROP POLICY IF EXISTS "categories_delete_own" ON public.categories;

DROP POLICY IF EXISTS "budgets_select_own" ON public.budgets;
CREATE POLICY "budgets_select_own" ON public.budgets
  FOR SELECT TO authenticated
  USING ((SELECT auth.uid()) = user_id);
DROP POLICY IF EXISTS "budgets_insert_own" ON public.budgets;
CREATE POLICY "budgets_insert_own" ON public.budgets
  FOR INSERT TO authenticated
  WITH CHECK (
    (SELECT auth.uid()) = user_id
    AND EXISTS (
      SELECT 1 FROM public.categories c
      WHERE c.id = category_id AND c.user_id = (SELECT auth.uid())
    )
  );
DROP POLICY IF EXISTS "budgets_update_own" ON public.budgets;
CREATE POLICY "budgets_update_own" ON public.budgets
  FOR UPDATE TO authenticated
  USING ((SELECT auth.uid()) = user_id)
  WITH CHECK (
    (SELECT auth.uid()) = user_id
    AND EXISTS (
      SELECT 1 FROM public.categories c
      WHERE c.id = category_id AND c.user_id = (SELECT auth.uid())
    )
  );
DROP POLICY IF EXISTS "budgets_delete_own" ON public.budgets;

DROP POLICY IF EXISTS "transactions_select_own" ON public.transactions;
CREATE POLICY "transactions_select_own" ON public.transactions
  FOR SELECT TO authenticated
  USING ((SELECT auth.uid()) = user_id);
DROP POLICY IF EXISTS "transactions_insert_own" ON public.transactions;
CREATE POLICY "transactions_insert_own" ON public.transactions
  FOR INSERT TO authenticated
  WITH CHECK (
    (SELECT auth.uid()) = user_id
    AND EXISTS (
      SELECT 1 FROM public.wallets w
      WHERE w.id = wallet_id AND w.user_id = (SELECT auth.uid())
    )
    AND EXISTS (
      SELECT 1 FROM public.categories c
      WHERE c.id = category_id AND c.user_id = (SELECT auth.uid())
    )
  );
DROP POLICY IF EXISTS "transactions_update_own" ON public.transactions;
CREATE POLICY "transactions_update_own" ON public.transactions
  FOR UPDATE TO authenticated
  USING ((SELECT auth.uid()) = user_id)
  WITH CHECK (
    (SELECT auth.uid()) = user_id
    AND EXISTS (
      SELECT 1 FROM public.wallets w
      WHERE w.id = wallet_id AND w.user_id = (SELECT auth.uid())
    )
    AND EXISTS (
      SELECT 1 FROM public.categories c
      WHERE c.id = category_id AND c.user_id = (SELECT auth.uid())
    )
  );

DROP POLICY IF EXISTS "processed_mutations_select_own"
  ON public.processed_mutations;
CREATE POLICY "processed_mutations_select_own" ON public.processed_mutations
  FOR SELECT TO authenticated
  USING ((SELECT auth.uid()) = user_id);
DROP POLICY IF EXISTS "processed_mutations_insert_own"
  ON public.processed_mutations;

CREATE OR REPLACE FUNCTION public.require_versioned_ledger_write()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
BEGIN
  IF (SELECT auth.uid()) IS NOT NULL
     AND current_setting('inout.ledger_write', TRUE) IS DISTINCT FROM 'on' THEN
    IF TG_TABLE_NAME = 'transactions' THEN
      RAISE EXCEPTION 'TRANSACTION_WRITE_REQUIRES_SYNC_RPC';
    END IF;

    IF TG_OP = 'INSERT'
       AND (NEW.balance_centavos <> 0
         OR NEW.total_received_centavos <> 0
         OR NEW.total_spent_centavos <> 0) THEN
      RAISE EXCEPTION 'WALLET_BALANCE_WRITE_REQUIRES_SYNC_RPC';
    END IF;

    IF TG_OP = 'UPDATE'
       AND (NEW.balance_centavos IS DISTINCT FROM OLD.balance_centavos
         OR NEW.total_received_centavos IS DISTINCT FROM OLD.total_received_centavos
         OR NEW.total_spent_centavos IS DISTINCT FROM OLD.total_spent_centavos) THEN
      RAISE EXCEPTION 'WALLET_BALANCE_WRITE_REQUIRES_SYNC_RPC';
    END IF;
  END IF;

  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.require_versioned_ledger_write() FROM PUBLIC;

DROP TRIGGER IF EXISTS trg_transactions_require_sync_rpc
  ON public.transactions;
CREATE TRIGGER trg_transactions_require_sync_rpc
  BEFORE INSERT OR UPDATE OR DELETE ON public.transactions
  FOR EACH ROW EXECUTE FUNCTION public.require_versioned_ledger_write();

DROP TRIGGER IF EXISTS trg_wallet_balances_require_sync_rpc
  ON public.wallets;
CREATE TRIGGER trg_wallet_balances_require_sync_rpc
  BEFORE INSERT OR UPDATE ON public.wallets
  FOR EACH ROW EXECUTE FUNCTION public.require_versioned_ledger_write();

ALTER FUNCTION public.rpc_sync_batch_v2(JSONB) SET SCHEMA private;
ALTER FUNCTION private.rpc_sync_batch_v2(JSONB)
  RENAME TO rpc_sync_batch_v2_ledger_guarded;
REVOKE ALL ON FUNCTION private.rpc_sync_batch_v2_ledger_guarded(JSONB)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.rpc_sync_batch_v2_ledger_guarded(JSONB)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.rpc_sync_batch_v2(p_mutations JSONB)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, private
AS $$
DECLARE
  v_previous_write TEXT := current_setting('inout.ledger_write', TRUE);
  v_result JSONB;
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED';
  END IF;
  IF jsonb_typeof(p_mutations) = 'array'
     AND EXISTS (
       SELECT 1
       FROM jsonb_array_elements(p_mutations) AS entries(mutation)
       WHERE entries.mutation ->> 'entity_type' = 'wallet'
         AND entries.mutation ->> 'operation' = 'UPSERT'
         AND NULLIF(
           entries.mutation -> 'payload' ->> 'deleted_at',
           ''
         ) IS NOT NULL
     ) THEN
    RAISE EXCEPTION 'WALLET_DELETE_REQUIRES_DELETE_OPERATION';
  END IF;
  PERFORM set_config('inout.ledger_write', 'on', TRUE);
  v_result := private.rpc_sync_batch_v2_ledger_guarded(p_mutations);
  PERFORM set_config(
    'inout.ledger_write',
    COALESCE(v_previous_write, 'off'),
    TRUE
  );
  RETURN v_result;
END;
$$;
REVOKE ALL ON FUNCTION public.rpc_sync_batch_v2(JSONB) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.rpc_sync_batch_v2(JSONB) TO authenticated;

CREATE OR REPLACE FUNCTION public.rpc_sync_batch(p_mutations JSONB)
RETURNS JSONB
LANGUAGE sql
SECURITY INVOKER
SET search_path = public
AS $$
  SELECT public.rpc_sync_batch_v2(p_mutations);
$$;
REVOKE ALL ON FUNCTION public.rpc_sync_batch(JSONB) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.rpc_sync_batch(JSONB) TO authenticated;

ALTER FUNCTION public.rpc_transfer_funds(
  UUID, UUID, UUID, UUID, UUID, UUID, BIGINT, DATE, VARCHAR, VARCHAR
) SET SCHEMA private;
ALTER FUNCTION private.rpc_transfer_funds(
  UUID, UUID, UUID, UUID, UUID, UUID, BIGINT, DATE, VARCHAR, VARCHAR
) RENAME TO rpc_transfer_funds_ledger_guarded;
REVOKE ALL ON FUNCTION private.rpc_transfer_funds_ledger_guarded(
  UUID, UUID, UUID, UUID, UUID, UUID, BIGINT, DATE, VARCHAR, VARCHAR
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.rpc_transfer_funds_ledger_guarded(
  UUID, UUID, UUID, UUID, UUID, UUID, BIGINT, DATE, VARCHAR, VARCHAR
) TO authenticated;

CREATE OR REPLACE FUNCTION public.rpc_transfer_funds(
  p_client_mutation_id UUID,
  p_transfer_group_id UUID,
  p_from_wallet_id UUID,
  p_to_wallet_id UUID,
  p_out_tx_id UUID,
  p_in_tx_id UUID,
  p_amount_centavos BIGINT,
  p_tx_date DATE,
  p_time_label VARCHAR,
  p_note VARCHAR DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, private
AS $$
DECLARE
  v_previous_write TEXT := current_setting('inout.ledger_write', TRUE);
  v_result JSONB;
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED';
  END IF;
  PERFORM set_config('inout.ledger_write', 'on', TRUE);
  v_result := private.rpc_transfer_funds_ledger_guarded(
    p_client_mutation_id, p_transfer_group_id, p_from_wallet_id,
    p_to_wallet_id, p_out_tx_id, p_in_tx_id, p_amount_centavos,
    p_tx_date, p_time_label, p_note
  );
  PERFORM set_config(
    'inout.ledger_write',
    COALESCE(v_previous_write, 'off'),
    TRUE
  );
  RETURN v_result;
END;
$$;
REVOKE ALL ON FUNCTION public.rpc_transfer_funds(
  UUID, UUID, UUID, UUID, UUID, UUID, BIGINT, DATE, VARCHAR, VARCHAR
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.rpc_transfer_funds(
  UUID, UUID, UUID, UUID, UUID, UUID, BIGINT, DATE, VARCHAR, VARCHAR
) TO authenticated;

ALTER FUNCTION public.rpc_delete_transfer_pair(
  UUID, UUID, UUID, INTEGER, UUID, INTEGER
) SET SCHEMA private;
ALTER FUNCTION private.rpc_delete_transfer_pair(
  UUID, UUID, UUID, INTEGER, UUID, INTEGER
) RENAME TO rpc_delete_transfer_pair_ledger_guarded;
REVOKE ALL ON FUNCTION private.rpc_delete_transfer_pair_ledger_guarded(
  UUID, UUID, UUID, INTEGER, UUID, INTEGER
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.rpc_delete_transfer_pair_ledger_guarded(
  UUID, UUID, UUID, INTEGER, UUID, INTEGER
) TO authenticated;

CREATE OR REPLACE FUNCTION public.rpc_delete_transfer_pair(
  p_client_mutation_id UUID,
  p_transfer_group_id UUID,
  p_out_transaction_id UUID,
  p_out_base_version INTEGER,
  p_in_transaction_id UUID,
  p_in_base_version INTEGER
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, private
AS $$
DECLARE
  v_previous_write TEXT := current_setting('inout.ledger_write', TRUE);
  v_result JSONB;
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED';
  END IF;
  PERFORM set_config('inout.ledger_write', 'on', TRUE);
  v_result := private.rpc_delete_transfer_pair_ledger_guarded(
    p_client_mutation_id, p_transfer_group_id, p_out_transaction_id,
    p_out_base_version, p_in_transaction_id, p_in_base_version
  );
  PERFORM set_config(
    'inout.ledger_write',
    COALESCE(v_previous_write, 'off'),
    TRUE
  );
  RETURN v_result;
END;
$$;
REVOKE ALL ON FUNCTION public.rpc_delete_transfer_pair(
  UUID, UUID, UUID, INTEGER, UUID, INTEGER
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.rpc_delete_transfer_pair(
  UUID, UUID, UUID, INTEGER, UUID, INTEGER
) TO authenticated;

ALTER FUNCTION public.rpc_soft_delete_wallet(UUID, UUID) SET SCHEMA private;
ALTER FUNCTION private.rpc_soft_delete_wallet(UUID, UUID)
  RENAME TO rpc_soft_delete_wallet_ledger_guarded;
REVOKE ALL ON FUNCTION private.rpc_soft_delete_wallet_ledger_guarded(
  UUID, UUID
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.rpc_soft_delete_wallet_ledger_guarded(
  UUID, UUID
) TO authenticated;

CREATE OR REPLACE FUNCTION public.rpc_soft_delete_wallet(
  p_client_mutation_id UUID,
  p_wallet_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, private
AS $$
DECLARE
  v_previous_write TEXT := current_setting('inout.ledger_write', TRUE);
  v_result JSONB;
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED';
  END IF;
  PERFORM set_config('inout.ledger_write', 'on', TRUE);
  v_result := private.rpc_soft_delete_wallet_ledger_guarded(
    p_client_mutation_id, p_wallet_id
  );
  PERFORM set_config(
    'inout.ledger_write',
    COALESCE(v_previous_write, 'off'),
    TRUE
  );
  RETURN v_result;
END;
$$;
REVOKE ALL ON FUNCTION public.rpc_soft_delete_wallet(UUID, UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.rpc_soft_delete_wallet(UUID, UUID)
  TO authenticated;

-- Only server-side RPC entry points may create mutation receipts. Their
-- SECURITY DEFINER context supplies table privileges after client INSERT is
-- revoked; row ownership remains bound to auth.uid() in the RPC call chain.
REVOKE ALL ON SCHEMA private FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA private
  FROM PUBLIC, anon, authenticated;
REVOKE INSERT ON TABLE public.processed_mutations
  FROM PUBLIC, anon, authenticated;

ALTER FUNCTION public.rpc_sync_batch_v2(JSONB) SECURITY DEFINER;
ALTER FUNCTION public.rpc_sync_batch_v2(JSONB) SET search_path = pg_catalog;
ALTER FUNCTION public.rpc_transfer_funds(
  UUID, UUID, UUID, UUID, UUID, UUID, BIGINT, DATE, VARCHAR, VARCHAR
) SECURITY DEFINER;
ALTER FUNCTION public.rpc_transfer_funds(
  UUID, UUID, UUID, UUID, UUID, UUID, BIGINT, DATE, VARCHAR, VARCHAR
) SET search_path = pg_catalog;
ALTER FUNCTION public.rpc_delete_transfer_pair(
  UUID, UUID, UUID, INTEGER, UUID, INTEGER
) SECURITY DEFINER;
ALTER FUNCTION public.rpc_delete_transfer_pair(
  UUID, UUID, UUID, INTEGER, UUID, INTEGER
) SET search_path = pg_catalog;
ALTER FUNCTION public.rpc_soft_delete_wallet(UUID, UUID) SECURITY DEFINER;
ALTER FUNCTION public.rpc_soft_delete_wallet(UUID, UUID)
  SET search_path = pg_catalog;
