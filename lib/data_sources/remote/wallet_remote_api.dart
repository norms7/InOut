import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/wallet_model.dart';
import 'supabase_client_provider.dart';

class WalletRemoteApi {
  SupabaseClient get _client => SupabaseClientProvider.client;

  Future<List<WalletModel>> fetchDelta({String? sinceIsoUtc}) async {
    var query = _client.from('wallets').select();
    if (sinceIsoUtc != null && sinceIsoUtc.isNotEmpty) {
      query = query.gt('updated_at', sinceIsoUtc);
    }
    final rows = await query.order('sort_order', ascending: true);
    return rows.map(WalletModel.fromJson).toList();
  }

  Future<WalletModel> upsertWallet(WalletModel wallet) async {
    final row = await _client
        .from('wallets')
        .upsert(wallet.toRemotePayload())
        .select()
        .single();
    return WalletModel.fromJson(row);
  }

  Future<Map<String, dynamic>> softDeleteWallet({
    required String clientMutationId,
    required String walletId,
  }) async {
    final res = await _client.rpc(
      'rpc_soft_delete_wallet',
      params: {
        'p_client_mutation_id': clientMutationId,
        'p_wallet_id': walletId,
      },
    );
    return Map<String, dynamic>.from(res as Map);
  }
}
