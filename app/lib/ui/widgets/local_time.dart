import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../domain/time_format.dart';

/// Writes a time of day in the time zone of the device: `00.00`.
String localClock(BuildContext context, int ms) => formatClock(
    AppScope.toLocalOf(context)(ms),
    Localizations.localeOf(context).toLanguageTag());

/// Writes day and time in the time zone of the device: `2 Oca Cmt 00.00`. The
/// function may be used after [context] is gone.
String Function(int ms) localDayTime(BuildContext context) {
  final toLocal = AppScope.toLocalOf(context);
  final material = MaterialLocalizations.of(context);
  final locale = Localizations.localeOf(context).toLanguageTag();
  return (ms) {
    final local = toLocal(ms);
    return '${material.formatMediumDate(local)} ${formatClock(local, locale)}';
  };
}
