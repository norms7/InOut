import 'package:flutter_test/flutter_test.dart';
import 'package:inout_finance/controllers/auth_controller.dart';
import 'package:inout_finance/controllers/finance_controller.dart';
import 'package:inout_finance/core/security/biometric_pin_service.dart';
import 'package:inout_finance/core/security/secure_storage_service.dart';

void main() {
  group('AuthController without cloud configuration', () {
    late FinanceController finance;
    late AuthController auth;

    setUp(() {
      final secureStorage = SecureStorageService(
        store: InMemorySecureKeyValueStore(),
      );
      finance = FinanceController();
      auth = AuthController(
        financeController: finance,
        biometricPinService: BiometricPinService(secureStorage),
      );
    });

    tearDown(() {
      auth.dispose();
      finance.dispose();
    });

    test('sign in fails instead of creating a local preview account', () async {
      final succeeded = await auth.signIn(
        email: 'user@example.com',
        password: 'valid-password',
      );

      expect(succeeded, isFalse);
      expect(auth.errorMessage, isNotEmpty);
      expect(finance.isAuthenticated, isFalse);
    });

    test('sign up fails instead of creating a local preview account', () async {
      final succeeded = await auth.signUp(
        fullName: 'Test User',
        email: 'user@example.com',
        password: 'Password123',
      );

      expect(succeeded, isFalse);
      expect(auth.errorMessage, isNotEmpty);
      expect(finance.isAuthenticated, isFalse);
    });
  });
}
