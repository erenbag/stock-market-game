/// What a player keeps when the market starts anew (docs/veri-modeli.md
/// section 8).
library;

import 'dart:convert';
import 'dart:io';

/// Titles, lessons and marks, without the times: those are of a market that is
/// gone.
class CarriedProgress {
  const CarriedProgress({
    required this.level,
    required this.lessons,
    required this.popups,
    required this.settings,
  });

  final int level;

  /// The ids of the completed lessons.
  final List<String> lessons;

  /// The ids of the lessons whose pop-up was shown.
  final List<String> popups;

  /// Rows of the table `settings`.
  final Map<String, String> settings;
}

/// Keeps the [CarriedProgress] in [file] from before the old ledger is moved
/// until the new one has it, which may be after another start of the app: a new
/// ledger waits for the first tick of its market.
class ProgressCarry {
  const ProgressCarry(this.file);

  final File file;

  /// The file has all of [progress] or, if this throws, what it had before.
  Future<void> write(CarriedProgress progress) async {
    final partial = File('${file.path}.tmp');
    await partial.writeAsString(
        jsonEncode({
          'level': progress.level,
          'lessons': progress.lessons,
          'popups': progress.popups,
          'settings': progress.settings,
        }),
        flush: true);
    await partial.rename(file.path);
  }

  /// Null if there is none. Throws a [FormatException] if it makes no sense and
  /// a [FileSystemException] if it cannot be read.
  Future<CarriedProgress?> read() async {
    if (!await file.exists()) return null;
    // Not readAsString, for which bytes that are no text are a file error.
    if (jsonDecode(utf8.decode(await file.readAsBytes()))
        case {
          'level': final int level,
          'lessons': final List<Object?> lessons,
          'popups': final List<Object?> popups,
          'settings': final Map<String, Object?> settings,
        }) {
      return CarriedProgress(
        level: level,
        lessons: [...lessons.whereType<String>()],
        popups: [...popups.whereType<String>()],
        settings: {
          for (final MapEntry(:key, :value) in settings.entries)
            if (value is String) key: value,
        },
      );
    }
    throw const FormatException('not the progress of a player');
  }

  /// Does nothing if there is none. One that cannot be removed now is removed
  /// at the next start.
  Future<void> clear() async {
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // The ledger itself is fine.
    }
  }
}
