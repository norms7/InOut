import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract class SecureKeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class FlutterSecureKeyValueStore implements SecureKeyValueStore {
  final FlutterSecureStorage _storage;

  const FlutterSecureKeyValueStore([
    this._storage = const FlutterSecureStorage(
      aOptions: AndroidOptions(encryptedSharedPreferences: true),
      iOptions: IOSOptions(
        accessibility: KeychainAccessibility.first_unlock_this_device,
      ),
    ),
  ]);

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class InMemorySecureKeyValueStore implements SecureKeyValueStore {
  final Map<String, String> _memory = {};

  @override
  Future<String?> read(String key) async => _memory[key];

  @override
  Future<void> write(String key, String value) async {
    _memory[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _memory.remove(key);
  }
}

class SecureStorageService {
  static const String lastUserIdKey = 'inout_last_user_id';
  static const String lastOnlineVerifiedAtKey = 'inout_last_online_verified_at';
  static const String supabaseSessionKey = 'inout_supabase_session';
  static const String biometricEnabledKey = 'inout_biometric_enabled';
  static const String pinHashKey = 'inout_pin_hash';
  static const String pinSaltKey = 'inout_pin_salt';

  final SecureKeyValueStore _primary;
  final InMemorySecureKeyValueStore _fallback = InMemorySecureKeyValueStore();

  SecureStorageService({SecureKeyValueStore? store})
      : _primary = store ?? const FlutterSecureKeyValueStore();

  Future<String?> read(String key) async {
    try {
      return await _primary.read(key);
    } on MissingPluginException {
      return _fallback.read(key);
    } on PlatformException {
      return _fallback.read(key);
    }
  }

  Future<void> write(String key, String value) async {
    try {
      await _primary.write(key, value);
    } on MissingPluginException {
      await _fallback.write(key, value);
    } on PlatformException {
      await _fallback.write(key, value);
    }
  }

  Future<void> delete(String key) async {
    try {
      await _primary.delete(key);
    } on MissingPluginException {
      await _fallback.delete(key);
    } on PlatformException {
      await _fallback.delete(key);
    }
  }

  Future<String?> getLastUserId() => read(lastUserIdKey);

  Future<void> setLastUserId(String userId) => write(lastUserIdKey, userId);

  Future<DateTime?> getLastOnlineVerifiedAt() async {
    final raw = await read(lastOnlineVerifiedAtKey);
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toUtc();
  }

  Future<void> setLastOnlineVerifiedAt(DateTime timestampUtc) =>
      write(lastOnlineVerifiedAtKey, timestampUtc.toUtc().toIso8601String());

  Future<void> clearAuthSessionTokens() async {
    await delete(supabaseSessionKey);
  }
}

class SecureSupabaseLocalStorage extends LocalStorage {
  final SecureStorageService _secureStorage;

  SecureSupabaseLocalStorage(this._secureStorage);

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async {
    final val = await _secureStorage.read(
      SecureStorageService.supabaseSessionKey,
    );
    return val != null && val.isNotEmpty;
  }

  @override
  Future<String?> accessToken() =>
      _secureStorage.read(SecureStorageService.supabaseSessionKey);

  @override
  Future<void> persistSession(String persistSessionString) =>
      _secureStorage.write(
        SecureStorageService.supabaseSessionKey,
        persistSessionString,
      );

  @override
  Future<void> removePersistedSession() =>
      _secureStorage.delete(SecureStorageService.supabaseSessionKey);
}
