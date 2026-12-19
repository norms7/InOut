import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/transaction_model.dart';
import 'remote_pagination.dart';
import 'supabase_client_provider.dart';

class TransactionRemoteApi {
  SupabaseClient get _client => SupabaseClientProvider.client;

  Future<List<TransactionModel>> fetchDelta({
    String? sinceIsoUtc,
    required String throughIsoUtc,
    Map<String, String> categoryNameById = const {},
  }) async {
    final rows = await RemotePagination.fetchAllRows((afterId) async {
      var query = _client.from('transactions').select();
      if (sinceIsoUtc != null && sinceIsoUtc.isNotEmpty) {
        query = query.gt('updated_at', sinceIsoUtc);
      }
      query = query.lte('updated_at', throughIsoUtc);
      if (afterId != null) query = query.gt('id', afterId);
      return query
          .order('id', ascending: true)
          .range(0, RemotePagination.pageSize - 1);
    });

    return rows
        .map(
          (row) => TransactionModel.fromJson(
            row,
            resolvedCategoryName:
                categoryNameById[row['category_id'] as String? ?? ''],
          ),
        )
        .toList();
  }

  Future<Map<String, dynamic>> upsertTransactionRpc({
    required String clientMutationId,
    required TransactionModel transaction,
  }) async {
    final res = await _client.rpc(
      'rpc_upsert_transaction',
      params: {
        'p_client_mutation_id': clientMutationId,
        'p_id': transaction.id,
        'p_wallet_id': transaction.walletId,
        'p_category_id': transaction.categoryId,
        'p_title': transaction.title,
        'p_amount_centavos': transaction.amountCentavos,
        'p_type': transaction.type.name,
        'p_tx_date': transaction.date,
        'p_time_label': transaction.timeLabel,
        'p_occurred_at': transaction.occurredAt.isEmpty
            ? '${transaction.date}T12:00:00Z'
            : transaction.occurredAt,
        'p_notes': transaction.notes,
      },
    );
    return Map<String, dynamic>.from(res as Map);
  }

  Future<Map<String, dynamic>> softDeleteTransactionRpc({
    required String clientMutationId,
    required String transactionId,
  }) async {
    final res = await _client.rpc(
      'rpc_soft_delete_transaction',
      params: {
        'p_client_mutation_id': clientMutationId,
        'p_transaction_id': transactionId,
      },
    );
    return Map<String, dynamic>.from(res as Map);
  }

  Future<Map<String, dynamic>> transferFundsRpc({
    required String clientMutationId,
    required String transferGroupId,
    required String fromWalletId,
    required String toWalletId,
    required String outTxId,
    required String inTxId,
    required int amountCentavos,
    required String txDate,
    required String timeLabel,
    String? note,
  }) async {
    final res = await _client.rpc(
      'rpc_transfer_funds',
      params: {
        'p_client_mutation_id': clientMutationId,
        'p_transfer_group_id': transferGroupId,
        'p_from_wallet_id': fromWalletId,
        'p_to_wallet_id': toWalletId,
        'p_out_tx_id': outTxId,
        'p_in_tx_id': inTxId,
        'p_amount_centavos': amountCentavos,
        'p_tx_date': txDate,
        'p_time_label': timeLabel,
        'p_note': note,
      },
    );
    return Map<String, dynamic>.from(res as Map);
  }
}
