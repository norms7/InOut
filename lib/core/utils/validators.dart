import '../money/money.dart';

class Validators {
  Validators._();

  static final RegExp _emailRegex = RegExp(
    r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$',
  );
  static final RegExp _isoDateRegex = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  static String? validateName(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'Full name is required.';
    if (trimmed.length > 100) return 'Name must be 100 characters or less.';
    return null;
  }

  static String? validateEmail(String? value) {
    final trimmed = value?.trim() ?? '';
    if (!_emailRegex.hasMatch(trimmed)) return 'Enter a valid email address.';
    return null;
  }

  static String? validatePassword(String? value, {bool isSignUp = false}) {
    final val = value ?? '';
    if (val.isEmpty) return 'Password is required.';
    if (isSignUp) {
      if (val.length < 8) return 'Password must be at least 8 characters.';
      final hasLetter = RegExp(r'[A-Za-z]').hasMatch(val);
      final hasDigit = RegExp(r'\d').hasMatch(val);
      if (!hasLetter || !hasDigit) {
        return 'Include at least one letter and one number.';
      }
    }
    return null;
  }

  static int? parsePositiveCentavos(String raw) {
    final centavos = Money.tryParseMajorString(raw);
    if (centavos == null || centavos <= 0) return null;
    return centavos;
  }

  static bool isValidIsoDate(String value) => _isoDateRegex.hasMatch(value);
}
