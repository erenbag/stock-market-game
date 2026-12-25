/// The on-device money ledger (docs/veri-modeli.md sections 4, 6 and 8).
library;

import 'dart:io';
import 'dart:isolate';

import 'package:drift/drift.dart';
import 'package:drift/isolate.dart' show DriftRemoteException;
import 'package:drift/native.dart';
import 'package:meta/meta.dart';

import '../../config/game_config.g.dart';
import 'audit.dart';
import 'ledger_backup.dart';
import 'ledger_copy_audit.dart';
import 'ledger_steps.dart';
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

/// [error] for the device log: an SQLite error keeps its codes and its statement
/// but not the values of that, which are amounts, trades and the install id.
Object ledgerErrorForLog(Object error) {
  final cause = ledgerErrorCause(error);
  if (cause is! SqliteException) return cause;
  return SqliteException(
    extendedResultCode: cause.extendedResultCode,
    message: cause.message,
    explanation: cause.explanation,
    operation: cause.operation,
    causingStatement: cause.causingStatement,
    offset: cause.offset,
  );
}

/// Whether [error] says that the device could not write the file, so that the
/// same call may work later. Any other SQLite error is not like that: a
/// constraint or trigger failure is a bug, and a corrupt file stays corrupt.
bool isLedgerStorageFailure(Object error) {
  final cause = ledgerErrorCause(error);
  // From the backup before a migration, which is a plain file.
  if (cause is FileSystemException) return true;
  return cause is SqliteException &&
      const {
        5, // SQLITE_BUSY
        8, // SQLITE_READONLY
        10, // SQLITE_IOERR
        13, // SQLITE_FULL
        14, // SQLITE_CANTOPEN
      }.contains(cause.resultCode);
}

