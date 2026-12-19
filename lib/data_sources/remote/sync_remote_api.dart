import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_client_provider.dart';

class SyncRemoteApi {
  SupabaseClient get _client => SupabaseClientProvider.client;

  Future<Map<String, dynamic>> syncBatch(
    List<Map<String, dynamic>> mutations,
  ) async {
    final res = await _client.rpc(
      'rpc_sync_batch_v2',
      params: {'p_mutations': mutations},
    );
    return Map<String, dynamic>.from(res as Map);
  }

  Future<Map<String, dynamic>> exportUserData() async {
    final response = await _client.functions.invoke(
      'export-user-data',
      method: HttpMethod.get,
    );
    if (response.data is Map) {
      return Map<String, dynamic>.from(response.data as Map);
    }
    return {'raw': response.data};
  }

  Future<void> deleteUserAccount() async {
    await _client.functions.invoke(
      'delete-user-account',
      method: HttpMethod.delete,
      body: {'confirm': true},
    );
  }
}
