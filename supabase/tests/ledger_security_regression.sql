-- Run only against a fresh disposable database after applying all migrations.
-- The test database must provide anon, authenticated, auth.users, and auth.uid().

INSERT INTO auth.users (id, email, raw_user_meta_data)
VALUES
  (
    '11111111-1111-4111-8111-111111111111',
    'ledger-test-a@example.invalid',
    '{"full_name":"Ledger Test A"}'
  ),
  (
    '22222222-2222-4222-8222-222222222222',
    'ledger-test-b@example.invalid',
    '{"full_name":"Ledger Test B"}'
  );

SELECT set_config(
  'test.user_b_wallet_id',
  (
    SELECT id::TEXT
    FROM public.wallets
    WHERE user_id = '22222222-2222-4222-8222-222222222222'
      AND deleted_at IS NULL
    ORDER BY sort_order
    LIMIT 1
  ),
  FALSE
);

DO $$
BEGIN
  IF has_table_privilege(
    'authenticated', 'public.processed_mutations', 'INSERT'
  ) OR has_table_privilege(
    'anon', 'public.processed_mutations', 'INSERT'
  ) THEN
    RAISE EXCEPTION 'client roles can insert mutation receipts';
  END IF;

  IF has_column_privilege(
    'authenticated', 'public.wallets', 'deleted_at', 'UPDATE'
  ) OR has_column_privilege(
    'authenticated', 'public.wallets', 'balance_centavos', 'UPDATE'
  ) THEN
    RAISE EXCEPTION 'authenticated can directly change protected wallet columns';
  END IF;

  IF NOT has_column_privilege(
    'authenticated', 'public.wallets', 'name', 'UPDATE'
  ) THEN
    RAISE EXCEPTION 'safe wallet metadata updates were revoked';
  END IF;

  IF has_schema_privilege('authenticated', 'private', 'USAGE') THEN
    RAISE EXCEPTION 'authenticated can access private RPC helpers';
  END IF;

  IF has_function_privilege(
    'anon', 'public.rpc_sync_batch_v2(jsonb)', 'EXECUTE'
  ) OR has_function_privilege(
    'anon', 'public.rpc_soft_delete_wallet(uuid,uuid)', 'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'anonymous role can invoke privileged RPCs';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM (
      VALUES
        ('public.rpc_sync_batch_v2(jsonb)'::REGPROCEDURE),
        ('public.rpc_transfer_funds(uuid,uuid,uuid,uuid,uuid,uuid,bigint,date,character varying,character varying)'::REGPROCEDURE),
        ('public.rpc_delete_transfer_pair(uuid,uuid,uuid,integer,uuid,integer)'::REGPROCEDURE),
        ('public.rpc_soft_delete_wallet(uuid,uuid)'::REGPROCEDURE)
    ) AS trusted_functions(function_oid)
    JOIN pg_proc p ON p.oid = trusted_functions.function_oid
    WHERE NOT p.prosecdef
       OR NOT COALESCE(
         p.proconfig @> ARRAY['search_path=pg_catalog'],
         FALSE
       )
  ) THEN
    RAISE EXCEPTION 'trusted RPC lacks SECURITY DEFINER or pinned search_path';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_proc p
    WHERE p.oid = 'public.handle_new_user()'::REGPROCEDURE
      AND p.prosecdef
      AND p.proconfig @> ARRAY['search_path=pg_catalog, public']
  ) THEN
    RAISE EXCEPTION 'signup trigger function lacks a safe search_path';
  END IF;
END;
$$;

BEGIN;
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claim.sub',
  '11111111-1111-4111-8111-111111111111',
  TRUE
);

DO $$
DECLARE
  v_cash_wallet UUID;
  v_secondary_wallet CONSTANT UUID :=
    '33333333-3333-4333-8333-333333333333';
  v_rolled_back_wallet CONSTANT UUID :=
    '23232323-2323-4232-8232-232323232323';
  v_category UUID;
  v_result JSONB;
  v_mutations JSONB;
  v_balance BIGINT;
  v_out_version INTEGER;
  v_in_version INTEGER;
  v_message TEXT;
