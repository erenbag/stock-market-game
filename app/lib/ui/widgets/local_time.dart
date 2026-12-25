import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../domain/time_format.dart';
import '../../l10n/app_localizations.dart';

/// Writes a time of day in the time zone of the device: `00.00`.
String localClock(BuildContext context, int ms) => formatClock(
    AppScope.toLocalOf(context)(ms),
    Localizations.localeOf(context).toLanguageTag());

/// Writes day and time in the time zone of the device: `2 Oca Cmt 00.00`. The
/// function may be used after [context] is gone.
String Function(int ms) localDayTime(BuildContext context) {
  final toLocal = AppScope.toLocalOf(context);
  final locale = Localizations.localeOf(context).toLanguageTag();
  return (ms) => formatDayTime(toLocal(ms), locale);
}

/// `2 Oca Cmt 00.00` (tr) / `Sat, Jan 2 00:00` (en).
String formatDayTime(DateTime local, String locale) =>
    '${DateFormat.MMMEd(locale).format(local)} ${formatClock(local, locale)}';

/// The day of a moment as people call it on the day of [now]: `Bugün`, `Dün`,
/// `20 Aralık Pazar`.
String dayHeading(
        AppLocalizations l10n, DateTime local, DateTime now, String locale) =>
    switch (_daysBefore(local, now)) {
      0 => l10n.newsToday,
      1 => l10n.newsYesterday,
      _ => DateFormat.MMMMEEEEd(locale).format(local),
    };

/// Day and time within a sentence: `bugün 16.32`, `dün 21.15`,
/// `20 Aralık 11.30`.
String relativeDayTime(
    AppLocalizations l10n, DateTime local, DateTime now, String locale) {
  final time = formatClock(local, locale);
  return switch (_daysBefore(local, now)) {
    0 => l10n.newsTimeToday(time),
    1 => l10n.newsTimeYesterday(time),
    _ => '${DateFormat.MMMMd(locale).format(local)} $time',
  };
}

/// Calendar days, whatever the hours; UTC, because there every day has 24.
int _daysBefore(DateTime local, DateTime now) =>
    DateTime.utc(now.year, now.month, now.day)
        .difference(DateTime.utc(local.year, local.month, local.day))
        .inDays;
