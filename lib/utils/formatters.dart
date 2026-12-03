class Formatters {
  Formatters._();

  static const List<String> _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static String php(double amount, {int decimals = 2}) {
    final absVal = amount.abs();
    final fixed = absVal.toStringAsFixed(decimals);
    final parts = fixed.split('.');
    final intPart = parts[0];
    final buffer = StringBuffer();

    for (var i = 0; i < intPart.length; i++) {
      final posFromEnd = intPart.length - i;
      buffer.write(intPart[i]);
      if (posFromEnd > 1 && posFromEnd % 3 == 1) {
        buffer.write(',');
      }
    }

    if (decimals > 0 && parts.length > 1) {
      return '₱${buffer.toString()}.${parts[1]}';
    }
    return '₱${buffer.toString()}';
  }

  static String signedPhp(double amount, {required bool isIncome}) {
    final prefix = isIncome ? '+' : '-';
    return '$prefix${php(amount, decimals: 2)}';
  }

  static String shortDate(String isoDate) {
    final parts = isoDate.split('-');
    if (parts.length != 3) return isoDate;
    final month = int.tryParse(parts[1]);
    final day = int.tryParse(parts[2]);
    if (month == null || day == null || month < 1 || month > 12) {
      return isoDate;
    }
    return '${_months[month - 1]} $day';
  }

  static String fullDate(String isoDate) {
    final parts = isoDate.split('-');
    if (parts.length != 3) return isoDate;
    final year = parts[0];
    final month = int.tryParse(parts[1]);
    final day = int.tryParse(parts[2]);
    if (month == null || day == null || month < 1 || month > 12) {
      return isoDate;
    }
    return '${_months[month - 1]} $day, $year';
  }

  static String groupHeading(String isoDate) {
    if (isoDate == '2026-12-03') return 'Today • Dec 3, 2026';
    if (isoDate == '2026-12-02') return 'Yesterday • Dec 2, 2026';
    return fullDate(isoDate);
  }
}
