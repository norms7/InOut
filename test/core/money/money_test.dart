import 'package:flutter_test/flutter_test.dart';
import 'package:inout_finance/core/money/money.dart';

void main() {
  group('Money', () {
    test('parses peso strings into exact centavos', () {
      expect(Money.tryParseMajorString('0.01'), 1);
      expect(Money.tryParseMajorString('0.10'), 10);
      expect(Money.tryParseMajorString('1.00'), 100);
      expect(Money.tryParseMajorString('₱1,234.56'), 123456);
      expect(Money.tryParseMajorString('92233720368547758.07'),
          Money.maxCentavos);
    });

    test('rejects malformed, over-precision, and out-of-range values', () {
      expect(Money.tryParseMajorString('1.001'), isNull);
      expect(Money.tryParseMajorString('1,,000.00'), isNull);
      expect(Money.tryParseMajorString('1,00.00'), isNull);
      expect(Money.tryParseMajorString('92233720368547758.08'), isNull);
      expect(Money.tryParseMajorString('not money'), isNull);
    });

    test('formats centavos without floating-point conversion', () {
      expect(Money.formatPhp(1), '₱0.01');
      expect(Money.formatPhp(10), '₱0.10');
      expect(Money.formatPhp(100), '₱1.00');
      expect(Money.formatPhp(-123456), '-₱1,234.56');
      expect(Money.toMajorString(123456), '1234.56');
    });
  });
}
