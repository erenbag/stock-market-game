/// The on-device money ledger (docs/veri-modeli.md sections 4, 6 and 8).
library;

import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/isolate.dart' show DriftRemoteException;
import 'package:drift/native.dart';

import '../../config/game_config.g.dart';
import 'uuid.dart';

part 'ledger_database.g.dart';

/// The file was written by a newer version of the app. It is left as it is;
/// the player has to update the app.
class LedgerTooNew implements Exception {
  const LedgerTooNew({required this.found, required this.supported});

  final int found;
  final int supported;

  @override
  String toString() => 'LedgerTooNew(found $found, supported $supported)';
}

/// `meta.schema_version` and `PRAGMA user_version` disagree.
class LedgerVersionMismatch implements Exception {
  const LedgerVersionMismatch({required this.meta, required this.file});

  final int meta;
  final int file;

  @override
  String toString() => 'LedgerVersionMismatch(meta $meta, file $file)';
}

/// The original of an [error] thrown by a ledger query. Errors arrive wrapped
/// from the background isolate, those of the migration twice. drift wraps once
/// more when its `ROLLBACK` fails because SQLite has already rolled back by
/// itself, which it may do on a full disk or an I/O error.
Object ledgerErrorCause(Object error) {
  var cause = error;
  while (true) {
    switch (cause) {
      case DriftRemoteException(:final remoteCause):
        cause = remoteCause;
      case CouldNotRollBackException(cause: final original):
        cause = original;
      default:
        return cause;
    }
  }
}

/// Whether [error] says that the device could not write the file, so that the
/// same call may work later. Any other SQLite error is not like that: a
/// constraint or trigger failure is a bug, and a corrupt file stays corrupt.
bool isLedgerStorageFailure(Object error) {
  final cause = ledgerErrorCause(error);
  return cause is SqliteException &&
      const {
        5, // SQLITE_BUSY
        8, // SQLITE_READONLY
        10, // SQLITE_IOERR
        13, // SQLITE_FULL
        14, // SQLITE_CANTOPEN
      }.contains(cause.resultCode);
}

@DriftDatabase(include: {'ledger.drift'})
class LedgerDatabase extends _$LedgerDatabase {
  /// The connection settings are applied to any executor, in-memory ones
  /// included, when it is first used.
  LedgerDatabase(super.executor);

  /// Opens the ledger in [file] on a background isolate and creates it if it
  /// does not exist.
  ///
  /// Throws [LedgerTooNew] or [LedgerVersionMismatch], and SQLite's own errors
  /// for an unreadable file. A file that cannot be opened is never deleted or
  /// reset.
  static Future<LedgerDatabase> open(File file) async {
    final db = LedgerDatabase(NativeDatabase.createInBackground(file));
    try {
      // drift opens lazily; the first query runs the version check.
      await db.customSelect('SELECT 1').get();
      return db;
    } catch (error, stackTrace) {
      await db.close();
      Error.throwWithStackTrace(ledgerErrorCause(error), stackTrace);
    }
  }

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        // One transaction, version number included: a process killed here
        // leaves an empty file, not half a schema that can never be opened.
        onCreate: (m) => transaction(() async {
          await m.createAll();
          await customStatement('PRAGMA user_version = $schemaVersion');
        }),
        // drift calls this for any other version, newer ones included. It must
        // throw before anything writes to the file, and `journal_mode` does:
        // that is why the settings are not in the executor's `setup`.
        onUpgrade: (m, from, to) async {
          if (from > to) throw LedgerTooNew(found: from, supported: to);
          throw StateError('no migration from schema version $from');
        },
        beforeOpen: (details) async {
          await _checkMetaVersion();
          await _configureConnection();
        },
      );

  String? _journalMode;

  /// The journal mode SQLite uses, null before the database is open. `wal` is
  /// requested, but SQLite keeps `delete` where the file system cannot do it.
  /// That is accepted: with `synchronous = FULL` both survive a crash.
  String? get journalMode => _journalMode;

  /// Every setting except `journal_mode` belongs to the connection, not to the
  /// file. `foreign_keys` is ignored inside a transaction; drift runs
  /// `beforeOpen` outside one.
  Future<void> _configureConnection() async {
    final mode = await customSelect('PRAGMA journal_mode = WAL').getSingle();
    _journalMode = mode.read<String>('journal_mode');
    await customStatement('PRAGMA synchronous = FULL');
    await customStatement('PRAGMA foreign_keys = ON');
    // Without this, INSERT OR REPLACE deletes rows past the delete triggers.
    await customStatement('PRAGMA recursive_triggers = ON');
  }

  Future<void> _checkMetaVersion() async {
    final row =
        await customSelect('SELECT schema_version FROM meta').getSingleOrNull();
    final version = row?.read<int>('schema_version');
    if (version != null && version != schemaVersion) {
      throw LedgerVersionMismatch(meta: version, file: schemaVersion);
    }
  }

  /// Writes the starting state at market time [marketMs], all of it or none.
  /// Does nothing if the ledger already has one.
  Future<void> ensureInitialized({required int marketMs}) {
    return transaction(() async {
      final existing = await customSelect('SELECT 1 FROM meta').get();
      if (existing.isNotEmpty) return;
      const cash = GameConfig.startingCashKurus;
      await customStatement(
        'INSERT INTO meta (id, schema_version, install_id, created_ms, '
        'starting_cash_kurus) VALUES (1, ?, ?, ?, ?)',
        [schemaVersion, uuidV4(), marketMs, cash],
      );
      await customStatement(
        'INSERT INTO cash_ledger (time_ms, kind, amount_kurus, '
        "balance_after_kurus) VALUES (?, 'initial', ?, ?)",
        [marketMs, cash, cash],
      );
      await customStatement(
        'INSERT INTO market_cursor (id, applied_ms) VALUES (1, ?)',
        [marketMs],
      );
      await customStatement('INSERT INTO progress (id, level) VALUES (1, 1)');
    });
  }
}
