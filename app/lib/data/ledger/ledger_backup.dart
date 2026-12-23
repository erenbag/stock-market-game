/// The copy of the ledger that is made before a schema migration
/// (docs/veri-modeli.md section 8).
library;

import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

/// Copies the open ledger, which has schema [version], to a file next to it.
/// Does nothing for an in-memory database.
///
/// The copy gets its name only when it is complete, checked and on disk, so an
/// earlier backup is replaced by a good one or not at all. Each version has
/// its own name: a ledger that a bad migration left behind does not replace
/// the backup from before that migration.
///
/// Throws if any of this fails; the migration must not start then.
Future<void> writeLedgerBackup(DatabaseConnectionUser db, int version) async {
  final main = await db
      .customSelect("SELECT file FROM pragma_database_list WHERE name = 'main'")
      .getSingle();
  final path = main.read<String?>('file') ?? '';
  if (path.isEmpty) return;

  final backup = '$path$_suffix$version';
  final partial = File('$backup$_partialSuffix');
  // VACUUM INTO refuses a file that is there; an app killed here leaves one.
  if (await partial.exists()) await partial.delete();
  try {
    // Reads through the connection, so the write-ahead log is included.
    await db.customStatement('VACUUM INTO ?', [partial.path]);
    await _check(db, partial.path, version);
    // SQLite does not flush the file it writes here.
    final handle = await partial.open(mode: FileMode.append);
    try {
      await handle.flush();
    } finally {
      await handle.close();
    }
    await partial.rename(backup);
  } catch (_) {
    // It may be what filled the disk.
    await _tryDelete(partial);
    rethrow;
  }
}

/// Removes every backup of [ledger]. Call it only after that opened
/// successfully. One that cannot be removed now is removed next time.
Future<void> deleteLedgerBackups(File ledger) async {
  final names = RegExp('^${RegExp.escape(p.basename(ledger.path) + _suffix)}'
      r'\d+'
      '(${RegExp.escape(_partialSuffix)})?\$');
  try {
    await for (final entry in ledger.parent.list()) {
      if (entry is File && names.hasMatch(p.basename(entry.path))) {
        await _tryDelete(entry);
      }
    }
  } on FileSystemException {
    // The ledger itself is fine.
  }
}

const _suffix = '.backup-v';
const _partialSuffix = '.tmp';

Future<void> _check(DatabaseConnectionUser db, String path, int version) async {
  await db.customStatement('ATTACH ? AS backup', [path]);
  try {
    final found =
        await db.customSelect('PRAGMA backup.user_version').getSingle();
    final check = await db.customSelect('PRAGMA backup.quick_check').get();
    if (found.data.values.single != version ||
        check.length != 1 ||
        check.single.data.values.single != 'ok') {
      throw StateError('the ledger backup is damaged');
    }
  } finally {
    await db.customStatement('DETACH backup');
  }
}

Future<void> _tryDelete(File file) async {
  try {
    await file.delete();
  } on FileSystemException {
    // Not there, or in use.
  }
}
