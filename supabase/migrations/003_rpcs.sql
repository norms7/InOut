-- InOut — Phase 2 Migration 003: Atomic & Idempotent Financial RPC Functions
-- All functions run as SECURITY INVOKER so PostgreSQL RLS always enforces auth.uid().

-- 1. Atomic Transaction Upsert + Wallet Balance Update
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
SET search_path = public
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_existing public.transactions%ROWTYPE;
  v_tx public.transactions%ROWTYPE;
  v_wallet public.wallets%ROWTYPE;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED';
  END IF;

  IF p_amount_centavos IS NULL OR p_amount_centavos <= 0 THEN
    RAISE EXCEPTION 'INVALID_AMOUNT';
  END IF;

  IF p_type NOT IN ('expense', 'income') THEN
    RAISE EXCEPTION 'INVALID_TYPE';
  END IF;

  -- Idempotency check
  IF EXISTS (
    SELECT 1 FROM public.processed_mutations
    WHERE client_mutation_id = p_client_mutation_id AND user_id = v_user_id
  ) THEN
    SELECT * INTO v_tx FROM public.transactions WHERE id = p_id AND user_id = v_user_id;
    SELECT * INTO v_wallet FROM public.wallets WHERE id = p_wallet_id AND user_id = v_user_id;
    RETURN jsonb_build_object(
      'status', 'already_applied',
      'transaction', to_jsonb(v_tx),
      'wallet', to_jsonb(v_wallet)
    );
  END IF;

  -- Verify wallet & category ownership
  SELECT * INTO v_wallet FROM public.wallets
  WHERE id = p_wallet_id AND user_id = v_user_id AND deleted_at IS NULL
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'WALLET_NOT_FOUND_OR_FORBIDDEN';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.categories
    WHERE id = p_category_id AND user_id = v_user_id AND deleted_at IS NULL
  ) THEN
    RAISE EXCEPTION 'CATEGORY_NOT_FOUND_OR_FORBIDDEN';
  END IF;

  SELECT * INTO v_existing FROM public.transactions
  WHERE id = p_id AND user_id = v_user_id
  FOR UPDATE;

  IF FOUND THEN
    -- Reverse old balance effect if not previously soft-deleted
    IF v_existing.deleted_at IS NULL THEN
      IF v_existing.type = 'income' THEN
        UPDATE public.wallets
        SET balance_centavos = balance_centavos - v_existing.amount_centavos,
            total_received_centavos = GREATEST(0, total_received_centavos - v_existing.amount_centavos)
        WHERE id = v_existing.wallet_id AND user_id = v_user_id;
      ELSE
        UPDATE public.wallets
        SET balance_centavos = balance_centavos + v_existing.amount_centavos,
            total_spent_centavos = GREATEST(0, total_spent_centavos - v_existing.amount_centavos)
        WHERE id = v_existing.wallet_id AND user_id = v_user_id;
      END IF;
    END IF;

    UPDATE public.transactions
    SET wallet_id = p_wallet_id,
        category_id = p_category_id,
        title = trim(p_title),
        amount_centavos = p_amount_centavos,
        type = p_type,
        tx_date = p_tx_date,
        time_label = p_time_label,
        occurred_at = COALESCE(p_occurred_at, now()),
        notes = NULLIF(trim(COALESCE(p_notes, '')), ''),
        deleted_at = NULL
    WHERE id = p_id AND user_id = v_user_id
    RETURNING * INTO v_tx;
  ELSE
    INSERT INTO public.transactions (
      id, user_id, wallet_id, category_id, title, amount_centavos, type,
      tx_date, time_label, occurred_at, notes, is_seed
    ) VALUES (
      p_id, v_user_id, p_wallet_id, p_category_id, trim(p_title), p_amount_centavos,
      p_type, p_tx_date, p_time_label, COALESCE(p_occurred_at, now()),
      NULLIF(trim(COALESCE(p_notes, '')), ''), FALSE
    )
    RETURNING * INTO v_tx;
  END IF;

  -- Apply new balance effect
  IF p_type = 'income' THEN
    UPDATE public.wallets
    SET balance_centavos = balance_centavos + p_amount_centavos,
        total_received_centavos = total_received_centavos + p_amount_centavos
    WHERE id = p_wallet_id AND user_id = v_user_id
    RETURNING * INTO v_wallet;
  ELSE
    UPDATE public.wallets
    SET balance_centavos = balance_centavos - p_amount_centavos,
        total_spent_centavos = total_spent_centavos + p_amount_centavos
    WHERE id = p_wallet_id AND user_id = v_user_id
    RETURNING * INTO v_wallet;
  END IF;

  INSERT INTO public.processed_mutations (client_mutation_id, user_id, entity_type, entity_id)
  VALUES (p_client_mutation_id, v_user_id, 'transaction', p_id);

  RETURN jsonb_build_object(
    'status', 'applied',
    'transaction', to_jsonb(v_tx),
    'wallet', to_jsonb(v_wallet)
  );
