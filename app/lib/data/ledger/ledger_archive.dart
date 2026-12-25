/// Puts a ledger aside so that a new one can take its place
/// (docs/veri-modeli.md section 8). A ledger is never deleted.
library;

import 'dart:io';

import 'package:path/path.dart' as p;

import 'ledger_database.dart' show LedgerDatabase;

/// Why a ledger was put aside. The names are part of the folder names.
enum ArchiveReason {
  /// SQLite cannot read it.
  damaged,

  /// It belongs to a market that was started anew.
  market,

  /// The player chose another copy.
  replaced,
}

/// Moves the closed [ledger] with its `-wal` and `-shm` files to
/// `ledger-<reason>-<n>` next to it. Backups stay: creating the new ledger
/// renames them.
///
/// The ledger itself goes last. If this throws or the app dies halfway it is
/// still in its place, and the next call moves the rest to the same folder. A
/// new ledger thus never meets the files of the old one, which SQLite would
/// apply to it. Nothing in a folder is ever replaced.
///
/// Unless it is damaged, all of the ledger must be in its file, see
/// [LedgerDatabase.emptyLog]; this throws a [StateError] if not. Moving a log
/// with trades first would leave, if the app dies then, a ledger that opens as
/// if they had never been.
Future<Directory> archiveLedger(File ledger, ArchiveReason reason) async {
  final beside = [
    // `-journal` is there if the app died before the ledger used a log.
    for (final suffix in ['-shm', '-wal', '-journal'])
      if (await File('${ledger.path}$suffix').exists())
        File('${ledger.path}$suffix'),
  ];
  if (reason != ArchiveReason.damaged) {
    for (final file in beside) {
      if (!file.path.endsWith('-shm') && await file.length() > 0) {
        throw StateError('the ledger was not closed cleanly');
      }
    }
  }
  final folder = await _folderFor(ledger, reason, beside);
  await folder.create();
  for (final file in [...beside, ledger]) {
    await file.rename(p.join(folder.path, p.basename(file.path)));
  }
  return folder;
}

/// The last folder if its move was not finished, or else a new one. If a file
/// that is to be moved is in it already, the ledger was used in between: the
/// two do not belong together then.
Future<Directory> _folderFor(
    File ledger, ArchiveReason reason, List<File> beside) async {
  final names = RegExp('^ledger-${reason.name}-(\\d+)\$');
  var last = 0;
  await for (final entry in ledger.parent.list()) {
    final n = names.firstMatch(p.basename(entry.path))?[1];
    if (n != null && int.parse(n) > last) last = int.parse(n);
  }
  Directory numbered(int n) =>
      Directory(p.join(ledger.parent.path, 'ledger-${reason.name}-$n'));

  if (last == 0) return numbered(1);
  for (final file in [ledger, ...beside]) {
    final moved = p.join(numbered(last).path, p.basename(file.path));
    if (await File(moved).exists()) return numbered(last + 1);
  }
  return numbered(last);
}
