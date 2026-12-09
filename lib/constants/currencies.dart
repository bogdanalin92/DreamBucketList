/// A currency the budget picker offers.
class CurrencyOption {
  final String code;

  /// Shown before the amount; null means the code goes after it ("120 RON").
  final String? symbol;
  final String name;

  const CurrencyOption(this.code, this.symbol, this.name);
}

const String fallbackCurrency = 'EUR';

const List<CurrencyOption> supportedCurrencies = [
  CurrencyOption('EUR', '€', 'Euro'),
  CurrencyOption('USD', r'$', 'US dollar'),
  CurrencyOption('RON', null, 'Romanian leu'),
  CurrencyOption('GBP', '£', 'British pound'),
  CurrencyOption('CHF', null, 'Swiss franc'),
  CurrencyOption('CAD', r'C$', 'Canadian dollar'),
  CurrencyOption('AUD', r'A$', 'Australian dollar'),
  CurrencyOption('PLN', null, 'Polish złoty'),
  CurrencyOption('JPY', '¥', 'Japanese yen'),
  CurrencyOption('SEK', null, 'Swedish krona'),
  CurrencyOption('NOK', null, 'Norwegian krone'),
  CurrencyOption('DKK', null, 'Danish krone'),
  CurrencyOption('HUF', null, 'Hungarian forint'),
  CurrencyOption('CZK', null, 'Czech koruna'),
  CurrencyOption('BGN', null, 'Bulgarian lev'),
];

CurrencyOption? currencyByCode(String? code) {
  for (final c in supportedCurrencies) {
    if (c.code == code) return c;
  }
  return null;
}

/// "€1,200", "€12.50" or "1,200 RON". An unknown code is shown after the
/// amount as it is, so data from a newer app version still reads sensibly.
String formatBudget(double price, String currencyCode) {
  final whole = price == price.roundToDouble();
  final fixed = price.toStringAsFixed(whole ? 0 : 2);
  final parts = fixed.split('.');
  final grouped = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  final amount = parts.length == 2 ? '$grouped.${parts[1]}' : grouped;
  final symbol = currencyByCode(currencyCode)?.symbol;
  return symbol != null ? '$symbol$amount' : '$amount $currencyCode';
}

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', //
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// "reached in May" this year, "reached in May 2025" before, and "reached"
/// for dreams reached before the date was recorded.
String formatReachedDate(DateTime? completedAt, {DateTime? now}) {
  if (completedAt == null) return 'reached';
  final local = completedAt.toLocal();
  final month = _months[local.month - 1];
  final thisYear = (now ?? DateTime.now()).toLocal().year;
  return local.year == thisYear
      ? 'reached in $month'
      : 'reached in $month ${local.year}';
}
