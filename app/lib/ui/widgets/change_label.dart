import 'package:material_ui/material_ui.dart';

import '../../domain/money.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';

/// Colour for a change in basis points; muted when flat or unknown.
Color changeColor(int? bp) {
  if (bp == null || bp == 0) return AppColors.textMuted;
  return bp > 0 ? AppColors.up : AppColors.down;
}

/// Screen-reader phrase for a change ("yükseliş %3,10"); never the arrow.
String changeSemantics(AppLocalizations l10n, int? bp, String locale) {
  if (bp == null) return l10n.changeUnavailable;
  if (bp == 0) return l10n.changeFlat;
  final pct = formatBp(bp, locale);
  return bp > 0 ? l10n.changeUp(pct) : l10n.changeDown(pct);
}

/// A change as arrow and percent, without the arrow when flat.
String changeText(int? bp, String locale) => switch (bp) {
      null => '—',
      0 => formatBp(0, locale),
      _ => '${bp > 0 ? '▲' : '▼'} ${formatBp(bp, locale)}',
    };

/// A change as arrow + percent. Colour is never the only signal: the
/// arrow carries the direction too.
class ChangeLabel extends StatelessWidget {
  const ChangeLabel({super.key, required this.bp, this.excludeSemantics = false});

  final int? bp;

  /// Set when a parent already provides the merged semantics label.
  final bool excludeSemantics;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final value = bp;
    final label = Text(
      changeText(value, locale),
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: changeColor(value),
      ),
    );
    if (excludeSemantics) return label;
    return Semantics(
      label: changeSemantics(l10n, value, locale),
      excludeSemantics: true,
      child: label,
    );
  }
}