END;
$$;

-- 2. Atomic Soft Delete Transaction + Wallet Balance Reversal
CREATE OR REPLACE FUNCTION public.rpc_soft_delete_transaction(
  p_client_mutation_id UUID,
  p_transaction_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_tx public.transactions%ROWTYPE;
  v_wallet public.wallets%ROWTYPE;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.processed_mutations
    WHERE client_mutation_id = p_client_mutation_id AND user_id = v_user_id
  ) THEN
    SELECT * INTO v_tx FROM public.transactions WHERE id = p_transaction_id AND user_id = v_user_id;
    RETURN jsonb_build_object('status', 'already_applied', 'transaction', to_jsonb(v_tx));
  END IF;

  SELECT * INTO v_tx FROM public.transactions
  WHERE id = p_transaction_id AND user_id = v_user_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'TRANSACTION_NOT_FOUND';
  END IF;

  IF v_tx.deleted_at IS NULL THEN
    UPDATE public.transactions
    SET deleted_at = now()
    WHERE id = p_transaction_id AND user_id = v_user_id
    RETURNING * INTO v_tx;

    IF v_tx.type = 'income' THEN
      UPDATE public.wallets
      SET balance_centavos = balance_centavos - v_tx.amount_centavos,
          total_received_centavos = GREATEST(0, total_received_centavos - v_tx.amount_centavos)
      WHERE id = v_tx.wallet_id AND user_id = v_user_id
      RETURNING * INTO v_wallet;
    ELSE
      UPDATE public.wallets
      SET balance_centavos = balance_centavos + v_tx.amount_centavos,
          total_spent_centavos = GREATEST(0, total_spent_centavos - v_tx.amount_centavos)
      WHERE id = v_tx.wallet_id AND user_id = v_user_id
      RETURNING * INTO v_wallet;
    END IF;
  END IF;

  INSERT INTO public.processed_mutations (client_mutation_id, user_id, entity_type, entity_id)
  VALUES (p_client_mutation_id, v_user_id, 'transaction', p_transaction_id);

  RETURN jsonb_build_object(
    'status', 'applied',
    'transaction', to_jsonb(v_tx),
    'wallet', to_jsonb(v_wallet)
  );
END;
$$;

