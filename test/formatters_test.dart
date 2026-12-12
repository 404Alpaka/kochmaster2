import 'package:flutter_test/flutter_test.dart';
import 'package:kochmaster/core/formatters.dart';

void main() {
  test(
    'Decimal display trims fractional zeros and preserves integer zeros',
    () {
      expect(formatDecimal(100), '100');
      expect(formatDecimal(100, fractionDigits: 0), '100');
      expect(formatDecimal(1.25), '1,25');
      expect(formatDecimal(.125), '0,125');
      expect(formatDecimal(-1.5), '-1,5');
      expect(formatDecimal(1.2345, fractionDigits: 2), '1,23');
      expect(formatDecimal(0), '0');
    },
  );
  test(
    'Euro values keep two decimals and cent values convert exactly once',
    () {
      expect(formatEuro(75), '75,00 €');
      expect(formatEuro(1.25), '1,25 €');
      expect(formatEuroCents(125), '1,25 €');
      expect(formatEuroCents(0), '0,00 €');
      expect(formatEuroCents(-99), '-0,99 €');
    },
  );
  test('Display dates retain the existing unpadded German format', () {
    expect(formatDisplayDate(DateTime(2026, 1, 2, 12)), '2.1.2026');
  });
}
