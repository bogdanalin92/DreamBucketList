import 'package:bucketlist/constants/units.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('formatBudget', () {
    test('symbol currencies go before the amount', () {
      expect(formatBudget(1200, 'EUR'), '€1,200');
      expect(formatBudget(12.5, 'USD'), r'$12.50');
      expect(formatBudget(0, 'GBP'), '£0');
    });

    test('code-only and unknown currencies go after the amount', () {
      expect(formatBudget(1234567, 'RON'), '1,234,567 RON');
      expect(formatBudget(99.99, 'XYZ'), '99.99 XYZ');
    });

    test('negative amounts put the sign before the symbol', () {
      expect(formatBudget(-1200, 'EUR'), '-€1,200');
      expect(formatBudget(-1200, 'RON'), '-1,200 RON');
    });

    test('rounds to cents before choosing the whole-number form', () {
      expect(formatBudget(12.999, 'EUR'), '€13');
      expect(formatBudget(1000.5, 'EUR'), '€1,000.50');
    });

    test('isCurrencyCode accepts only three capital letters', () {
      expect(isCurrencyCode('RON'), isTrue);
      for (final bad in [null, '', 'ron', 'EURO', 'E1R', 'EU']) {
        expect(isCurrencyCode(bad), isFalse, reason: '$bad');
      }
    });

    test('every supported code is three capital letters', () {
      for (final c in supportedCurrencies) {
        expect(c.code, matches(RegExp(r'^[A-Z]{3}$')));
      }
      expect(currencyByCode(fallbackCurrency), isNotNull);
    });
  });

  group('units', () {
    test('formatAmount counts items and days with plural words', () {
      expect(formatAmount(5, unitItems), '5 items');
      expect(formatAmount(1, unitItems), '1 item');
      expect(formatAmount(1, unitDays), '1 day');
      expect(formatAmount(1200, unitDays), '1,200 days');
      expect(formatAmount(2.6, unitDays), '3 days');
    });

    test('formatAmount formats money units as budgets', () {
      expect(formatAmount(1200, 'EUR'), '€1,200');
      expect(formatAmount(5, 'RON'), '5 RON');
    });

    test('a count of -1 is singular', () {
      expect(formatAmount(-1, unitDays), '-1 day');
    });

    test(
      'non-finite values from the cloud show nothing instead of throwing',
      () {
        for (final v in [
          double.nan,
          double.infinity,
          double.negativeInfinity,
        ]) {
          expect(formatAmount(v, 'EUR'), '');
          expect(formatAmount(v, unitItems), '');
        }
      },
    );

    test('isValidUnit matches what the rules accept', () {
      for (final ok in ['EUR', 'RON', unitItems, unitDays]) {
        expect(isValidUnit(ok), isTrue, reason: ok);
      }
      for (final bad in [null, '', 'Items', 'hours', 'eur', 'EURO']) {
        expect(isValidUnit(bad), isFalse, reason: '$bad');
      }
    });
  });

  group('formatReachedDate', () {
    final now = DateTime(2026, 12, 9);

    test('this year shows the month only', () {
      expect(
        formatReachedDate(DateTime(2026, 5, 3), now: now),
        'reached in May',
      );
    });

    test('earlier years add the year', () {
      expect(
        formatReachedDate(DateTime(2025, 5, 3), now: now),
        'reached in May 2025',
      );
    });

    test('legacy reached dreams have no date', () {
      expect(formatReachedDate(null, now: now), 'reached');
    });
  });
}
