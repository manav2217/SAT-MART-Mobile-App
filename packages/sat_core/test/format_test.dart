import 'package:flutter_test/flutter_test.dart';
import 'package:sat_core/sat_core.dart';

void main() {
  group('rupees', () {
    test('whole amounts have no paise', () {
      expect(rupees(279), '₹279');
      expect(rupees(0), '₹0');
      expect(rupees(279.0), '₹279');
    });

    test('paise shown with two decimals', () {
      expect(rupees(27.5), '₹27.50');
      expect(rupees(0.01), '₹0.01');
    });

    test('Indian digit grouping', () {
      expect(rupees(100000), '₹1,00,000');
      expect(rupees(1234567.89), '₹12,34,567.89');
    });

    test('negative amounts (refunds)', () {
      expect(rupees(-20), contains('20'));
      expect(rupees(-20), contains('-'));
    });
  });

  group('formatQty', () {
    test('whole numbers have no decimals', () {
      expect(formatQty(2), '2');
      expect(formatQty(2.0), '2');
      expect(formatQty(0), '0');
    });

    test('fractions drop trailing zeros', () {
      expect(formatQty(0.5), '0.5');
      expect(formatQty(1.25), '1.25');
      expect(formatQty(1.10), '1.1');
    });

    test('rounds to two decimals', () {
      expect(formatQty(0.333333), '0.33');
    });
  });

  group('toDouble', () {
    test('numbers and numeric strings', () {
      expect(toDouble(5), 5.0);
      expect(toDouble(5.5), 5.5);
      expect(toDouble('12.75'), 12.75);
      expect(toDouble('  3 '), 3.0);
    });

    test('null, empty and junk become 0', () {
      expect(toDouble(null), 0);
      expect(toDouble(''), 0);
      expect(toDouble('abc'), 0);
      expect(toDouble(true), 0);
    });
  });

  group('toDate', () {
    test('parses ISO strings', () {
      expect(toDate('2026-11-24T10:00:00Z'), DateTime.utc(2026, 11, 24, 10));
    });

    test('null and junk become null', () {
      expect(toDate(null), isNull);
      expect(toDate('not a date'), isNull);
      expect(toDate(''), isNull);
    });
  });

  test('date formats use local time', () {
    final d = DateTime(2026, 11, 24, 15, 5);
    expect(formatDateTime(d), '24 Nov 2026, 3:05 PM');
    expect(formatShortDate(d), '24 Nov');
  });
}
