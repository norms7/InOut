-- Apply only to an approved staging project after schema identity verification.
-- Never expose the private schema through the Supabase Data API.

ALTER FUNCTION public.rpc_transfer_funds(
  UUID, UUID, UUID, UUID, UUID, UUID, BIGINT, DATE, VARCHAR, VARCHAR
) SET SCHEMA private;
ALTER FUNCTION private.rpc_transfer_funds(
  UUID, UUID, UUID, UUID, UUID, UUID, BIGINT, DATE, VARCHAR, VARCHAR
) RENAME TO rpc_transfer_funds_legacy;
REVOKE ALL ON FUNCTION private.rpc_transfer_funds_legacy(
  UUID, UUID, UUID, UUID, UUID, UUID, BIGINT, DATE, VARCHAR, VARCHAR
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.rpc_transfer_funds_legacy(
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
SET search_path = public
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_result JSONB;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED';
  END IF;
  IF p_client_mutation_id IS NULL OR p_transfer_group_id IS NULL THEN
    RAISE EXCEPTION 'INVALID_TRANSFER_PARAMETERS';
  END IF;

  PERFORM pg_advisory_xact_lock(
    hashtext(v_user_id::TEXT),
    hashtext(p_transfer_group_id::TEXT)
  );

  IF EXISTS (
    SELECT 1
    FROM public.processed_mutations
    WHERE user_id = v_user_id
      AND entity_type = 'transfer_pair_delete'
      AND entity_id = p_transfer_group_id
  ) THEN
    INSERT INTO public.processed_mutations (
      client_mutation_id, user_id, entity_type, entity_id
    ) VALUES (
      p_client_mutation_id, v_user_id, 'transfer_pair', p_transfer_group_id
    )
    ON CONFLICT (client_mutation_id) DO NOTHING;

    RETURN jsonb_build_object(
      'status', 'already_applied',
      'transfer_group_id', p_transfer_group_id
    );
  END IF;

  PERFORM set_config('inout.transfer_pair_operation', 'on', TRUE);
  v_result := private.rpc_transfer_funds_legacy(
    p_client_mutation_id,
    p_transfer_group_id,
    p_from_wallet_id,
    p_to_wallet_id,
    p_out_tx_id,
    p_in_tx_id,
    p_amount_centavos,
    p_tx_date,
    p_time_label,
    p_note
  );
  PERFORM set_config('inout.transfer_pair_operation', 'off', TRUE);
  RETURN v_result;
END;
$$;
REVOKE ALL ON FUNCTION public.rpc_transfer_funds(
  UUID, UUID, UUID, UUID, UUID, UUID, BIGINT, DATE, VARCHAR, VARCHAR
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.rpc_transfer_funds(
  UUID, UUID, UUID, UUID, UUID, UUID, BIGINT, DATE, VARCHAR, VARCHAR
) TO authenticated;

CREATE OR REPLACE FUNCTION public.guard_transfer_pair_mutation()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
DECLARE
  v_transfer_group_id UUID;
BEGIN
  IF TG_OP = 'DELETE' THEN
    v_transfer_group_id := OLD.transfer_group_id;
  ELSIF TG_OP = 'UPDATE' THEN
    v_transfer_group_id := COALESCE(
      OLD.transfer_group_id,
      NEW.transfer_group_id
    );
  ELSE
    v_transfer_group_id := NEW.transfer_group_id;
  END IF;

  IF v_transfer_group_id IS NOT NULL
     AND current_setting('inout.transfer_pair_operation', TRUE)
       IS DISTINCT FROM 'on' THEN
    RAISE EXCEPTION 'TRANSFER_PAIR_OPERATION_REQUIRED';
  END IF;

  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.guard_transfer_pair_mutation() FROM PUBLIC;
DROP TRIGGER IF EXISTS trg_guard_transfer_pair_mutation
  ON public.transactions;
CREATE TRIGGER trg_guard_transfer_pair_mutation
  BEFORE INSERT OR UPDATE OR DELETE ON public.transactions
  FOR EACH ROW EXECUTE FUNCTION public.guard_transfer_pair_mutation();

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
SET search_path = public
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_out public.transactions%ROWTYPE;
  v_in public.transactions%ROWTYPE;
  v_source public.wallets%ROWTYPE;
  v_destination public.wallets%ROWTYPE;
  v_total_rows INTEGER;
  v_active_rows INTEGER;
  v_server_version INTEGER;
  v_snapshot JSONB;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED';
  END IF;
  IF p_client_mutation_id IS NULL
     OR p_transfer_group_id IS NULL
     OR p_out_transaction_id IS NULL
     OR p_in_transaction_id IS NULL
     OR p_out_base_version IS NULL
     OR p_in_base_version IS NULL THEN
    RAISE EXCEPTION 'INVALID_TRANSFER_DELETE_PAYLOAD';
  END IF;

  PERFORM pg_advisory_xact_lock(
    hashtext(v_user_id::TEXT),
    hashtext(p_transfer_group_id::TEXT)
  );

  IF EXISTS (
    SELECT 1
    FROM public.processed_mutations
    WHERE client_mutation_id = p_client_mutation_id
      AND user_id = v_user_id
  ) THEN
    RETURN jsonb_build_object('status', 'already_applied');
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.processed_mutations
    WHERE user_id = v_user_id
      AND entity_type = 'transfer_pair_delete'
      AND entity_id = p_transfer_group_id
  ) THEN
    INSERT INTO public.processed_mutations (
      client_mutation_id, user_id, entity_type, entity_id
    ) VALUES (
      p_client_mutation_id, v_user_id, 'transfer_pair_delete',
      p_transfer_group_id
    )
    ON CONFLICT (client_mutation_id) DO NOTHING;
    RETURN jsonb_build_object('status', 'already_applied');
  END IF;

  SELECT count(*), count(*) FILTER (WHERE deleted_at IS NULL)
  INTO v_total_rows, v_active_rows
  FROM public.transactions
  WHERE user_id = v_user_id
    AND transfer_group_id = p_transfer_group_id;

  IF v_total_rows = 0 THEN
    INSERT INTO public.processed_mutations (
      client_mutation_id, user_id, entity_type, entity_id
    ) VALUES (
      p_client_mutation_id, v_user_id, 'transfer_pair_delete',
      p_transfer_group_id
    );
    RETURN jsonb_build_object('status', 'applied');
  END IF;

  SELECT * INTO v_out
  FROM public.transactions
  WHERE id = p_out_transaction_id
    AND user_id = v_user_id
    AND transfer_group_id = p_transfer_group_id
    AND type = 'expense'
  FOR UPDATE;

  SELECT * INTO v_in
  FROM public.transactions
  WHERE id = p_in_transaction_id
    AND user_id = v_user_id
    AND transfer_group_id = p_transfer_group_id
    AND type = 'income'
  FOR UPDATE;

  SELECT COALESCE(jsonb_agg(to_jsonb(t) ORDER BY t.id), '[]'::JSONB),
         COALESCE(max(t.version), 0)
  INTO v_snapshot, v_server_version
  FROM public.transactions t
  WHERE t.user_id = v_user_id
    AND t.transfer_group_id = p_transfer_group_id;

  IF v_total_rows <> 2
     OR v_active_rows <> 2
     OR v_out.id IS NULL
     OR v_in.id IS NULL
     OR v_out.amount_centavos <> v_in.amount_centavos
     OR v_out.wallet_id = v_in.wallet_id THEN
    RETURN jsonb_build_object(
      'status', 'conflict',
      'server_version', v_server_version,
      'server_transaction', jsonb_build_object(
        'transfer_group_id', p_transfer_group_id,
        'transactions', v_snapshot
      )
    );
  END IF;

  IF v_out.version <> p_out_base_version
     OR v_in.version <> p_in_base_version THEN
    RETURN jsonb_build_object(
      'status', 'conflict',
      'server_version', v_server_version,
      'server_transaction', jsonb_build_object(
        'transfer_group_id', p_transfer_group_id,
        'transactions', v_snapshot
      )
    );
  END IF;

  IF v_out.wallet_id < v_in.wallet_id THEN
    SELECT * INTO v_source
    FROM public.wallets
    WHERE id = v_out.wallet_id AND user_id = v_user_id
    FOR UPDATE;
    SELECT * INTO v_destination
    FROM public.wallets
    WHERE id = v_in.wallet_id AND user_id = v_user_id
    FOR UPDATE;
  ELSE
    SELECT * INTO v_destination
    FROM public.wallets
    WHERE id = v_in.wallet_id AND user_id = v_user_id
    FOR UPDATE;
    SELECT * INTO v_source
    FROM public.wallets
    WHERE id = v_out.wallet_id AND user_id = v_user_id
    FOR UPDATE;
  END IF;

  IF v_source.id IS NULL OR v_destination.id IS NULL THEN
    RETURN jsonb_build_object(
      'status', 'conflict',
      'server_version', v_server_version,
      'server_transaction', jsonb_build_object(
        'transfer_group_id', p_transfer_group_id,
        'transactions', v_snapshot
      )
    );
  END IF;

  UPDATE public.wallets
  SET balance_centavos = balance_centavos + v_out.amount_centavos,
      total_spent_centavos =
        GREATEST(total_spent_centavos - v_out.amount_centavos, 0)
  WHERE id = v_source.id AND user_id = v_user_id;

  UPDATE public.wallets
  SET balance_centavos = balance_centavos - v_in.amount_centavos,
      total_received_centavos =
        GREATEST(total_received_centavos - v_in.amount_centavos, 0)
  WHERE id = v_destination.id AND user_id = v_user_id;

  PERFORM set_config('inout.transfer_pair_operation', 'on', TRUE);
  UPDATE public.transactions
  SET deleted_at = now()
  WHERE user_id = v_user_id
    AND transfer_group_id = p_transfer_group_id
    AND id IN (p_out_transaction_id, p_in_transaction_id)
    AND deleted_at IS NULL;
  PERFORM set_config('inout.transfer_pair_operation', 'off', TRUE);

  INSERT INTO public.processed_mutations (
    client_mutation_id, user_id, entity_type, entity_id
  ) VALUES (
    p_client_mutation_id, v_user_id, 'transfer_pair_delete',
    p_transfer_group_id
  );

  RETURN jsonb_build_object('status', 'applied');
END;
$$;
REVOKE ALL ON FUNCTION public.rpc_delete_transfer_pair(
  UUID, UUID, UUID, INTEGER, UUID, INTEGER
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.rpc_delete_transfer_pair(
  UUID, UUID, UUID, INTEGER, UUID, INTEGER
) TO authenticated;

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
DECLARE
  v_user_id UUID := auth.uid();
  v_transaction public.transactions%ROWTYPE;
BEGIN
  IF current_setting('inout.version_check_passed', TRUE)
       IS DISTINCT FROM 'on' THEN
    RAISE EXCEPTION 'VERSION_CHECK_REQUIRED';
  END IF;

  SELECT * INTO v_transaction
  FROM public.transactions
  WHERE id = p_id AND user_id = v_user_id
  FOR UPDATE;

  IF v_transaction.transfer_group_id IS NOT NULL THEN
    RETURN jsonb_build_object(
      'status', 'conflict',
      'server_version', v_transaction.version,
      'server_transaction', to_jsonb(v_transaction)
    );
  END IF;

  RETURN private.rpc_upsert_transaction_legacy(
    p_client_mutation_id,
    p_id,
    p_wallet_id,
    p_category_id,
    p_title,
    p_amount_centavos,
    p_type,
    p_tx_date,
    p_time_label,
    p_occurred_at,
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
DECLARE
  v_user_id UUID := auth.uid();
  v_transaction public.transactions%ROWTYPE;
BEGIN
  IF current_setting('inout.version_check_passed', TRUE)
       IS DISTINCT FROM 'on' THEN
    RAISE EXCEPTION 'VERSION_CHECK_REQUIRED';
  END IF;

  SELECT * INTO v_transaction
  FROM public.transactions
  WHERE id = p_transaction_id
    AND user_id = v_user_id
    AND deleted_at IS NULL
  FOR UPDATE;

  IF v_transaction.transfer_group_id IS NOT NULL THEN
    RETURN jsonb_build_object(
      'status', 'conflict',
      'server_version', v_transaction.version,
      'server_transaction', to_jsonb(v_transaction)
    );
  END IF;

  RETURN private.rpc_soft_delete_transaction_legacy(
    p_client_mutation_id,
    p_transaction_id
  );
END;
$$;
REVOKE ALL ON FUNCTION public.rpc_soft_delete_transaction(UUID, UUID)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.rpc_soft_delete_transaction(UUID, UUID)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.rpc_soft_delete_wallet(
  p_client_mutation_id UUID,
  p_wallet_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_active_count INTEGER;
  v_wallet public.wallets%ROWTYPE;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.processed_mutations
    WHERE client_mutation_id = p_client_mutation_id AND user_id = v_user_id
  ) THEN
    SELECT * INTO v_wallet
    FROM public.wallets
    WHERE id = p_wallet_id AND user_id = v_user_id;
    RETURN jsonb_build_object('status', 'already_applied', 'wallet', to_jsonb(v_wallet));
  END IF;

  SELECT * INTO v_wallet
  FROM public.wallets
  WHERE id = p_wallet_id
    AND user_id = v_user_id
    AND deleted_at IS NULL
  FOR UPDATE;

  IF v_wallet.id IS NULL THEN
    RAISE EXCEPTION 'WALLET_NOT_FOUND_OR_FORBIDDEN';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.transactions
    WHERE user_id = v_user_id
      AND wallet_id = p_wallet_id
      AND transfer_group_id IS NOT NULL
      AND deleted_at IS NULL
  ) THEN
    RAISE EXCEPTION 'WALLET_HAS_ACTIVE_TRANSFERS';
  END IF;

  SELECT count(*) INTO v_active_count
  FROM public.wallets
  WHERE user_id = v_user_id AND deleted_at IS NULL;

  IF v_active_count <= 1 THEN
    RAISE EXCEPTION 'LAST_WALLET_DELETE';
  END IF;

  UPDATE public.wallets
  SET deleted_at = now()
  WHERE id = p_wallet_id AND user_id = v_user_id AND deleted_at IS NULL
  RETURNING * INTO v_wallet;

  IF v_wallet.id IS NULL THEN
    RAISE EXCEPTION 'WALLET_NOT_FOUND_OR_FORBIDDEN';
  END IF;

  UPDATE public.transactions
  SET deleted_at = now()
  WHERE wallet_id = p_wallet_id
    AND user_id = v_user_id
    AND deleted_at IS NULL;

  INSERT INTO public.processed_mutations (
    client_mutation_id, user_id, entity_type, entity_id
  ) VALUES (
    p_client_mutation_id, v_user_id, 'wallet', p_wallet_id
  );

  RETURN jsonb_build_object('status', 'applied', 'wallet', to_jsonb(v_wallet));
END;
$$;
REVOKE ALL ON FUNCTION public.rpc_soft_delete_wallet(UUID, UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.rpc_soft_delete_wallet(UUID, UUID)
  TO authenticated;

ALTER FUNCTION public.rpc_sync_batch_v2(JSONB) SET SCHEMA private;
ALTER FUNCTION private.rpc_sync_batch_v2(JSONB)
  RENAME TO rpc_sync_batch_v2_versioned;
REVOKE ALL ON FUNCTION private.rpc_sync_batch_v2_versioned(JSONB)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.rpc_sync_batch_v2_versioned(JSONB)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.rpc_sync_batch_v2(
  p_mutations JSONB
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, private
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_item JSONB;
  v_results JSONB := '[]'::JSONB;
  v_entity_type TEXT;
  v_operation TEXT;
  v_entity_id UUID;
  v_mutation_id UUID;
  v_payload JSONB;
  v_result JSONB;
  v_acknowledgement JSONB;
  v_transaction public.transactions%ROWTYPE;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED';
  END IF;
  IF jsonb_typeof(p_mutations) IS DISTINCT FROM 'array'
     OR jsonb_array_length(p_mutations) > 50 THEN
    RAISE EXCEPTION 'INVALID_BATCH_SIZE';
  END IF;

  FOR v_item IN SELECT * FROM jsonb_array_elements(p_mutations)
  LOOP
    v_entity_type := v_item ->> 'entity_type';
    v_operation := v_item ->> 'operation';
    v_entity_id := (v_item ->> 'entity_id')::UUID;
    v_mutation_id := (v_item ->> 'client_mutation_id')::UUID;
    v_payload := COALESCE(v_item -> 'payload', '{}'::JSONB);

    IF v_entity_type = 'transfer_pair' AND v_operation = 'DELETE' THEN
      v_result := public.rpc_delete_transfer_pair(
        v_mutation_id,
        v_entity_id,
        (v_payload ->> 'out_transaction_id')::UUID,
        (v_payload ->> 'out_base_version')::INTEGER,
        (v_payload ->> 'in_transaction_id')::UUID,
        (v_payload ->> 'in_base_version')::INTEGER
      );
      v_acknowledgement := jsonb_build_object(
        'client_mutation_id', v_mutation_id,
        'status', v_result ->> 'status'
      );
      IF v_result ->> 'status' = 'conflict' THEN
        v_acknowledgement := v_acknowledgement || jsonb_build_object(
          'server_version', v_result -> 'server_version',
          'server_transaction', v_result -> 'server_transaction'
        );
      END IF;
      v_results := v_results || jsonb_build_array(v_acknowledgement);
    ELSIF v_entity_type = 'transaction' AND v_operation = 'UPSERT' THEN
      SELECT * INTO v_transaction
      FROM public.transactions
      WHERE id = v_entity_id AND user_id = v_user_id
      FOR UPDATE;

      IF FOUND AND v_transaction.transfer_group_id IS NOT NULL THEN
        v_acknowledgement := jsonb_build_object(
          'client_mutation_id', v_mutation_id,
          'status', 'conflict',
          'server_version', v_transaction.version,
          'server_transaction', to_jsonb(v_transaction)
        );
        v_results := v_results || jsonb_build_array(v_acknowledgement);
      ELSE
        v_result := private.rpc_sync_batch_v2_versioned(
          jsonb_build_array(v_item)
        );
        v_results := v_results || COALESCE(v_result -> 'results', '[]'::JSONB);
      END IF;
    ELSIF v_entity_type = 'transaction' AND v_operation = 'DELETE' THEN
      SELECT * INTO v_transaction
      FROM public.transactions
      WHERE id = v_entity_id AND user_id = v_user_id
      FOR UPDATE;

      IF FOUND AND v_transaction.transfer_group_id IS NOT NULL THEN
        v_acknowledgement := jsonb_build_object(
          'client_mutation_id', v_mutation_id,
          'status', 'conflict',
          'server_version', v_transaction.version,
          'server_transaction', to_jsonb(v_transaction)
        );
        v_results := v_results || jsonb_build_array(v_acknowledgement);
      ELSE
        v_result := private.rpc_sync_batch_v2_versioned(
          jsonb_build_array(v_item)
        );
        v_results := v_results || COALESCE(v_result -> 'results', '[]'::JSONB);
      END IF;
    ELSE
      v_result := private.rpc_sync_batch_v2_versioned(
        jsonb_build_array(v_item)
      );
      v_results := v_results || COALESCE(v_result -> 'results', '[]'::JSONB);
    END IF;
  END LOOP;

  RETURN jsonb_build_object(
    'server_time',
    to_char(now() AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'),
    'results',
    v_results
  );
END;
$$;
REVOKE ALL ON FUNCTION public.rpc_sync_batch_v2(JSONB) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.rpc_sync_batch_v2(JSONB) TO authenticated;
