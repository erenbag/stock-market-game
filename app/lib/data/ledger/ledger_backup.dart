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
  final path = await _pathOf(db);
  if (path == null) return;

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
    // Dart cannot sync a directory: a power loss may undo this rename, but the
    // complete copy is then still there under its first name.
    await partial.rename(backup);
  } catch (_) {
    // It may be what filled the disk.
    await _tryDelete(partial);
    rethrow;
  }
}

/// Renames the backups next to the open ledger to `.lost-v<version>`, which
/// [deleteLedgerBackups] leaves alone. Call it while a new ledger is created: a
/// backup that is there already is of a ledger that was lost.
///
/// An earlier file is never replaced. Throws if a backup cannot be renamed; the
/// new ledger must not be created then, or the next open would delete it.
Future<void> keepLostLedgerBackups(DatabaseConnectionUser db) async {
  final path = await _pathOf(db);
  if (path == null) return;
  final names = _backupNames(path);
  for (final entry in await File(path).parent.list().toList()) {
    final version = names.firstMatch(p.basename(entry.path));
    if (entry is! File || version == null || version[2] != null) continue;
    final lost = '$path$_lostSuffix${version[1]}';
    var name = lost;
    for (var n = 2; await _exists(name); n++) {
      name = '$lost-$n';
    }
    await entry.rename(name);
  }
}

/// Whether a complete backup lies next to [ledger]. A directory that cannot be
/// listed counts as one, so that nothing is removed unchecked.
Future<bool> hasLedgerBackup(File ledger) async {
  final names = _backupNames(ledger.path);
  try {
    return await ledger.parent.list().any((entry) {
      final match = names.firstMatch(p.basename(entry.path));
      return entry is File && match != null && match[2] == null;
    });
  } on FileSystemException {
    return true;
  }
}

/// Removes every backup of [ledger]. Call it only after that opened and its
/// audit found nothing, or if there is only a half-written one. One that cannot
/// be removed now is removed next time.
Future<void> deleteLedgerBackups(File ledger) async {
  final names = _backupNames(ledger.path);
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
const _lostSuffix = '.lost-v';

/// Group 1 is the version, group 2 is there for a half-written copy.
RegExp _backupNames(String ledgerPath) =>
    RegExp('^${RegExp.escape(p.basename(ledgerPath) + _suffix)}'
        r'(\d+)'
        '(${RegExp.escape(_partialSuffix)})?\$');

/// The file of the open ledger, null for an in-memory database.
Future<String?> _pathOf(DatabaseConnectionUser db) async {
  final main = await db
      .customSelect("SELECT file FROM pragma_database_list WHERE name = 'main'")
      .getSingle();
  final path = main.read<String?>('file') ?? '';
  return path.isEmpty ? null : path;
}

Future<bool> _exists(String path) async =>
    await FileSystemEntity.type(path) != FileSystemEntityType.notFound;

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
