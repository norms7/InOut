-- Version-aware wrapper for offline mutation batches.
-- Apply only to a verified staging project after explicit approval.
-- Keep the private schema excluded from the Supabase Data API exposed schemas.
CREATE SCHEMA IF NOT EXISTS private;
REVOKE ALL ON SCHEMA private FROM PUBLIC;
GRANT USAGE ON SCHEMA private TO authenticated;

ALTER FUNCTION public.rpc_upsert_transaction(
  UUID, UUID, UUID, UUID, VARCHAR, BIGINT, VARCHAR, DATE, VARCHAR,
  TIMESTAMPTZ, VARCHAR
) SET SCHEMA private;
ALTER FUNCTION private.rpc_upsert_transaction(
  UUID, UUID, UUID, UUID, VARCHAR, BIGINT, VARCHAR, DATE, VARCHAR,
  TIMESTAMPTZ, VARCHAR
) RENAME TO rpc_upsert_transaction_legacy;
REVOKE ALL ON FUNCTION private.rpc_upsert_transaction_legacy(
  UUID, UUID, UUID, UUID, VARCHAR, BIGINT, VARCHAR, DATE, VARCHAR,
  TIMESTAMPTZ, VARCHAR
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.rpc_upsert_transaction_legacy(
  UUID, UUID, UUID, UUID, VARCHAR, BIGINT, VARCHAR, DATE, VARCHAR,
  TIMESTAMPTZ, VARCHAR
) TO authenticated;

ALTER FUNCTION public.rpc_soft_delete_transaction(UUID, UUID) SET SCHEMA private;
ALTER FUNCTION private.rpc_soft_delete_transaction(UUID, UUID)
  RENAME TO rpc_soft_delete_transaction_legacy;
REVOKE ALL ON FUNCTION private.rpc_soft_delete_transaction_legacy(UUID, UUID)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.rpc_soft_delete_transaction_legacy(UUID, UUID)
  TO authenticated;

ALTER FUNCTION public.rpc_sync_batch(JSONB) SET SCHEMA private;
ALTER FUNCTION private.rpc_sync_batch(JSONB) RENAME TO rpc_sync_batch_legacy;
REVOKE ALL ON FUNCTION private.rpc_sync_batch_legacy(JSONB) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.rpc_sync_batch_legacy(JSONB) TO authenticated;

CREATE OR REPLACE FUNCTION public.rpc_upsert_transaction(
  p_client_mutation_id UUID,
  p_id UUID,
  p_wallet_id UUID,
  p_category_id UUID,
  p_title VARCHAR,
  p_amount_centavos BIGINT,
  p_type VARCHAR,
  p_tx_date DATE,
  p_time_label VARCHAR,
  p_occurred_at TIMESTAMPTZ DEFAULT now(),
  p_notes VARCHAR DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, private
AS $$
BEGIN
  IF current_setting('inout.version_check_passed', TRUE) IS DISTINCT FROM 'on' THEN
    RAISE EXCEPTION 'VERSION_CHECK_REQUIRED';
  END IF;
  RETURN private.rpc_upsert_transaction_legacy(
    p_client_mutation_id, p_id, p_wallet_id, p_category_id, p_title,
    p_amount_centavos, p_type, p_tx_date, p_time_label, p_occurred_at,
    p_notes
  );
END;
$$;
REVOKE ALL ON FUNCTION public.rpc_upsert_transaction(
  UUID, UUID, UUID, UUID, VARCHAR, BIGINT, VARCHAR, DATE, VARCHAR,
  TIMESTAMPTZ, VARCHAR
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.rpc_upsert_transaction(
  UUID, UUID, UUID, UUID, VARCHAR, BIGINT, VARCHAR, DATE, VARCHAR,
  TIMESTAMPTZ, VARCHAR
) TO authenticated;

CREATE OR REPLACE FUNCTION public.rpc_soft_delete_transaction(
  p_client_mutation_id UUID,
  p_transaction_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, private
AS $$
BEGIN
  IF current_setting('inout.version_check_passed', TRUE) IS DISTINCT FROM 'on' THEN
    RAISE EXCEPTION 'VERSION_CHECK_REQUIRED';
  END IF;
  RETURN private.rpc_soft_delete_transaction_legacy(
    p_client_mutation_id, p_transaction_id
  );
END;
$$;
REVOKE ALL ON FUNCTION public.rpc_soft_delete_transaction(UUID, UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.rpc_soft_delete_transaction(UUID, UUID)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.rpc_sync_batch_v2(
  p_mutations JSONB
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_item JSONB;
  v_results JSONB := '[]'::JSONB;
  v_entity_type TEXT;
  v_op TEXT;
  v_entity_id UUID;
  v_mut_id UUID;
  v_payload JSONB;
  v_base_version INTEGER;
  v_existing public.transactions%ROWTYPE;
  v_wallet_balance BIGINT;
  v_available_balance BIGINT;
  v_amount BIGINT;
  v_result JSONB;
  v_has_existing BOOLEAN;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED';
  END IF;

  IF jsonb_typeof(p_mutations) <> 'array'
     OR jsonb_array_length(p_mutations) > 50 THEN
    RAISE EXCEPTION 'INVALID_BATCH_SIZE';
  END IF;

  FOR v_item IN SELECT * FROM jsonb_array_elements(p_mutations)
  LOOP
    v_entity_type := v_item ->> 'entity_type';
    v_op := v_item ->> 'operation';
    v_entity_id := (v_item ->> 'entity_id')::UUID;
    v_mut_id := (v_item ->> 'client_mutation_id')::UUID;
    v_payload := COALESCE(v_item -> 'payload', '{}'::JSONB);

    IF v_entity_type = 'transaction' AND v_op IN ('UPSERT', 'DELETE') THEN
      IF EXISTS (
        SELECT 1 FROM public.processed_mutations
        WHERE client_mutation_id = v_mut_id AND user_id = v_user_id
      ) THEN
        v_result := private.rpc_sync_batch_legacy(jsonb_build_array(v_item));
        v_results := v_results || (v_result -> 'results');
        CONTINUE;
      END IF;

      v_has_existing := FALSE;
      IF v_op = 'UPSERT' THEN
        SELECT balance_centavos INTO v_wallet_balance
        FROM public.wallets
        WHERE id = (v_payload ->> 'wallet_id')::UUID
          AND user_id = v_user_id
          AND deleted_at IS NULL
        FOR UPDATE;
      END IF;

      SELECT * INTO v_existing
      FROM public.transactions
      WHERE id = v_entity_id AND user_id = v_user_id
      FOR UPDATE;
      v_has_existing := FOUND;
      v_base_version := COALESCE((v_item ->> 'base_version')::INTEGER, 1);

      IF (v_has_existing AND v_existing.version <> v_base_version)
         OR (NOT v_has_existing AND v_base_version > 1) THEN
        v_results := v_results || jsonb_build_object(
          'client_mutation_id', v_mut_id,
          'status', 'conflict',
          'server_version', CASE WHEN v_has_existing THEN v_existing.version ELSE 0 END,
          'server_transaction', CASE
            WHEN v_has_existing THEN to_jsonb(v_existing)
            ELSE '{}'::JSONB
          END
        );
        CONTINUE;
      END IF;

      IF v_op = 'UPSERT'
         AND v_payload ->> 'type' = 'expense'
         AND v_wallet_balance IS NOT NULL THEN
        v_available_balance := v_wallet_balance;
        IF v_has_existing
           AND v_existing.deleted_at IS NULL
           AND v_existing.wallet_id = (v_payload ->> 'wallet_id')::UUID THEN
          IF v_existing.type = 'expense' THEN
            v_available_balance := v_available_balance + v_existing.amount_centavos;
          ELSE
            v_available_balance := v_available_balance - v_existing.amount_centavos;
          END IF;
        END IF;
        v_amount := (v_payload ->> 'amount_centavos')::BIGINT;

        IF v_amount > v_available_balance THEN
          v_results := v_results || jsonb_build_object(
            'client_mutation_id', v_mut_id,
            'status', 'insufficient_balance'
          );
          CONTINUE;
        END IF;
      END IF;

      PERFORM set_config('inout.version_check_passed', 'on', TRUE);
      v_result := private.rpc_sync_batch_legacy(jsonb_build_array(v_item));
      PERFORM set_config('inout.version_check_passed', 'off', TRUE);
      v_results := v_results || (v_result -> 'results');
    ELSE
      v_result := private.rpc_sync_batch_legacy(jsonb_build_array(v_item));
      v_results := v_results || (v_result -> 'results');
    END IF;
  END LOOP;

  RETURN jsonb_build_object(
    'server_time', to_char(now() AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'),
    'results', v_results
  );
END;
$$;

REVOKE ALL ON FUNCTION public.rpc_sync_batch_v2(JSONB) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.rpc_sync_batch_v2(JSONB) TO authenticated;

CREATE OR REPLACE FUNCTION public.rpc_sync_batch(
  p_mutations JSONB
)
RETURNS JSONB
LANGUAGE sql
SECURITY INVOKER
SET search_path = public
AS $$
  SELECT public.rpc_sync_batch_v2(p_mutations);
$$;

REVOKE ALL ON FUNCTION public.rpc_sync_batch(JSONB) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.rpc_sync_batch(JSONB) TO authenticated;