-- 3. Atomic Dual-Entry Wallet Transfer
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
  v_from public.wallets%ROWTYPE;
  v_to public.wallets%ROWTYPE;
  v_transfer_cat_id UUID;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED';
  END IF;

  IF p_from_wallet_id = p_to_wallet_id OR p_amount_centavos <= 0 THEN
    RAISE EXCEPTION 'INVALID_TRANSFER_PARAMETERS';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.processed_mutations
    WHERE client_mutation_id = p_client_mutation_id AND user_id = v_user_id
  ) THEN
    SELECT * INTO v_from FROM public.wallets WHERE id = p_from_wallet_id AND user_id = v_user_id;
    SELECT * INTO v_to FROM public.wallets WHERE id = p_to_wallet_id AND user_id = v_user_id;
    RETURN jsonb_build_object(
      'status', 'already_applied',
      'from_wallet', to_jsonb(v_from),
      'to_wallet', to_jsonb(v_to)
    );
  END IF;

  -- Lock wallets in deterministic UUID order to prevent deadlocks
  IF p_from_wallet_id < p_to_wallet_id THEN
    SELECT * INTO v_from FROM public.wallets WHERE id = p_from_wallet_id AND user_id = v_user_id AND deleted_at IS NULL FOR UPDATE;
    SELECT * INTO v_to FROM public.wallets WHERE id = p_to_wallet_id AND user_id = v_user_id AND deleted_at IS NULL FOR UPDATE;
  ELSE
    SELECT * INTO v_to FROM public.wallets WHERE id = p_to_wallet_id AND user_id = v_user_id AND deleted_at IS NULL FOR UPDATE;
    SELECT * INTO v_from FROM public.wallets WHERE id = p_from_wallet_id AND user_id = v_user_id AND deleted_at IS NULL FOR UPDATE;
  END IF;

  IF v_from.id IS NULL OR v_to.id IS NULL THEN
    RAISE EXCEPTION 'WALLET_NOT_FOUND_OR_FORBIDDEN';
  END IF;

  IF v_from.balance_centavos < p_amount_centavos THEN
    RAISE EXCEPTION 'INSUFFICIENT_BALANCE';
  END IF;

  SELECT id INTO v_transfer_cat_id FROM public.categories
  WHERE user_id = v_user_id AND lower(name) = 'transfer' AND deleted_at IS NULL
  LIMIT 1;

  IF v_transfer_cat_id IS NULL THEN
    INSERT INTO public.categories (user_id, name, kind, icon_key, is_system)
    VALUES (v_user_id, 'Transfer', 'transfer', 'swap_horiz', TRUE)
    RETURNING id INTO v_transfer_cat_id;
  END IF;

  INSERT INTO public.transactions (
    id, user_id, wallet_id, category_id, title, amount_centavos, type,
    tx_date, time_label, occurred_at, notes, transfer_group_id, is_seed
  ) VALUES (
    p_out_tx_id, v_user_id, p_from_wallet_id, v_transfer_cat_id,
    'Transfer to ' || v_to.short_name, p_amount_centavos, 'expense',
    p_tx_date, p_time_label, now(),
    COALESCE(NULLIF(trim(COALESCE(p_note, '')), ''), 'Moved from ' || v_from.name || ' to ' || v_to.name),
    p_transfer_group_id, FALSE
  );

  INSERT INTO public.transactions (
    id, user_id, wallet_id, category_id, title, amount_centavos, type,
    tx_date, time_label, occurred_at, notes, transfer_group_id, is_seed
  ) VALUES (
    p_in_tx_id, v_user_id, p_to_wallet_id, v_transfer_cat_id,
    'Transfer from ' || v_from.short_name, p_amount_centavos, 'income',
    p_tx_date, p_time_label, now(),
    COALESCE(NULLIF(trim(COALESCE(p_note, '')), ''), 'Received from ' || v_from.name),
    p_transfer_group_id, FALSE
  );

  UPDATE public.wallets
  SET balance_centavos = balance_centavos - p_amount_centavos,
      total_spent_centavos = total_spent_centavos + p_amount_centavos
  WHERE id = p_from_wallet_id AND user_id = v_user_id
  RETURNING * INTO v_from;

  UPDATE public.wallets
  SET balance_centavos = balance_centavos + p_amount_centavos,
      total_received_centavos = total_received_centavos + p_amount_centavos
  WHERE id = p_to_wallet_id AND user_id = v_user_id
  RETURNING * INTO v_to;

  INSERT INTO public.processed_mutations (client_mutation_id, user_id, entity_type, entity_id)
  VALUES (p_client_mutation_id, v_user_id, 'transfer_pair', p_transfer_group_id);

  RETURN jsonb_build_object(
    'status', 'applied',
    'transfer_group_id', p_transfer_group_id,
    'from_wallet', to_jsonb(v_from),
    'to_wallet', to_jsonb(v_to)
  );
END;
$$;

-- 4. Atomic Soft Delete Wallet (Guarding Last Active Wallet)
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
    SELECT * INTO v_wallet FROM public.wallets WHERE id = p_wallet_id AND user_id = v_user_id;
    RETURN jsonb_build_object('status', 'already_applied', 'wallet', to_jsonb(v_wallet));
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

  UPDATE public.transactions
  SET deleted_at = now()
  WHERE wallet_id = p_wallet_id AND user_id = v_user_id AND deleted_at IS NULL;

  INSERT INTO public.processed_mutations (client_mutation_id, user_id, entity_type, entity_id)
  VALUES (p_client_mutation_id, v_user_id, 'wallet', p_wallet_id);

  RETURN jsonb_build_object('status', 'applied', 'wallet', to_jsonb(v_wallet));
END;
$$;

