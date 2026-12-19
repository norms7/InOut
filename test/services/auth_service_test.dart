import 'package:flutter_test/flutter_test.dart';
import 'package:inout_finance/services/auth_service.dart';

void main() {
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
