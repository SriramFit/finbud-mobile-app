import 'package:intl/intl.dart';

class CurrencyOption {
  const CurrencyOption({
    required this.code,
    required this.label,
    required this.locale,
    required this.symbol,
  });
  final String code;
  final String label;
  final String locale;
  final String symbol;
}

const supportedCurrencies = <CurrencyOption>[
  CurrencyOption(code: 'CAD', label: 'CAD (\$)', locale: 'en_CA', symbol: r'$'),
  CurrencyOption(code: 'USD', label: 'USD (\$)', locale: 'en_US', symbol: r'$'),
  CurrencyOption(
    code: 'INR',
    label: 'INR (Rs)',
    locale: 'en_IN',
    symbol: 'Rs ',
  ),
];

class CurrencyConfig {
  static String code = 'CAD';
  static NumberFormat _money = _for('CAD');

  static void setCode(String value) {
    code = supportedCurrencies.any((c) => c.code == value) ? value : 'CAD';
    _money = _for(code);
  }

  static String symbolFor(String value) {
    final opt = supportedCurrencies.firstWhere(
      (c) => c.code == value,
      orElse: () => supportedCurrencies.first,
    );
    return opt.symbol.trim();
  }

  static NumberFormat _for(String code) {
    final opt = supportedCurrencies.firstWhere(
      (c) => c.code == code,
      orElse: () => supportedCurrencies.first,
    );
    return NumberFormat.currency(
      locale: opt.locale,
      symbol: opt.symbol,
      decimalDigits: 2,
    );
  }
}

/// Formats cents using the selected currency.
String formatMoney(int cents) {
  final f = CurrencyConfig._money;
  final formatted = f.format(cents / 100);
  final symbol = f.currencySymbol;
  return formatted.replaceAll('$symbol-', '-$symbol');
}

/// Formats cents without the currency symbol and without thousands separators,
/// which is what CSV exports want.
String formatMoneyPlain(int cents) => (cents / 100).toStringAsFixed(2);

/// Parses user input such as "1,234.56", "$12", "12.5" into cents.
/// Returns null when the input is not a valid amount with at most two decimals.
int? parseMoneyToCents(String raw) {
  var value = raw.replaceAll(RegExp(r'[\s,$₹Rs]'), '');
  if (value.isEmpty) return null;

  var negative = false;
  if (value.startsWith('-')) {
    negative = true;
    value = value.substring(1);
  }
  if (value.isEmpty || value == '.') return null;
  if (!RegExp(r'^\d*(\.\d{0,2})?$').hasMatch(value)) return null;

  final parts = value.split('.');
  final whole = parts.first.isEmpty ? 0 : int.tryParse(parts.first);
  if (whole == null || whole > 999999999) return null;
  final fraction = parts.length > 1 ? parts[1].padRight(2, '0') : '00';
  final cents = whole * 100 + int.parse(fraction);
  return negative ? -cents : cents;
}