BEGIN
  SELECT id INTO STRICT v_cash_wallet
  FROM public.wallets
  WHERE user_id = auth.uid()
    AND theme = 'cash'
    AND deleted_at IS NULL;

  SELECT id INTO STRICT v_category
  FROM public.categories
  WHERE user_id = auth.uid()
    AND kind = 'expense'
    AND lower(name) = 'others'
    AND deleted_at IS NULL;

  IF EXISTS (
    SELECT 1
    FROM public.wallets
    WHERE user_id = '22222222-2222-4222-8222-222222222222'
  ) THEN
    RAISE EXCEPTION 'RLS exposed another account wallet';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.profiles
    WHERE id = '22222222-2222-4222-8222-222222222222'
  ) THEN
    RAISE EXCEPTION 'RLS exposed another account profile';
  END IF;

  BEGIN
    INSERT INTO public.processed_mutations (
      client_mutation_id, user_id, entity_type, entity_id
    ) VALUES (
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      auth.uid(),
      'transaction',
      'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
    );
    RAISE EXCEPTION 'authenticated client forged a mutation receipt';
  EXCEPTION
    WHEN insufficient_privilege THEN
      NULL;
  END;

  IF EXISTS (
    SELECT 1 FROM public.processed_mutations
    WHERE client_mutation_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
  ) THEN
    RAISE EXCEPTION 'forged mutation receipt was persisted';
  END IF;

  BEGIN
    PERFORM public.rpc_sync_batch_v2(jsonb_build_array(
      jsonb_build_object(
        'client_mutation_id', '24242424-2424-4242-8242-242424242424',
        'entity_type', 'wallet',
        'entity_id', v_rolled_back_wallet,
        'operation', 'UPSERT',
        'base_version', 0,
        'payload', jsonb_build_object(
          'name', 'Rolled Back Wallet',
          'short_name', 'Rollback',
          'account_mask', 'test',
          'type_label', 'Digital Wallet',
          'compact_type_label', 'Wallet',
          'theme', 'custom',
          'balance_centavos', 0,
          'total_received_centavos', 0,
          'total_spent_centavos', 0,
          'sort_order', 2,
          'deleted_at', NULL
        )
      ),
      jsonb_build_object(
        'client_mutation_id', '25252525-2525-4252-8252-252525252525',
        'entity_type', 'unsupported',
        'entity_id', '26262626-2626-4262-8262-262626262626',
        'operation', 'UPSERT',
        'payload', '{}'::JSONB
      )
    ));
    RAISE EXCEPTION 'invalid batch unexpectedly succeeded';
  EXCEPTION
    WHEN raise_exception THEN
      GET STACKED DIAGNOSTICS v_message = MESSAGE_TEXT;
      IF v_message NOT LIKE 'UNSUPPORTED_MUTATION_%' THEN
        RAISE;
      END IF;
  END;
  IF EXISTS (
    SELECT 1 FROM public.wallets WHERE id = v_rolled_back_wallet
  ) OR EXISTS (
    SELECT 1 FROM public.processed_mutations
    WHERE client_mutation_id = '24242424-2424-4242-8242-242424242424'
  ) THEN
    RAISE EXCEPTION 'failed batch partially persisted a wallet or receipt';
  END IF;

  BEGIN
    UPDATE public.wallets
    SET deleted_at = now()
    WHERE id = v_cash_wallet;
    RAISE EXCEPTION 'authenticated client directly deleted a wallet';
  EXCEPTION
    WHEN insufficient_privilege THEN
      NULL;
  END;

  BEGIN
    PERFORM public.rpc_sync_batch_v2(jsonb_build_array(jsonb_build_object(
      'client_mutation_id', '27272727-2727-4272-8272-272727272727',
      'entity_type', 'wallet',
      'entity_id', v_cash_wallet,
      'operation', 'UPSERT',
      'base_version', 1,
      'payload', jsonb_build_object(
        'name', 'Cash Wallet',
        'short_name', 'Cash',
        'account_mask', 'Physical PHP',
        'type_label', 'On Hand',
        'compact_type_label', 'Physical',
        'theme', 'cash',
        'balance_centavos', 0,
        'total_received_centavos', 0,
        'total_spent_centavos', 0,
        'sort_order', 0,
        'deleted_at', now()
      )
    )));
    RAISE EXCEPTION 'wallet UPSERT bypassed last-wallet deletion protection';
  EXCEPTION
    WHEN raise_exception THEN
      GET STACKED DIAGNOSTICS v_message = MESSAGE_TEXT;
      IF v_message <> 'WALLET_DELETE_REQUIRES_DELETE_OPERATION' THEN
        RAISE;
      END IF;
  END;
  IF NOT EXISTS (
    SELECT 1 FROM public.wallets
    WHERE id = v_cash_wallet AND deleted_at IS NULL
  ) OR EXISTS (
    SELECT 1 FROM public.processed_mutations
    WHERE client_mutation_id = '27272727-2727-4272-8272-272727272727'
  ) THEN
    RAISE EXCEPTION 'rejected wallet UPSERT changed the wallet or receipt log';
  END IF;

  BEGIN
    PERFORM public.rpc_soft_delete_wallet(
      '21212121-2121-4121-8121-212121212121',
      current_setting('test.user_b_wallet_id')::UUID
    );
    RAISE EXCEPTION 'authenticated client deleted another account wallet';
  EXCEPTION
    WHEN raise_exception THEN
      GET STACKED DIAGNOSTICS v_message = MESSAGE_TEXT;
      IF v_message <> 'WALLET_NOT_FOUND_OR_FORBIDDEN' THEN
        RAISE;
      END IF;
  END;

  UPDATE public.wallets
  SET name = 'Cash Wallet Renamed'
  WHERE id = v_cash_wallet;

  v_mutations := jsonb_build_array(jsonb_build_object(
    'client_mutation_id', '44444444-4444-4444-8444-444444444444',
    'entity_type', 'wallet',
    'entity_id', v_secondary_wallet,
    'operation', 'UPSERT',
    'base_version', 0,
    'payload', jsonb_build_object(
      'name', 'Secondary Wallet',
      'short_name', 'Secondary',
      'account_mask', 'test',
      'type_label', 'Digital Wallet',
      'compact_type_label', 'Wallet',
      'theme', 'custom',
      'balance_centavos', 10000,
      'total_received_centavos', 0,
      'total_spent_centavos', 0,
      'sort_order', 1,
      'deleted_at', NULL
    )
  ));
  v_result := public.rpc_sync_batch_v2(v_mutations);
  IF v_result #>> '{results,0,status}' <> 'applied' THEN
    RAISE EXCEPTION 'trusted wallet sync failed: %', v_result;
  END IF;

  v_mutations := jsonb_build_array(jsonb_build_object(
    'client_mutation_id', '55555555-5555-4555-8555-555555555555',
    'entity_type', 'transaction',
    'entity_id', '66666666-6666-4666-8666-666666666666',
    'operation', 'UPSERT',
    'base_version', 0,
    'payload', jsonb_build_object(
      'wallet_id', v_secondary_wallet,
      'category_id', v_category,
      'title', 'Rejected expense',
      'amount_centavos', 10001,
      'type', 'expense',
      'tx_date', CURRENT_DATE,
      'time_label', '12:00'
    )
  ));
  v_result := public.rpc_sync_batch_v2(v_mutations);
  IF v_result #>> '{results,0,status}' <> 'insufficient_balance' THEN
    RAISE EXCEPTION 'expected insufficient-balance rejection: %', v_result;
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.processed_mutations
    WHERE client_mutation_id = '55555555-5555-4555-8555-555555555555'
  ) OR EXISTS (
    SELECT 1 FROM public.transactions
    WHERE id = '66666666-6666-4666-8666-666666666666'
  ) THEN
    RAISE EXCEPTION 'rejected mutation created financial state or receipt';
  END IF;

  v_mutations := jsonb_build_array(jsonb_build_object(
    'client_mutation_id', '77777777-7777-4777-8777-777777777777',
    'entity_type', 'transaction',
    'entity_id', '88888888-8888-4888-8888-888888888888',
    'operation', 'UPSERT',
    'base_version', 0,
    'payload', jsonb_build_object(
      'wallet_id', v_secondary_wallet,
      'category_id', v_category,
      'title', 'Test expense',
      'amount_centavos', 100,
      'type', 'expense',
      'tx_date', CURRENT_DATE,
      'time_label', '12:01'
    )
  ));
  v_result := public.rpc_sync_batch_v2(v_mutations);
  IF v_result #>> '{results,0,status}' <> 'applied' THEN
    RAISE EXCEPTION 'trusted transaction sync failed: %', v_result;
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.processed_mutations
    WHERE client_mutation_id = '77777777-7777-4777-8777-777777777777'
      AND user_id = auth.uid()
      AND entity_id = '88888888-8888-4888-8888-888888888888'
  ) THEN
    RAISE EXCEPTION 'successful transaction did not create its receipt';
  END IF;

  v_result := public.rpc_sync_batch_v2(v_mutations);
  IF v_result #>> '{results,0,status}' <> 'already_applied' THEN
    RAISE EXCEPTION 'legitimate duplicate was not idempotent: %', v_result;
  END IF;
  SELECT balance_centavos INTO STRICT v_balance
  FROM public.wallets WHERE id = v_secondary_wallet;
  IF v_balance <> 9900 OR (
    SELECT count(*) FROM public.transactions
    WHERE id = '88888888-8888-4888-8888-888888888888'
  ) <> 1 OR (
    SELECT count(*) FROM public.processed_mutations
    WHERE client_mutation_id = '77777777-7777-4777-8777-777777777777'
  ) <> 1 THEN
    RAISE EXCEPTION 'duplicate replay changed wallet, transaction, or receipt count';
  END IF;

  v_result := public.rpc_transfer_funds(
    '99999999-9999-4999-8999-999999999999',
    '12121212-1212-4121-8121-121212121212',
    v_secondary_wallet,
    v_cash_wallet,
    '13131313-1313-4131-8131-131313131313',
    '14141414-1414-4141-8141-141414141414',
    1000,
    CURRENT_DATE,
    '12:02',
    'Local regression transfer'
  );
  IF v_result ->> 'status' <> 'applied' THEN
    RAISE EXCEPTION 'trusted transfer failed: %', v_result;
  END IF;
  IF (SELECT balance_centavos FROM public.wallets
      WHERE id = v_secondary_wallet) <> 8900 OR
     (SELECT balance_centavos FROM public.wallets
      WHERE id = v_cash_wallet) <> 1000 OR
     (SELECT count(*) FROM public.transactions
      WHERE transfer_group_id = '12121212-1212-4121-8121-121212121212'
        AND deleted_at IS NULL) <> 2 THEN
    RAISE EXCEPTION 'transfer did not write both legs and wallet effects';
  END IF;

  BEGIN
    PERFORM public.rpc_sync_batch_v2(jsonb_build_array(jsonb_build_object(
      'client_mutation_id', '28282828-2828-4282-8282-282828282828',
      'entity_type', 'wallet',
      'entity_id', v_secondary_wallet,
      'operation', 'UPSERT',
      'base_version', 1,
      'payload', jsonb_build_object(
        'name', 'Secondary Wallet',
        'short_name', 'Secondary',
        'account_mask', 'test',
        'type_label', 'Digital Wallet',
        'compact_type_label', 'Wallet',
        'theme', 'custom',
        'balance_centavos', 8900,
        'total_received_centavos', 0,
        'total_spent_centavos', 0,
        'sort_order', 1,
        'deleted_at', now()
      )
    )));
    RAISE EXCEPTION 'wallet UPSERT bypassed active-transfer deletion protection';
  EXCEPTION
    WHEN raise_exception THEN
      GET STACKED DIAGNOSTICS v_message = MESSAGE_TEXT;
      IF v_message <> 'WALLET_DELETE_REQUIRES_DELETE_OPERATION' THEN
        RAISE;
      END IF;
  END;
  IF NOT EXISTS (
    SELECT 1 FROM public.wallets
    WHERE id = v_secondary_wallet AND deleted_at IS NULL
  ) OR EXISTS (
    SELECT 1 FROM public.processed_mutations
    WHERE client_mutation_id = '28282828-2828-4282-8282-282828282828'
  ) THEN
    RAISE EXCEPTION 'rejected wallet UPSERT changed active-transfer wallet';
  END IF;

  SELECT version INTO STRICT v_out_version
  FROM public.transactions
  WHERE id = '13131313-1313-4131-8131-131313131313';
  SELECT version INTO STRICT v_in_version
  FROM public.transactions
  WHERE id = '14141414-1414-4141-8141-141414141414';

  BEGIN
    PERFORM public.rpc_soft_delete_wallet(
      '15151515-1515-4151-8151-151515151515',
      v_secondary_wallet
    );
    RAISE EXCEPTION 'wallet with an active transfer was deleted';
  EXCEPTION
    WHEN raise_exception THEN
      GET STACKED DIAGNOSTICS v_message = MESSAGE_TEXT;
      IF v_message <> 'WALLET_HAS_ACTIVE_TRANSFERS' THEN
        RAISE;
      END IF;
  END;

  IF (SELECT count(*) FROM public.transactions
      WHERE transfer_group_id = '12121212-1212-4121-8121-121212121212'
        AND deleted_at IS NULL) <> 2 THEN
    RAISE EXCEPTION 'failed wallet deletion damaged the transfer pair';
  END IF;

  v_result := public.rpc_delete_transfer_pair(
    '16161616-1616-4161-8161-161616161616',
    '12121212-1212-4121-8121-121212121212',
    '13131313-1313-4131-8131-131313131313',
    v_out_version,
    '14141414-1414-4141-8141-141414141414',
    v_in_version
  );
  IF v_result ->> 'status' <> 'applied' THEN
    RAISE EXCEPTION 'paired transfer deletion failed: %', v_result;
  END IF;
  IF (SELECT balance_centavos FROM public.wallets
      WHERE id = v_secondary_wallet) <> 9900 OR
     (SELECT balance_centavos FROM public.wallets
      WHERE id = v_cash_wallet) <> 0 OR
     (SELECT count(*) FROM public.transactions
      WHERE transfer_group_id = '12121212-1212-4121-8121-121212121212'
        AND deleted_at IS NULL) <> 0 THEN
    RAISE EXCEPTION 'paired transfer deletion did not restore both balances';
  END IF;

  v_result := public.rpc_soft_delete_wallet(
    '17171717-1717-4171-8171-171717171717',
    v_secondary_wallet
  );
  IF v_result ->> 'status' <> 'applied' OR NOT EXISTS (
    SELECT 1 FROM public.wallets
    WHERE id = v_secondary_wallet AND deleted_at IS NOT NULL
  ) OR EXISTS (
    SELECT 1 FROM public.transactions
    WHERE wallet_id = v_secondary_wallet AND deleted_at IS NULL
  ) THEN
    RAISE EXCEPTION 'valid wallet deletion did not tombstone wallet and linked rows';
  END IF;

  BEGIN
    PERFORM public.rpc_soft_delete_wallet(
      '18181818-1818-4181-8181-181818181818',
      v_cash_wallet
    );
    RAISE EXCEPTION 'last active wallet was deleted';
  EXCEPTION
    WHEN raise_exception THEN
      GET STACKED DIAGNOSTICS v_message = MESSAGE_TEXT;
      IF v_message <> 'LAST_WALLET_DELETE' THEN
        RAISE;
      END IF;
  END;
END;
$$;
ROLLBACK;

BEGIN;
SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claim.sub', '', TRUE);
DO $$
BEGIN
  BEGIN
    INSERT INTO public.processed_mutations (
      client_mutation_id, user_id, entity_type, entity_id
    ) VALUES (
      '19191919-1919-4191-8191-191919191919',
      '11111111-1111-4111-8111-111111111111',
      'transaction',
      '20202020-2020-4020-8020-202020202020'
    );
    RAISE EXCEPTION 'anonymous client forged a mutation receipt';
  EXCEPTION
    WHEN insufficient_privilege THEN
      NULL;
  END;

  BEGIN
    PERFORM public.rpc_sync_batch_v2('[]'::jsonb);
    RAISE EXCEPTION 'anonymous client invoked authenticated sync RPC';
  EXCEPTION
    WHEN insufficient_privilege THEN
      NULL;
  END;
END;
$$;
ROLLBACK;
