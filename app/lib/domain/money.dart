/// Integer money and percent formatting, and reading what was typed. No
/// floating point is involved, except in [formatRsi], which is not money.
///
/// Locales other than `tr` fall back to `en`. Locale tags such as `tr_TR` or
/// `tr-TR` are reduced to their language code.
library;

import 'trade_math.dart' show TradeOverflow;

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

String _hundredths(int value, String locale) => _fixed(value, 2, locale);

/// [value] in units of 10^-[decimals], with all decimals.
String _fixed(int value, int decimals, String locale) {
  final scale = _pow10(decimals);
  final frac = (value % scale).toString().padLeft(decimals, '0');
  return '${_grouped(value ~/ scale, locale)}'
      '${_separators(locale).decimal}$frac';
}

int _pow10(int exponent) => int.parse('1${'0' * exponent}');

String _percent(String body, String locale) =>
    locale.split(RegExp('[_-]')).first.toLowerCase() == 'tr'
        ? '%$body'
        : '$body%';

/// Formats a non-negative whole number: `2372` -> `2.372` (tr) / `2,372` (en).
String formatQty(int qty, String locale) => _grouped(qty, locale);

/// Formats an amount in kurus: `4210` -> `42,10` (tr) / `42.10` (en).
/// A negative amount gets a leading `-`. Not [grouped] it is easy to edit.
String formatKurus(int kurus, String locale, {bool grouped = true}) {
  final value = kurus.abs();
  final body = grouped
      ? _hundredths(value, locale)
      : '${value ~/ 100}${_separators(locale).decimal}'
          '${(value % 100).toString().padLeft(2, '0')}';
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

/// Formats a percentage of the rules without trailing zeros: `5000` -> `%50`
/// (tr) / `50%` (en), `5050` -> `%50,5`.
String formatLimit(int bp, String locale) => _percent(
    _hundredths(bp, locale).replaceFirst(RegExp(r'[.,]?0+$'), ''), locale);

/// Formats kurus as millions of TL with one decimal, half away from zero:
/// `1482960000` -> `14,8` (tr) / `14.8` (en). What rounds to 0 has no sign.
String formatMillionsTl(int kurus, String locale) {
  const tenth = 10000000;
  // Rounded without adding to or negating [kurus], which could overflow.
  final roundUp = kurus.remainder(tenth).abs() * 2 >= tenth;
  final tenths = (kurus ~/ tenth).abs() + (roundUp ? 1 : 0);
  final body = _fixed(tenths, 1, locale);
  return kurus < 0 && tenths > 0 ? '-$body' : body;
}

/// Formats a NAV (TL x 10^4): `10250` -> `1,0250` (tr) / `1.0250` (en).
String formatNav(int navE4, String locale) => _fixed(navE4, 4, locale);

/// Formats a ratio times 100: `1282` -> `12,82` (tr) / `12.82` (en).
String formatRatio(int x100, String locale) => _hundredths(x100, locale);

/// Formats a relative strength index with one decimal: `66.66` -> `66,7` (tr).
String formatRsi(double rsi, String locale) =>
    _fixed((rsi * 10).round(), 1, locale);

/// Formats micro-units of a fund exactly, without trailing zeros: `97560975` ->
/// `97,560975` (tr). [parseDecimal] reads the text back; not [grouped] it is
/// also easy to edit.
String formatUnits(int units, String locale, {bool grouped = true}) {
  const scale = 1000000;
  final whole = units ~/ scale;
  final frac = (units % scale)
      .toString()
      .padLeft(6, '0')
      .replaceFirst(RegExp(r'0+$'), '');
  return [
    grouped ? _grouped(whole, locale) : '$whole',
    if (frac.isNotEmpty) frac,
  ].join(_separators(locale).decimal);
}

/// Formats micro-units with two decimals, rounded down: `97560975` -> `97,56`
/// (tr). Less than 0.01 units is written exactly, so that it is not 0.
String formatUnitsShort(int units, String locale) =>
    units > 0 && units < 10000
        ? formatUnits(units, locale)
        : _hundredths(units ~/ 10000, locale);

final _numberText = RegExp(r'^[0-9]*(?:[.,][0-9]*)*$');
final _groupedText = RegExp(r'^[1-9][0-9]{0,2}(?:[.,][0-9]{3})+$');

/// Reads a typed non-negative number with at most [decimals] decimals, in units
/// of 10^-[decimals]: with 2, `1.000,50` -> `100050`. Null if it is not one.
///
/// Both languages' separators are understood in both. Where a text can be read
/// two ways, as `1.000`, [locale] decides.
///
/// Throws [TradeOverflow] if the number does not fit in int64.
int? parseDecimal(String input, String locale, {required int decimals}) {
  final text = input.trim();
  if (!_numberText.hasMatch(text) || !text.contains(RegExp('[0-9]'))) {
    return null;
  }
  final last = text.lastIndexOf(RegExp('[.,]'));
  var whole = text;
  var frac = '';
  if (last >= 0) {
    final separator = text[last];
    final isOnly = text.indexOf(separator) == last;
    final hasOther = text.contains(separator == ',' ? '.' : ',');
    final isGroup = !hasOther &&
        _groupedText.hasMatch(text) &&
        (!isOnly || separator == _separators(locale).group);
    if (!isGroup) {
      if (!isOnly) return null;
      whole = text.substring(0, last);
      frac = text.substring(last + 1);
    }
  }
  if (whole.contains(RegExp('[.,]'))) {
    if (!_groupedText.hasMatch(whole)) return null;
    // One kind of group separator only.
    if (whole.contains('.') && whole.contains(',')) return null;
    whole = whole.replaceAll(RegExp('[.,]'), '');
  }
  if (frac.length > decimals) return null;
  final value = BigInt.parse('0$whole${frac.padRight(decimals, '0')}');
  if (!value.isValidInt) throw TradeOverflow();
  return value.toInt();
}
