import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inout_finance/core/security/secure_storage_service.dart';

class _FailingSecureStore implements SecureKeyValueStore {
  PlatformException _failure() =>
      PlatformException(code: 'secure-storage-unavailable');

  @override
  Future<String?> read(String key) async => throw _failure();

  @override
  Future<void> write(String key, String value) async => throw _failure();

  @override
  Future<void> delete(String key) async => throw _failure();
}

void main() {
  test('surfaces secure-storage failures instead of using volatile fallback',
      () async {
    final service = SecureStorageService(store: _FailingSecureStore());

    await expectLater(
        service.read('database-key'), throwsA(isA<PlatformException>()));
    await expectLater(
      service.write('database-key', 'value'),
      throwsA(isA<PlatformException>()),
    );
    await expectLater(
      service.delete('database-key'),
      throwsA(isA<PlatformException>()),
    );
  });
}
