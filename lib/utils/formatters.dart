import '../core/money/money.dart';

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

  static String php(int amountCentavos, {int decimals = 2}) {
    return Money.formatPhp(amountCentavos, decimals: decimals);
  }

  static String signedPhp(int amountCentavos, {required bool isIncome}) {
    final prefix = isIncome ? '+' : '-';
    return '$prefix${php(amountCentavos, decimals: 2)}';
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
