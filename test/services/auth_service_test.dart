import 'package:flutter_test/flutter_test.dart';
import 'package:inout_finance/core/errors/app_exception.dart';
import 'package:inout_finance/core/security/secure_storage_service.dart';
import 'package:inout_finance/data_sources/remote/auth_remote_api.dart';
import 'package:inout_finance/services/auth_service.dart';
import 'package:inout_finance/services/connectivity_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

class _NoSessionAuthRemoteApi extends AuthRemoteApi {
  @override
  Future<sb.AuthResponse> signUp({
    required String fullName,
    required String email,
    required String password,
  }) async {
    return sb.AuthResponse();
  }
}

class _OnlineConnectivity extends ConnectivityService {
  @override
  Future<bool> hasInternetConnection() async => true;
}

void main() {
  group('AuthService cloud session requirements', () {
    test('does not register a local account without an active cloud session',
        () async {
      final secureStorage = SecureStorageService(
        store: InMemorySecureKeyValueStore(),
      );
      final service = AuthService(
        authRemoteApi: _NoSessionAuthRemoteApi(),
        connectivity: _OnlineConnectivity(),
        secureStorage: secureStorage,
      );

      await expectLater(
        service.registerOnline(
          fullName: 'Test User',
          email: 'user@example.com',
          password: 'Password123',
        ),
        throwsA(
          isA<AuthException>().having(
            (error) => error.code,
            'code',
            'signup_incomplete',
          ),
        ),
      );
      expect(await secureStorage.getLastUserId(), isNull);
    });
  });

  group('AuthService offline session policy', () {
    final now = DateTime.utc(2026, 12, 19, 12);

    test('rejects a missing verification timestamp', () {
      expect(
        AuthService.isOfflineSessionValid(
          lastOnlineVerifiedAt: null,
          now: now,
        ),
        isFalse,
      );
    });

    test('rejects a future timestamp and expired grace period', () {
      expect(
        AuthService.isOfflineSessionValid(
          lastOnlineVerifiedAt: now.add(const Duration(seconds: 1)),
          now: now,
        ),
        isFalse,
      );
      expect(
        AuthService.isOfflineSessionValid(
          lastOnlineVerifiedAt:
              now.subtract(const Duration(days: 14, seconds: 1)),
          now: now,
        ),
        isFalse,
      );
    });

    test('accepts a verification within the offline grace period', () {
      expect(
        AuthService.isOfflineSessionValid(
          lastOnlineVerifiedAt: now.subtract(const Duration(days: 14)),
          now: now,
        ),
        isTrue,
      );
    });
  });
}
