class Money {
  Money._();

  /// Parses a Philippine Peso major string (e.g. "1,482.50") into integer centavos
  /// without floating-point arithmetic drift.
  static int? tryParseMajorString(String raw) {
    final cleaned = raw.replaceAll(',', '').replaceAll('₱', '').trim();
    if (cleaned.isEmpty) return null;

    final match = RegExp(r'^(-)?(\d+)(?:\.(\d+))?$').firstMatch(cleaned);
    if (match == null) return null;

    final negative = match.group(1) != null;
    final wholePart = int.tryParse(match.group(2)!);
    if (wholePart == null) return null;

    final fracRaw = match.group(3) ?? '';
    final paddedFrac = (fracRaw.length >= 2)
        ? fracRaw.substring(0, 2)
        : fracRaw.padRight(2, '0');
    final fracPart = int.tryParse(paddedFrac) ?? 0;

    final total = wholePart * 100 + fracPart;
    return negative ? -total : total;
  }

  static int fromMajorString(String raw) {
    final parsed = tryParseMajorString(raw);
    if (parsed == null) {
      throw FormatException('Invalid peso amount: $raw');
    }
    return parsed;
  }

  static int fromDouble(double majorAmount) => (majorAmount * 100).round();

  static double toMajorDouble(int centavos) => centavos / 100.0;

  static String formatPhp(int centavos, {int decimals = 2}) {
    final isNeg = centavos < 0;
    final absCentavos = centavos.abs();
    final whole = absCentavos ~/ 100;
    final rem = absCentavos % 100;

    final intStr = whole.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < intStr.length; i++) {
      final posFromEnd = intStr.length - i;
      buffer.write(intStr[i]);
      if (posFromEnd > 1 && posFromEnd % 3 == 1) {
        buffer.write(',');
      }
    }

    final sign = isNeg ? '-' : '';
    if (decimals <= 0) {
      return '$sign₱${buffer.toString()}';
    }
    final frac = rem.toString().padLeft(2, '0');
    return '$sign₱${buffer.toString()}.$frac';
  }
}