-- 5. Batch Outbox Sync Processor (up to 50 mutations)
CREATE OR REPLACE FUNCTION public.rpc_sync_batch(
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
  v_mut_id UUID;
  v_entity_type TEXT;
  v_entity_id UUID;
  v_op TEXT;
  v_payload JSONB;
  v_res JSONB;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED';
  END IF;

  IF jsonb_typeof(p_mutations) <> 'array' OR jsonb_array_length(p_mutations) > 50 THEN
    RAISE EXCEPTION 'INVALID_BATCH_SIZE';
  END IF;

  FOR v_item IN SELECT * FROM jsonb_array_elements(p_mutations)
  LOOP
    v_mut_id := (v_item ->> 'client_mutation_id')::UUID;
    v_entity_type := v_item ->> 'entity_type';
    v_entity_id := (v_item ->> 'entity_id')::UUID;
    v_op := v_item ->> 'operation';
    v_payload := COALESCE(v_item -> 'payload', '{}'::JSONB);

    IF EXISTS (
      SELECT 1 FROM public.processed_mutations
      WHERE client_mutation_id = v_mut_id AND user_id = v_user_id
    ) THEN
      v_results := v_results || jsonb_build_object(
        'client_mutation_id', v_mut_id,
        'status', 'already_applied'
      );
      CONTINUE;
    END IF;

    IF v_entity_type = 'profile' AND v_op = 'UPSERT' THEN
      UPDATE public.profiles
      SET full_name = trim(v_payload ->> 'full_name'),
          email = v_payload ->> 'email',
          initials = v_payload ->> 'initials'
      WHERE id = v_user_id;

      INSERT INTO public.processed_mutations (client_mutation_id, user_id, entity_type, entity_id)
      VALUES (v_mut_id, v_user_id, v_entity_type, v_entity_id);
      v_results := v_results || jsonb_build_object('client_mutation_id', v_mut_id, 'status', 'applied');

    ELSIF v_entity_type = 'user_settings' AND v_op = 'UPSERT' THEN
      INSERT INTO public.user_settings (
        user_id, currency, notifications_enabled, dark_mode, hide_balance
      ) VALUES (
        v_user_id,
        COALESCE(v_payload ->> 'currency', 'PHP (₱)'),
        COALESCE((v_payload ->> 'notifications_enabled')::BOOLEAN, TRUE),
        COALESCE((v_payload ->> 'dark_mode')::BOOLEAN, FALSE),
        COALESCE((v_payload ->> 'hide_balance')::BOOLEAN, FALSE)
      )
      ON CONFLICT (user_id) DO UPDATE SET
        currency = EXCLUDED.currency,
        notifications_enabled = EXCLUDED.notifications_enabled,
        dark_mode = EXCLUDED.dark_mode,
        hide_balance = EXCLUDED.hide_balance;

      INSERT INTO public.processed_mutations (client_mutation_id, user_id, entity_type, entity_id)
      VALUES (v_mut_id, v_user_id, v_entity_type, v_entity_id);
      v_results := v_results || jsonb_build_object('client_mutation_id', v_mut_id, 'status', 'applied');

    ELSIF v_entity_type = 'wallet' AND v_op = 'UPSERT' THEN
      INSERT INTO public.wallets (
        id, user_id, name, short_name, account_mask, type_label, compact_type_label,
        theme, balance_centavos, total_received_centavos, total_spent_centavos, sort_order, deleted_at
      ) VALUES (
        v_entity_id,
        v_user_id,
        v_payload ->> 'name',
        v_payload ->> 'short_name',
        v_payload ->> 'account_mask',
        v_payload ->> 'type_label',
        v_payload ->> 'compact_type_label',
        v_payload ->> 'theme',
        COALESCE((v_payload ->> 'balance_centavos')::BIGINT, 0),
        COALESCE((v_payload ->> 'total_received_centavos')::BIGINT, 0),
        COALESCE((v_payload ->> 'total_spent_centavos')::BIGINT, 0),
        COALESCE((v_payload ->> 'sort_order')::INTEGER, 100),
        (v_payload ->> 'deleted_at')::TIMESTAMPTZ
      )
      ON CONFLICT (id) DO UPDATE SET
        name = EXCLUDED.name,
        short_name = EXCLUDED.short_name,
        account_mask = EXCLUDED.account_mask,
        type_label = EXCLUDED.type_label,
        compact_type_label = EXCLUDED.compact_type_label,
        theme = EXCLUDED.theme,
        sort_order = EXCLUDED.sort_order,
        deleted_at = EXCLUDED.deleted_at
      WHERE public.wallets.user_id = v_user_id;

      INSERT INTO public.processed_mutations (client_mutation_id, user_id, entity_type, entity_id)
      VALUES (v_mut_id, v_user_id, v_entity_type, v_entity_id);
      v_results := v_results || jsonb_build_object('client_mutation_id', v_mut_id, 'status', 'applied');

    ELSIF v_entity_type = 'wallet' AND v_op = 'DELETE' THEN
      v_res := public.rpc_soft_delete_wallet(v_mut_id, v_entity_id);
      v_results := v_results || jsonb_build_object('client_mutation_id', v_mut_id, 'status', v_res ->> 'status');

    ELSIF v_entity_type = 'category' AND v_op = 'UPSERT' THEN
      INSERT INTO public.categories (id, user_id, name, kind, icon_key, is_system, deleted_at)
      VALUES (
        v_entity_id,
        v_user_id,
        v_payload ->> 'name',
        COALESCE(v_payload ->> 'kind', 'expense'),
        COALESCE(v_payload ->> 'icon_key', 'category'),
        COALESCE((v_payload ->> 'is_system')::BOOLEAN, FALSE),
        (v_payload ->> 'deleted_at')::TIMESTAMPTZ
      )
      ON CONFLICT (id) DO UPDATE SET
        name = EXCLUDED.name,
        icon_key = EXCLUDED.icon_key,
        deleted_at = EXCLUDED.deleted_at
      WHERE public.categories.user_id = v_user_id;

      INSERT INTO public.processed_mutations (client_mutation_id, user_id, entity_type, entity_id)
      VALUES (v_mut_id, v_user_id, v_entity_type, v_entity_id);
      v_results := v_results || jsonb_build_object('client_mutation_id', v_mut_id, 'status', 'applied');

    ELSIF v_entity_type = 'budget' AND v_op = 'UPSERT' THEN
      INSERT INTO public.budgets (
        id, user_id, category_id, period_month, limit_centavos, deleted_at
      ) VALUES (
        v_entity_id,
        v_user_id,
        (v_payload ->> 'category_id')::UUID,
        v_payload ->> 'period_month',
        (v_payload ->> 'limit_centavos')::BIGINT,
        (v_payload ->> 'deleted_at')::TIMESTAMPTZ
      )
      ON CONFLICT (user_id, category_id, period_month) DO UPDATE SET
        limit_centavos = EXCLUDED.limit_centavos,
        deleted_at = EXCLUDED.deleted_at;

      INSERT INTO public.processed_mutations (client_mutation_id, user_id, entity_type, entity_id)
      VALUES (v_mut_id, v_user_id, v_entity_type, v_entity_id);
      v_results := v_results || jsonb_build_object('client_mutation_id', v_mut_id, 'status', 'applied');

    ELSIF v_entity_type = 'transaction' AND v_op = 'UPSERT' THEN
      v_res := public.rpc_upsert_transaction(
        v_mut_id,
        v_entity_id,
        (v_payload ->> 'wallet_id')::UUID,
        (v_payload ->> 'category_id')::UUID,
        v_payload ->> 'title',
        (v_payload ->> 'amount_centavos')::BIGINT,
        v_payload ->> 'type',
        (v_payload ->> 'tx_date')::DATE,
        v_payload ->> 'time_label',
        COALESCE((v_payload ->> 'occurred_at')::TIMESTAMPTZ, now()),
        v_payload ->> 'notes'
      );
      v_results := v_results || jsonb_build_object('client_mutation_id', v_mut_id, 'status', v_res ->> 'status');

    ELSIF v_entity_type = 'transaction' AND v_op = 'DELETE' THEN
      v_res := public.rpc_soft_delete_transaction(v_mut_id, v_entity_id);
      v_results := v_results || jsonb_build_object('client_mutation_id', v_mut_id, 'status', v_res ->> 'status');

    ELSIF v_entity_type = 'transfer_pair' AND v_op = 'TRANSFER' THEN
      v_res := public.rpc_transfer_funds(
        v_mut_id,
        v_entity_id,
        (v_payload ->> 'from_wallet_id')::UUID,
        (v_payload ->> 'to_wallet_id')::UUID,
        (v_payload ->> 'out_tx_id')::UUID,
        (v_payload ->> 'in_tx_id')::UUID,
        (v_payload ->> 'amount_centavos')::BIGINT,
        (v_payload ->> 'tx_date')::DATE,
        v_payload ->> 'time_label',
        v_payload ->> 'note'
      );
      v_results := v_results || jsonb_build_object('client_mutation_id', v_mut_id, 'status', v_res ->> 'status');
    ELSE
      RAISE EXCEPTION 'UNSUPPORTED_MUTATION_%_%', v_entity_type, v_op;
    END IF;
  END LOOP;

  RETURN jsonb_build_object(
    'server_time', to_char(now() AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'),
    'results', v_results
  );
END;
$$;
