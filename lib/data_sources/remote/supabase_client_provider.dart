import 'package:supabase_flutter/supabase_flutter.dart';

import '../../config/env_config.dart';
import '../../core/security/secure_storage_service.dart';

class SupabaseClientProvider {
  static bool _initialized = false;

  static bool get isInitialized => _initialized && EnvConfig.isConfigured;

  static Future<void> initializeIfConfigured(
    SecureStorageService secureStorage,
  ) async {
    if (_initialized || !EnvConfig.isConfigured) return;

    await Supabase.initialize(
      url: EnvConfig.supabaseUrl,
      publishableKey: EnvConfig.supabaseApiKey,
      authOptions: FlutterAuthClientOptions(
        localStorage: SecureSupabaseLocalStorage(secureStorage),
      ),
    );
    _initialized = true;
  }

  static SupabaseClient get client {
    if (!isInitialized) {
      throw StateError(
        'Supabase is not configured. Provide SUPABASE_URL and '
        'SUPABASE_PUBLISHABLE_KEY (or SUPABASE_ANON_KEY) via --dart-define.',
      );
    }
    return Supabase.instance.client;
  }
}
