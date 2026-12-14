import 'package:flutter/foundation.dart';

class LogSanitizer {
  LogSanitizer._();

  static final RegExp _jwtPattern = RegExp(
    r'eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+',
  );
  static final RegExp _bearerPattern = RegExp(
    r'Bearer\s+[A-Za-z0-9._-]+',
    caseSensitive: false,
  );
  static final RegExp _emailPattern = RegExp(
    r'([A-Za-z0-9._%+-])[A-Za-z0-9._%+-]*(@[A-Za-z0-9.-]+\.[A-Za-z]{2,})',
  );
  static final RegExp _pesoPattern = RegExp(r'₱[\d,]+(?:\.\d{1,2})?');

  static String redact(String raw) {
    return raw
        .replaceAll(_jwtPattern, '[REDACTED_JWT]')
        .replaceAll(_bearerPattern, 'Bearer [REDACTED_TOKEN]')
        .replaceAllMapped(_emailPattern, (m) => '${m.group(1)}***${m.group(2)}')
        .replaceAll(_pesoPattern, '₱[REDACTED]');
  }

  static void logSafe(String tag, String message) {
    if (kDebugMode) {
      debugPrint('[$tag] ${redact(message)}');
    }
  }
}
