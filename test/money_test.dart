import 'package:flutter_test/flutter_test.dart';

import 'package:finbud/utils/money.dart';

void main() {
  group('parseMoneyToCents', () {
    test('accepts plain and formatted amounts', () {
      expect(parseMoneyToCents('12'), 1200);
      expect(parseMoneyToCents('12.5'), 1250);
      expect(parseMoneyToCents('12.50'), 1250);
      expect(parseMoneyToCents('1,234.56'), 123456);
      expect(parseMoneyToCents(r'$1,234.56'), 123456);
      expect(parseMoneyToCents(' 99.99 '), 9999);
      expect(parseMoneyToCents('0.07'), 7);
      expect(parseMoneyToCents('.5'), 50);
    });

    test('rejects invalid input', () {
      expect(parseMoneyToCents(''), isNull);
      expect(parseMoneyToCents('abc'), isNull);
      expect(parseMoneyToCents('12.345'), isNull);
      expect(parseMoneyToCents('.'), isNull);
      expect(parseMoneyToCents(r'$'), isNull);
    });

    test('handles negatives', () {
      expect(parseMoneyToCents('-5.25'), -525);
    });
  });

  group('formatMoney', () {
    test('formats cents as Canadian dollars', () {
      expect(formatMoney(0), r'$0.00');
      expect(formatMoney(123456), r'$1,234.56');
      expect(formatMoney(-4014), r'-$40.14');
    });

    test('plain format has no currency or separators', () {
      expect(formatMoneyPlain(123456), '1234.56');
      expect(formatMoneyPlain(-4014), '-40.14');
    });
  });
}