/// Whether [error] says that the file itself is damaged. Neither trying again
/// nor free space helps then; the ledger can only be put aside.
bool isLedgerDamaged(Object error) {
  final cause = ledgerErrorCause(error);
  if (cause is LedgerVersionMismatch) return true;
  return cause is SqliteException &&
      const {
        11, // SQLITE_CORRUPT
        26, // SQLITE_NOTADB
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
  /// for an unreadable file. A migration first writes a backup next to [file]
  /// and does not start without it. While there is one, every open starts
  /// [openAudit], which removes it if nothing is wrong. If [file] is new, a
  /// backup next to it is of a lost ledger and is kept under another name. A
  /// file that cannot be opened is never deleted or reset.
  static Future<LedgerDatabase> open(File file) =>
      openWith(file, LedgerDatabase.new);

  /// [open] for a test's subclass or executor, such as one with a later schema
  /// or one that fails.
  @visibleForTesting
  static Future<T> openWith<T extends LedgerDatabase>(
      File file, T Function(QueryExecutor executor) create,
      {LedgerAudit audit = runAudit}) async {
    final db = create(NativeDatabase.createInBackground(file));
    try {
      // drift opens lazily; the first query runs the version check.
      await db.customSelect('SELECT 1').get();
      // Not only after a migration: a backup that an earlier open kept, or that
      // an app killed before its audit left, must not go unchecked.
      if (await hasLedgerBackup(file)) {
        await db._startAudit(file, audit);
      } else {
        await deleteLedgerBackups(file); // a half-written one
      }
      return db;
    } catch (error, stackTrace) {
      await db.close();
      Error.throwWithStackTrace(ledgerErrorCause(error), stackTrace);
    }
  }

  /// Audits the ledger as it is now and removes its backups if nothing is
  /// wrong. Returns when the state to audit is fixed, not when the audit ends.
  ///
  /// The audit works on a copy: it can take seconds on a long ledger, and on
  /// this connection every order would wait for it. A later trade can hide
  /// damage (selling all of a position with a wrong cost does), so the copy is
  /// made before the open returns.
  Future<void> _startAudit(File file, LedgerAudit audit) async {
    final copied = ReceivePort();
    final result =
        auditLedgerCopy(file.path, schemaVersion, audit, copied.sendPort);
    _openAudit = result.then((problem) async {
      if (problem == null) await deleteLedgerBackups(file);
      return problem;
    });
    await Future.any([copied.first, result]);
    copied.close();
  }

  Future<Object?> _openAudit = Future.value();

  /// What the audit of a ledger with a backup says is wrong: null if nothing or
  /// if there was no backup, [LedgerAuditFindings], or the error of an audit
  /// that failed, without values. Runs on after [open] has returned, also if
  /// the ledger is closed. Completes when a backup that is no longer needed is
  /// removed, never with an error.
  Future<Object?> get openAudit => _openAudit;

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        // One transaction, version number included: a process killed here
        // leaves an empty file, not half a schema that can never be opened.
        onCreate: (m) async {
          await keepLostLedgerBackups(this);
          await transaction(() async {
            await m.createAll();
            await customStatement('PRAGMA user_version = $schemaVersion');
          });
        },
        // drift calls this for any other version, newer ones included. It must
        // throw before anything writes to the file, and `journal_mode` does:
        // that is why the settings are not in the executor's `setup`.
        onUpgrade: (m, from, to) async {
          if (from > to) throw LedgerTooNew(found: from, supported: to);
          await _checkMetaVersion(from);
          await writeLedgerBackup(this, from);
          // One transaction, both version numbers included, as in onCreate.
          await transaction(() async {
            await migrateSchema(m, from, to);
            await customStatement('UPDATE meta SET schema_version = ?', [to]);
            await customStatement('PRAGMA user_version = $to');
          });
        },
        beforeOpen: (details) async {
          await _checkMetaVersion(schemaVersion);
          await _configureConnection();
        },
      );

  /// Changes the tables of schema version [from] into those of [to]. Runs in
  /// the migration's transaction; rows of the ledger are never removed.
  @protected
  Future<void> migrateSchema(Migrator m, int from, int to) => stepByStep(
        // Titles and lesson pop-ups. v1 never raised the level and never
        // recorded a lesson, so there is nothing to carry over.
        from1To2: (m, schema) async {
          await m.createTable(schema.levelEvents);
          await m.createTable(schema.lessonPopups);
          await m.createTrigger(schema.levelEventsNoUpdate);
          await m.createTrigger(schema.levelEventsNoDelete);
          await m.createTrigger(schema.lessonProgressNoUpdate);
          await m.createTrigger(schema.lessonProgressNoDelete);
          await m.createTrigger(schema.lessonPopupsNoUpdate);
          await m.createTrigger(schema.lessonPopupsNoDelete);
          await m.createTrigger(schema.levelEventsInOrder);
          await m.createTrigger(schema.progressTransition);
          await m.createTrigger(schema.progressNoDelete);
        },
      )(m, from, to);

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

  Future<void> _checkMetaVersion(int fileVersion) async {
    final row =
        await customSelect('SELECT schema_version FROM meta').getSingleOrNull();
    final version = row?.read<int>('schema_version');
    if (version != null && version != fileVersion) {
      throw LedgerVersionMismatch(meta: version, file: fileVersion);
    }
  }

  /// Writes all of the log into the file of the ledger, so that this is whole
  /// without the files beside it. Throws if that cannot be done now.
  Future<void> emptyLog() async {
    final result =
        await customSelect('PRAGMA wal_checkpoint(TRUNCATE)').getSingle();
    // Without a log the other two columns are -1.
    if (result.read<int>('busy') != 0) {
      throw StateError('the log of the ledger is in use');
    }
  }

  /// Whether the ledger has its starting state.
  Future<bool> isInitialized() async =>
      (await customSelect('SELECT 1 FROM meta').get()).isNotEmpty;

  /// Writes the starting state at market time [marketMs], all of it or none.
  /// Does nothing if the ledger already has one.
  Future<void> ensureInitialized({required int marketMs}) {
    return transaction(() async {
      if (await isInitialized()) return;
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
