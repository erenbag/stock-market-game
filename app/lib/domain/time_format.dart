/// Clock formatting in Turkey time (fixed UTC+03:00, no DST), the same for
/// every device like the market day rule.
library;

const int _istanbulOffsetMs = 3 * 3600000;

/// `HH:MM` of an epoch-ms instant in Istanbul time: `21:00Z` -> `00:00`.
String formatClockIstanbul(int ms) {
  final local = ms + _istanbulOffsetMs;
  final minuteOfDay = (local ~/ 60000) % 1440;
  final h = (minuteOfDay ~/ 60).toString().padLeft(2, '0');
  final m = (minuteOfDay % 60).toString().padLeft(2, '0');
  return '$h:$m';
}
