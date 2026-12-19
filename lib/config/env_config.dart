import 'dart:convert';

class EnvConfig {
  EnvConfig._();

  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );

  static const String supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: '',
  );

  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  static String get supabaseApiKey {
    final publishableKey = supabasePublishableKey.trim();
    return publishableKey.isNotEmpty ? publishableKey : supabaseAnonKey.trim();
  }

  static bool get isConfigured =>
      isAllowedUrl(supabaseUrl) && isPublishableOrAnonKey(supabaseApiKey);

  static String get configurationError {
    if (supabaseUrl.trim().isEmpty || supabaseApiKey.isEmpty) {
      return 'Cloud authentication is not configured. Build InOut with '
          'SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY (or SUPABASE_ANON_KEY).';
    }
    if (!isAllowedUrl(supabaseUrl)) {
      return 'The Supabase URL must use HTTPS. HTTP is allowed only for a '
          'local development server.';
    }
    if (!isPublishableOrAnonKey(supabaseApiKey)) {
      return 'The Supabase key is invalid or privileged. Use a publishable '
          'key or a legacy anon key; secret and service-role keys are not '
          'allowed in InOut.';
    }
    return '';
  }

  static bool isAllowedUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
      return false;
    }
    if (uri.scheme == 'https') return true;
    return uri.scheme == 'http' &&
        const {'localhost', '127.0.0.1', '10.0.2.2', '::1'}.contains(uri.host);
  }

  static bool isPublishableOrAnonKey(String value) {
    final key = value.trim();
    if (key.isEmpty || key.startsWith('sb_secret_')) return false;
    if (key.startsWith('sb_publishable_')) {
      final suffix = key.substring('sb_publishable_'.length);
      return suffix.isNotEmpty && RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(suffix);
    }

    final parts = key.split('.');
    if (parts.length != 3) return false;
    try {
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      return payload is Map && payload['role'] == 'anon';
    } on FormatException {
      return false;
    }
  }
}
