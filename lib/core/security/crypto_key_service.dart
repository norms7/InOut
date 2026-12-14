import 'dart:convert';
import 'dart:math';

import 'secure_storage_service.dart';

class CryptoKeyService {
  static const String _keyPrefix = 'inout_sqlcipher_key_';

  final SecureStorageService _secureStorage;
  final Random _random;

  CryptoKeyService(this._secureStorage, {Random? random})
      : _random = random ?? Random.secure();

  Future<String> getOrCreateDatabaseKey(String userId) async {
    final storageKey = '$_keyPrefix$userId';
    final existing = await _secureStorage.read(storageKey);
    if (existing != null && existing.length >= 32) {
      return existing;
    }

    final bytes = List<int>.generate(32, (_) => _random.nextInt(256));
    final generatedKey = base64UrlEncode(bytes);
    await _secureStorage.write(storageKey, generatedKey);
    return generatedKey;
  }

  Future<void> deleteDatabaseKey(String userId) =>
      _secureStorage.delete('$_keyPrefix$userId');
}
