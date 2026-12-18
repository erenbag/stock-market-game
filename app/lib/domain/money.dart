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

String _hundredths(int value, String locale) {
  final sep = _separators(locale);
  final whole = (value ~/ 100).toString();
  final frac = (value % 100).toString().padLeft(2, '0');
  final grouped = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) grouped.write(sep.group);
    grouped.write(whole[i]);
  }
  return '$grouped${sep.decimal}$frac';
}

/// Formats an amount in kurus: `4210` -> `42,10` (tr) / `42.10` (en).
/// A negative amount gets a leading `-`.
String formatKurus(int kurus, String locale) {
  final body = _hundredths(kurus.abs(), locale);
  return kurus < 0 ? '-$body' : body;
}

/// Formats basis points (1 bp = 0.01%) as the absolute percentage:
/// `310` -> `%3,10` (tr) / `3.10%` (en). The sign and the up/down arrow are
/// added by the UI.
String formatBp(int bp, String locale) {
  final body = _hundredths(bp.abs(), locale);
  final lang = locale.split(RegExp('[_-]')).first.toLowerCase();
  return lang == 'tr' ? '%$body' : '$body%';
}
