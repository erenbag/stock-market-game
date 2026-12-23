/// Integer money and percent formatting. No floating point is involved.
///
/// Locales other than `tr` fall back to `en`. Locale tags such as `tr_TR` or
/// `tr-TR` are reduced to their language code.
library;

({String group, String decimal}) _separators(String locale) {
  final lang = locale.split(RegExp('[_-]')).first.toLowerCase();
  return lang == 'tr'
      ? (group: '.', decimal: ',')
      : (group: ',', decimal: '.');
}

String _grouped(int value, String locale) {
  final sep = _separators(locale);
  final whole = '$value';
  final out = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) out.write(sep.group);
    out.write(whole[i]);
  }
  return '$out';
}

String _hundredths(int value, String locale) {
  final frac = (value % 100).toString().padLeft(2, '0');
  return '${_grouped(value ~/ 100, locale)}${_separators(locale).decimal}$frac';
}

String _percent(String body, String locale) =>
    locale.split(RegExp('[_-]')).first.toLowerCase() == 'tr'
        ? '%$body'
        : '$body%';

/// Formats a non-negative whole number: `2372` -> `2.372` (tr) / `2,372` (en).
String formatQty(int qty, String locale) => _grouped(qty, locale);

/// Formats an amount in kurus: `4210` -> `42,10` (tr) / `42.10` (en).
/// A negative amount gets a leading `-`.
String formatKurus(int kurus, String locale) {
  final body = _hundredths(kurus.abs(), locale);
  return kurus < 0 ? '-$body' : body;
}

/// Formats basis points (1 bp = 0.01%) as the absolute percentage:
/// `310` -> `%3,10` (tr) / `3.10%` (en). The sign and the up/down arrow are
/// added by the UI.
String formatBp(int bp, String locale) =>
    _percent(_hundredths(bp.abs(), locale), locale);

/// Formats a share of the portfolio in basis points with one decimal, rounded
/// down: `5054` -> `%50,5` (tr) / `50.5%` (en).
String formatShare(int bp, String locale) => _percent(
    '${_grouped(bp ~/ 100, locale)}${_separators(locale).decimal}'
    '${bp % 100 ~/ 10}',
    locale);
