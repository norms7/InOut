import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/user_model.dart';
import 'supabase_client_provider.dart';

class ProfileRemoteApi {
  SupabaseClient get _client => SupabaseClientProvider.client;

  Future<UserProfileModel?> fetchProfile(String userId) async {
    final row = await _client
        .from('profiles')
        .select()
        .eq('id', userId)
        .maybeSingle();
    if (row == null) return null;
    return UserProfileModel.fromJson(row);
  }

  Future<UserSettingsModel?> fetchSettings(
    String userId, {
    bool biometricEnabled = true,
    bool pinEnabled = true,
  }) async {
    final row = await _client
        .from('user_settings')
        .select()
        .eq('user_id', userId)
        .maybeSingle();
    if (row == null) return null;
    return UserSettingsModel.fromJson(
      row,
      biometricEnabled: biometricEnabled,
      pinEnabled: pinEnabled,
    );
  }

  Future<UserProfileModel> updateProfile(UserProfileModel profile) async {
    final row = await _client
        .from('profiles')
        .update({
          'full_name': profile.name,
          'initials': profile.initials,
        })
        .eq('id', profile.id)
        .select()
        .single();
    return UserProfileModel.fromJson(row);
  }

  Future<UserSettingsModel> updateSettings(
    UserSettingsModel settings,
  ) async {
    final row = await _client
        .from('user_settings')
        .upsert(settings.toRemotePayload())
        .select()
        .single();
    return UserSettingsModel.fromJson(
      row,
      biometricEnabled: settings.biometricEnabled,
      pinEnabled: settings.pinEnabled,
    );
  }
}
