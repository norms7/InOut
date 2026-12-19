import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:inout_finance/config/env_config.dart';

void main() {
  group('Supabase client configuration validation', () {
    test('validates configuration supplied through build-time defines', () {
      if (EnvConfig.supabaseUrl.isEmpty && EnvConfig.supabaseApiKey.isEmpty) {
        expect(EnvConfig.isConfigured, isFalse);
        return;
      }

      expect(EnvConfig.isConfigured, isTrue);
    });

    test('accepts a publishable key and a legacy anon JWT', () {
      expect(
        EnvConfig.isPublishableOrAnonKey('sb_publishable_test_key'),
        isTrue,
      );
      final anonPayload =
          base64Url.encode(utf8.encode('{"role":"anon"}')).replaceAll('=', '');
      expect(
        EnvConfig.isPublishableOrAnonKey('header.$anonPayload.signature'),
        isTrue,
      );
    });

    test('rejects secret keys and service-role JWTs', () {
      final privilegedPayload = base64Url
          .encode(utf8.encode('{"role":"service_role"}'))
          .replaceAll('=', '');
      expect(
        EnvConfig.isPublishableOrAnonKey('sb_secret_test_key'),
        isFalse,
      );
      expect(
        EnvConfig.isPublishableOrAnonKey(
          'header.$privilegedPayload.signature',
        ),
        isFalse,
      );
      expect(EnvConfig.isPublishableOrAnonKey('not-a-key'), isFalse);
    });

    test('allows HTTPS and local HTTP URLs only', () {
      expect(EnvConfig.isAllowedUrl('https://example.supabase.co'), isTrue);
      expect(EnvConfig.isAllowedUrl('http://127.0.0.1:54321'), isTrue);
      expect(EnvConfig.isAllowedUrl('http://10.0.2.2:54321'), isTrue);
      expect(EnvConfig.isAllowedUrl('http://example.com'), isFalse);
      expect(EnvConfig.isAllowedUrl('not a url'), isFalse);
    });
  });
}
