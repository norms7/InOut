class Money {
  Money._();

  static const int centavosPerPeso = 100;
  static const int maxCentavos = 9223372036854775807;

  static int? tryParseMajorString(String raw) {
    final cleaned = raw.replaceAll('₱', '').trim();
    final match = RegExp(
      r'^(-?)(?:(\d+)|(\d{1,3}(?:,\d{3})+))(?:\.(\d{1,2}))?$',
    ).firstMatch(cleaned);
    if (match == null) return null;

    final wholeText = (match.group(2) ?? match.group(3)!).replaceAll(',', '');
    final whole = BigInt.tryParse(wholeText);
    if (whole == null) return null;

    final fraction = BigInt.parse((match.group(4) ?? '').padRight(2, '0'));
    final total = whole * BigInt.from(centavosPerPeso) + fraction;
    if (total > BigInt.from(maxCentavos)) return null;
    final centavos = total.toInt();
    return match.group(1) == '-' ? -centavos : centavos;
  }

  static int fromMajorString(String raw) {
    final parsed = tryParseMajorString(raw);
    if (parsed == null) {
      throw FormatException('Invalid peso amount: $raw');
    }
    return parsed;
  }

  static String toMajorString(int centavos) {
    final negative = centavos < 0;
    final absolute = centavos.abs();
    final whole = absolute ~/ centavosPerPeso;
    final fraction = absolute % centavosPerPeso;
    return '${negative ? '-' : ''}$whole.${fraction.toString().padLeft(2, '0')}';
  }

  static String formatPhp(int centavos, {int decimals = 2}) {
    final negative = centavos < 0;
    final absolute = centavos.abs();
    final whole = absolute ~/ centavosPerPeso;
    final fraction = absolute % centavosPerPeso;
    final digits = whole.toString();
    final grouped = StringBuffer();

    for (var index = 0; index < digits.length; index++) {
      grouped.write(digits[index]);
      final remaining = digits.length - index - 1;
      if (remaining > 0 && remaining % 3 == 0) grouped.write(',');
    }

    final sign = negative ? '-' : '';
    if (decimals <= 0) return '$sign₱$grouped';
    return '$sign₱$grouped.${fraction.toString().padLeft(2, '0')}';
  }
}
