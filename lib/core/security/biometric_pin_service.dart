import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

import 'secure_storage_service.dart';

class BiometricPinService {
  static const int _pbkdf2Iterations = 10000;

  final SecureStorageService _secureStorage;
  final LocalAuthentication _localAuth;
  final Random _random;

  BiometricPinService(
    this._secureStorage, {
    LocalAuthentication? localAuth,
    Random? random,
  })  : _localAuth = localAuth ?? LocalAuthentication(),
        _random = random ?? Random.secure();

  Future<bool> isBiometricAvailable() async {
    try {
      final canCheck = await _localAuth.canCheckBiometrics;
      final isSupported = await _localAuth.isDeviceSupported();
      return canCheck || isSupported;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> authenticateBiometric({
    String reason = 'Unlock your InOut encrypted wallet ledger',
  }) async {
    try {
      final available = await isBiometricAvailable();
      if (!available) return false;
      return await _localAuth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
        ),
      );
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> hasPinConfigured() async {
    final hash = await _secureStorage.read(SecureStorageService.pinHashKey);
    final salt = await _secureStorage.read(SecureStorageService.pinSaltKey);
    return hash != null && hash.isNotEmpty && salt != null && salt.isNotEmpty;
  }

  Future<void> setPin(String pin) async {
    if (!RegExp(r'^\d{6}$').hasMatch(pin)) {
      throw const FormatException('PIN must be exactly 6 digits.');
    }
    final saltBytes = List<int>.generate(16, (_) => _random.nextInt(256));
    final saltB64 = base64Encode(saltBytes);
    final derived = _pbkdf2Sha256(pin, saltBytes);
    await _secureStorage.write(SecureStorageService.pinSaltKey, saltB64);
    await _secureStorage.write(
      SecureStorageService.pinHashKey,
      base64Encode(derived),
    );
  }

  Future<bool> verifyPin(String pin) async {
    final saltB64 = await _secureStorage.read(SecureStorageService.pinSaltKey);
    final hashB64 = await _secureStorage.read(SecureStorageService.pinHashKey);
    if (saltB64 == null || hashB64 == null) return false;

    final saltBytes = base64Decode(saltB64);
    final expected = base64Decode(hashB64);
    final actual = _pbkdf2Sha256(pin, saltBytes);
    return _constantTimeEquals(actual, expected);
  }

  Future<void> clearPin() async {
    await _secureStorage.delete(SecureStorageService.pinSaltKey);
    await _secureStorage.delete(SecureStorageService.pinHashKey);
  }

  static Uint8List _pbkdf2Sha256(String pin, List<int> salt) {
    final hmac = Hmac(sha256, utf8.encode(pin));
    final block1Input = Uint8List.fromList([...salt, 0, 0, 0, 1]);
    var u = hmac.convert(block1Input).bytes;
    final out = List<int>.from(u);

    for (var i = 1; i < _pbkdf2Iterations; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < out.length; j++) {
        out[j] ^= u[j];
      }
    }
    return Uint8List.fromList(out);
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
