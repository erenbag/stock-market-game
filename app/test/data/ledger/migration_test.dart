import 'dart:io';
import 'dart:isolate';

import 'package:drift/drift.dart' show ApplyInterceptor, Migrator, QueryExecutor;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:stockgame/data/ledger/audit.dart';
import 'package:stockgame/data/ledger/ledger_copy_audit.dart';
import 'package:stockgame/data/ledger/ledger_database.dart';

import '../../generated/ledger_schemas/schema.dart';
import '../../support/ledger_harness.dart';
import '../../support/statement_hook.dart';

/// A later version of the app, which adds a column. Only tests have one: the
/// app's own schema is version 2.
class _NextLedger extends LedgerDatabase {
  _NextLedger(super.executor, {this.onStep});

  /// Runs after the column was added, inside the migration's transaction.
  final Future<void> Function(LedgerDatabase db)? onStep;

  @override
  int get schemaVersion => 3;

  @override
  Future<void> migrateSchema(Migrator m, int from, int to) async {
    if (from < 2) await super.migrateSchema(m, from, 2);
    await customStatement('ALTER TABLE progress ADD COLUMN note TEXT');
    await onStep?.call(this);
  }
}

/// The tables of schema v1.
const _v1Tables = [
  'meta', 'market_cursor', 'stop_orders', 'fund_orders', 'trades', //
  'dividend_payouts', 'cash_ledger', 'positions', 'progress',
  'lesson_progress', 'settings',
];

/// What a file contains: its version, then the rows of every v1 table.
List<Object?> _contents(File file) {
  final raw = sqlite3.open(file.path, mode: OpenMode.readOnly);
  try {
    return [
      raw.userVersion,
      for (final table in _v1Tables)
        raw.select('SELECT * FROM $table ORDER BY 1').rows,
    ];
  } finally {
    raw.close();
  }
}

/// The statements that made the tables, indexes and triggers of [file].
Map<Object?, Object?> _schema(File file) {
  final raw = sqlite3.open(file.path, mode: OpenMode.readOnly);
  try {
    return {
      for (final row in raw.select("SELECT name, sql FROM sqlite_master "
          "WHERE name NOT LIKE 'sqlite_%'"))
        row['name']: row['sql'],
    };
  } finally {
    raw.close();
  }
}

/// An audit that waits, wherever it runs, until the test lets it go on.
class _HeldAudit {
  _HeldAudit() {
    addTearDown(_port.close);
  }

  final _port = ReceivePort();

  /// Completes when the audit has begun, with what lets it go on.
  late final Future<void Function()> started =
      _port.first.then((port) => () => (port as SendPort).send(null));

  LedgerAudit get audit => _heldAudit(_port.sendPort);
}

/// On its own, so that the closure takes only [started] to another isolate.
LedgerAudit _heldAudit(SendPort started) => (db) async {
      final release = ReceivePort();
      started.send(release.sendPort);
      await release.first;
      return runAudit(db);
    };

Future<List<String>> _failingAudit(LedgerDatabase db) async =>
    throw SqliteException(
        extendedResultCode: 11,
        message: 'malformed',
        causingStatement: 'SELECT ?',
        parametersToStatement: [777001]);

Future<List<String>> _unsendableAudit(LedgerDatabase db) async =>
    throw ArgumentError.value(ReceivePort());

/// Runs [sql] on a closed ledger file, without the app's connection settings.
void _tamper(File file, String sql) {
  final raw = sqlite3.open(file.path);
  try {
    raw.execute(sql);
  } finally {
    raw.close();
  }
}

void main() {
  late TempLedger temp;
  late File backup;

  setUp(() {
    temp = TempLedger.create();
    backup = File('${temp.file.path}.backup-v2');
  });

  Future<void> writeLedger() async {
    final db = await temp.open();
    await db.ensureInitialized(marketMs: ledgerStartMs);
    await seedLedger(db);
    await db.closeNow();
  }

  Future<_NextLedger> openNext(
      {File? file, Future<void> Function(LedgerDatabase db)? onStep}) async {
    final db = await LedgerDatabase.openWith(
        file ?? temp.file, (e) => _NextLedger(e, onStep: onStep));
    await db.openAudit; // it may delete the backup
    addTearDown(db.close);
    return db;
  }

  /// Names of the files next to the ledger, SQLite's own ones left out.
  List<String> extraFiles() => [
        for (final entry in temp.file.parent.listSync())
          if (!{'ledger.sqlite', 'ledger.sqlite-wal', 'ledger.sqlite-shm'}
              .contains(p.basename(entry.path)))
            p.basename(entry.path),
      ]..sort();

  group('schema v2', () {
    final verifier = SchemaVerifier(GeneratedHelper());

    test('a new ledger has the committed schema', () async {
      final db = LedgerDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await verifier.migrateAndValidate(db, 2,
          options: const ValidationOptions(validateDropped: true));
    });

    test('a ledger created from the committed schema opens and works',
        () async {
      final db = LedgerDatabase(await verifier.startAt(2));
      addTearDown(db.close);
      await verifier.migrateAndValidate(db, 2,
          options: const ValidationOptions(validateDropped: true));
      await db.ensureInitialized(marketMs: ledgerStartMs);
      await seedLedger(db);
      expect(await runAudit(db), isEmpty);
    });

    test('the verifier sees a difference', () async {
      final schema = await verifier.schemaAt(2);
      schema.rawDatabase.execute('ALTER TABLE progress ADD COLUMN note TEXT');
      final db = LedgerDatabase(schema.newConnection());
      addTearDown(db.close);
      await expectLater(verifier.migrateAndValidate(db, 2),
          throwsA(isA<SchemaMismatch>()));
    });
  });

  group('v1 to v2', () {
    late File file;
    late File v1Backup;

    // Written by the app of phase 5 (commit 4b6835c) with seedLedger: trades,
    // a triggered and an active stop, filled and pending fund orders, a paid
    // and a skipped dividend.
    final original = File('test/fixtures/ledger_v1.sqlite');

    setUp(() {
      file = temp.file;
      original.copySync(file.path);
      v1Backup = File('${file.path}.backup-v1');
    });

    /// Opens [target] as the app does; [onStatement] sees each statement of
    /// the migration's transaction before it runs.
    Future<LedgerDatabase> openV2(
        {File? target, void Function(String sql)? onStatement}) async {
      final db = await LedgerDatabase.openWith(
          target ?? file,
          (QueryExecutor e) => LedgerDatabase(onStatement == null
              ? e
              : e.interceptWith(StatementHook(onStatement))));
      addTearDown(db.close);
      await db.openAudit; // it may delete the backup
      return db;
    }

    test('the fixture is a v1 ledger with one of everything', () {
      final contents = _contents(file);
      expect(contents.first, 1);
      expect([for (final rows in contents.skip(1)) (rows! as List).length],
          [1, 1, 2, 3, 3, 2, 8, 2, 1, 0, 0]);
      expect(_schema(file), hasLength(33));
    });

    test('T-31 the schema is that of a new ledger', () async {
      final verifier = SchemaVerifier(GeneratedHelper());
      final db = LedgerDatabase(await verifier.startAt(1));
      addTearDown(db.close);
      await verifier.migrateAndValidate(db, 2,
          options: const ValidationOptions(validateDropped: true));

      // The verifier compares what it understands; this is the exact text.
      await (await openV2()).close();
      final fresh = TempLedger.create();
      await (await fresh.open(audit: false)).closeNow();
      String squash(Object? sql) => '$sql'.replaceAll(RegExp(r'\s+'), ' ');
      expect(_schema(file).map((k, v) => MapEntry(k, squash(v))),
          _schema(fresh.file).map((k, v) => MapEntry(k, squash(v))));
      expect(_schema(file), hasLength(44)); // 13 tables, 3 indexes, 28 triggers
    });

    test('T-31 keeps every row and starts at level 1', () async {
      final before = _contents(file);
      final db = await openV2();

      expect(await db.value('PRAGMA user_version'), 2);
      expect(await db.value('SELECT schema_version FROM meta'), 2);
      expect(await db.value('PRAGMA recursive_triggers'), 1);
      expect(await db.rows('SELECT * FROM progress'), [
        {'id': 1, 'level': 1}
      ]);
      expect(await db.rows('SELECT * FROM level_events'), isEmpty);
      expect(await db.rows('SELECT * FROM lesson_popups'), isEmpty);
      expect(await runAudit(db), isEmpty);
      expect(await db.rows('SELECT status, qty FROM stop_orders WHERE id = 2'), [
        {'status': 'active', 'qty': 6}
      ]);

      final after = _contents(file);
      expect(after.sublist(2), before.sublist(2));
      // meta: id, schema_version, install_id, created_ms, starting_cash_kurus.
      final oldMeta = (before[1]! as List).single as List;
      expect(after[1], [
        [1, 2, oldMeta[2], 1000, 10000000]
      ]);
      expect(extraFiles(), isEmpty);
    });

    test('T-31 the migrated ledger works, open orders included', () async {
      final db = await openV2();
      await db.run('''
UPDATE stop_orders SET status = 'cancelled', closed_ms = 7000 WHERE id = 2;
UPDATE fund_orders SET status = 'cancelled', closed_ms = 7000 WHERE id = 2;
UPDATE market_cursor SET applied_ms = 7000;
INSERT INTO lesson_progress VALUES ('komisyon', 7000);
INSERT INTO lesson_popups VALUES ('komisyon', 7000);
INSERT INTO level_events VALUES (2, 6500);
UPDATE progress SET level = 2''');
      expect(await runAudit(db), isEmpty);
      await expectLater(db.run('DELETE FROM lesson_progress'),
          throwsSql('lessons_append_only'));
    });

    test('T-31 a v1 ledger without its starting state migrates too', () async {
      file.deleteSync();
      final verifier = SchemaVerifier(GeneratedHelper());
      final empty = await verifier.schemaAt(1);
      empty.rawDatabase.execute('VACUUM INTO ?', [file.path]);
      empty.close();

      final db = await openV2();
      await db.ensureInitialized(marketMs: 5000);
      expect(await runAudit(db), isEmpty);
      await db.close();
      await openV2();
      expect(extraFiles(), isEmpty);
    });

    test('T-32 a failure at any statement leaves the v1 ledger', () async {
      final before = _contents(file);
      final schema = _schema(file);
      var failures = 0;
      while (true) {
        var seen = 0;
        try {
          await openV2(onStatement: (sql) {
            // drift also writes the version after its step and ignores an
            // error there; the app's own statement for it is in upper case.
            if (sql.startsWith('pragma')) return;
            if (seen++ == failures) throw const FormatException('injected');
          });
          break;
        } on FormatException {
          failures++;
        }
        expect(_contents(file), before, reason: 'statement $failures');
        expect(_schema(file), schema, reason: 'statement $failures');
        expect(_contents(v1Backup), before, reason: 'statement $failures');
        expect(extraFiles(), ['ledger.sqlite.backup-v1']);
      }
      expect(failures, 13); // 2 tables, 9 triggers, meta and user_version
      // The last attempt completed the migration.
      expect(_contents(file).first, 2);
      expect(_contents(file).sublist(2), before.sublist(2));
      expect(extraFiles(), isEmpty);
    });

    test('T-32 an app killed before the commit left the v1 ledger', () async {
      final before = _contents(file);
      final killed = TempLedger.create().file;
      await openV2(onStatement: (_) {
        // The last copy is from before the last statement.
        file.copySync(killed.path);
        File('${file.path}-wal').copySync('${killed.path}-wal');
      });
      expect(_contents(killed), before);
      final db = await openV2(target: killed);
      expect(await db.value('PRAGMA user_version'), 2);
      expect(await runAudit(db), isEmpty);
    });

    test('T-33 the backup stays while the audit finds something', () async {
      _tamper(file, 'UPDATE positions SET cost_basis_kurus = 25284 '
          "WHERE instrument_id = 'C1'");
      final before = _contents(file);

      // The ledger opens, and later opens do not remove the backup either.
      for (var visit = 1; visit <= 2; visit++) {
        final db = await openV2();
        expect('${await db.openAudit}', 'LedgerAuditFindings([A-13])');
        await db.close();
        expect(extraFiles(), ['ledger.sqlite.backup-v1'], reason: '$visit');
        expect(_contents(v1Backup), before);
      }

      _tamper(file, 'UPDATE positions SET cost_basis_kurus = 25285 '
          "WHERE instrument_id = 'C1'");
      await openV2();
      expect(extraFiles(), isEmpty);
    });

    test('T-33 the backup stays if the audit cannot run', () async {
      // A-3 and A-12 read the table and become findings; the replay of A-13
      // reads it too and throws.
      _tamper(file, 'DROP TABLE positions');
      final db = await openV2();
      expect(await db.value('PRAGMA user_version'), 2);
      expect(
          await db.openAudit,
          isA<SqliteException>().having(
              (e) => e.message, 'message', contains('no such table')));
      expect(extraFiles(), ['ledger.sqlite.backup-v1']);
    });

    group('the audit after the migration', () {
      late _HeldAudit held;
      setUp(() => held = _HeldAudit());

      Future<LedgerDatabase> openHeld() async {
        final db = await LedgerDatabase.openWith(file, LedgerDatabase.new,
                audit: held.audit)
            .timeout(const Duration(seconds: 10));
        addTearDown(db.close);
        return db;
      }

      test('does not hold up the open or a write', () async {
        final db = await openHeld();
        var ended = false;
        final audit = db.openAudit.whenComplete(() => ended = true);
        final release = await held.started;

        await db.run('UPDATE market_cursor SET applied_ms = 7000');
        expect(await db.value('SELECT applied_ms FROM market_cursor'), 7000);
        expect(ended, isFalse);
        expect(extraFiles(), ['ledger.sqlite.backup-v1']);

        release();
        expect(await audit, isNull);
        expect(extraFiles(), isEmpty);
      });

      test('sees the ledger as it was opened, not what is traded meanwhile',
          () async {
        _tamper(file, 'UPDATE positions SET cost_basis_kurus = 25284 '
            "WHERE instrument_id = 'C1'");
        final db = await openHeld();
        final release = await held.started;
        // A trade may repair by chance what the migration broke.
        await db.run('UPDATE positions SET cost_basis_kurus = 25285 '
            "WHERE instrument_id = 'C1'");
        expect(await runAudit(db), isEmpty);
        // And what goes wrong later is not the migration's.
        await db.run("UPDATE positions SET qty = 7 WHERE instrument_id = 'C1'");
        release();
        expect('${await db.openAudit}', 'LedgerAuditFindings([A-13])');
        expect(extraFiles(), ['ledger.sqlite.backup-v1']);
      });

      test('ends as usual if the ledger is closed meanwhile', () async {
        final db = await openHeld();
        final release = await held.started;
        await db.close();
        expect(extraFiles(), ['ledger.sqlite.backup-v1']);
        release();
        expect(await db.openAudit, isNull);
        expect(extraFiles(), isEmpty);
      });

      test('has an error without its values if it fails', () async {
        final db = await LedgerDatabase.openWith(file, LedgerDatabase.new,
            audit: _failingAudit);
        addTearDown(db.close);
        final problem = await db.openAudit;
        expect(problem, isA<SqliteException>());
        expect('$problem', contains('SELECT ?'));
        expect('$problem', isNot(contains('777001')));
        expect(extraFiles(), ['ledger.sqlite.backup-v1']);
      });

      test('has a result for an error that cannot leave the isolate', () async {
        final db = await LedgerDatabase.openWith(file, LedgerDatabase.new,
            audit: _unsendableAudit);
        addTearDown(db.close);
        expect(await db.openAudit, isNotNull);
        expect(extraFiles(), ['ledger.sqlite.backup-v1']);
      });

      test('does not run without a backup', () async {
        await openV2();
        final db = await LedgerDatabase.openWith(file, LedgerDatabase.new,
            audit: _failingAudit);
        addTearDown(db.close);
        expect(await db.openAudit, isNull);
      });
    });
  });

  group('T-16 migration_vN_to_vN+1_preserves_ledger', () {
    test('rows stay, both version numbers move, the backup is removed',
        () async {
      await writeLedger();
      final before = _contents(temp.file);

      final db = await openNext();

      expect(await db.value('PRAGMA user_version'), 3);
      expect(await db.value('SELECT schema_version FROM meta'), 3);
      expect(await db.rows('SELECT * FROM progress'), [
        {'id': 1, 'level': 1, 'note': null}
      ]);
      expect(await runAudit(db), isEmpty);
      // market_cursor to positions: everything but the version numbers and
      // the new column.
      expect(_contents(temp.file).sublist(2, 9), before.sublist(2, 9));
      expect(extraFiles(), isEmpty);
    });

    test('the backup is complete before anything changes', () async {
      await writeLedger();
      final before = _contents(temp.file);
      List<Object?>? copy, original;
      await openNext(onStep: (_) async {
        copy = _contents(backup);
        // Another connection sees the file without the open transaction.
        original = _contents(temp.file);
      });
      expect(copy, before);
      expect(original, before);
      expect(copy!.first, 2);
      expect((copy![7]! as List), hasLength(8)); // the seeded cash_ledger
    });

    test('rows that are only in the write-ahead log are backed up', () async {
      final db = await temp.open();
      await db.ensureInitialized(marketMs: ledgerStartMs);
      await seedLedger(db);
      // The files as a killed app leaves them.
      final copy = TempLedger.create().file;
      temp.file.copySync(copy.path);
      File('${temp.file.path}-wal').copySync('${copy.path}-wal');
      final atRest = sqlite3.open(copy.path, mode: OpenMode.readOnly);
      expect(atRest.select('SELECT COUNT(*) FROM cash_ledger').rows, [
        [8]
      ]);
      atRest.close();

      Object? rows;
      await openNext(
          file: copy,
          onStep: (_) async =>
              rows = _contents(File('${copy.path}.backup-v2'))[7]);
      expect(rows, hasLength(8));
    });
  });

  group('a migration that fails', () {
    Future<void> fail(LedgerDatabase db) async {
      await db.customStatement('DROP TABLE settings');
      throw const FormatException('bug in the migration');
    }

    test('leaves the old ledger and the backup, and can be repeated', () async {
      await writeLedger();
      final before = _contents(temp.file);

      for (var attempt = 1; attempt <= 2; attempt++) {
        await expectLater(openNext(onStep: fail), throwsFormatException);
        expect(_contents(temp.file), before);
        expect(_contents(backup), before);
        expect(extraFiles(), ['ledger.sqlite.backup-v2']);
      }

      final db = await openNext();
      expect(await db.value('PRAGMA user_version'), 3);
      expect(await runAudit(db), isEmpty);
      expect(extraFiles(), isEmpty);
    });

    test('still opens in the old app, which then removes the backup', () async {
      await writeLedger();
      await expectLater(openNext(onStep: fail), throwsFormatException);
      final db = await temp.open();
      expect(await db.value('SELECT COUNT(*) FROM settings'), 0);
      expect(extraFiles(), isEmpty);
    });
  });

  group('a backup that fails', () {
    // Nothing can be written where a directory is in the way.
    void blockBackup() => Directory('${backup.path}.tmp').createSync();

    test('stops the migration', () async {
      await writeLedger();
      final before = _contents(temp.file);
      blockBackup();
      var steps = 0;
      Object? error;
      try {
        await openNext(onStep: (_) async => steps++);
      } catch (e) {
        error = e;
      }
      expect(error, isNotNull);
      expect(isLedgerStorageFailure(error!), isTrue, reason: '$error');
      expect(steps, 0);
      expect(_contents(temp.file), before);
      expect(backup.existsSync(), isFalse);
    });

    test('does not touch an earlier good one', () async {
      await writeLedger();
      temp.file.copySync(backup.path);
      final good = backup.readAsBytesSync();
      blockBackup();
      await expectLater(openNext(), throwsA(anything));
      expect(backup.readAsBytesSync(), good);
    });

    test('a half-written one from a killed app is replaced', () async {
      await writeLedger();
      File('${backup.path}.tmp').writeAsBytesSync(List.filled(5000, 65));
      final before = _contents(temp.file);
      List<Object?>? copy;
      final db =
          await openNext(onStep: (_) async => copy = _contents(backup));
      expect(copy, before);
      expect(await runAudit(db), isEmpty);
      expect(extraFiles(), isEmpty);
    });
  });

  test('a damaged ledger never replaces a good backup', () async {
    await writeLedger();
    temp.file.copySync(backup.path);
    final good = backup.readAsBytesSync();
    final raw = sqlite3.open(temp.file.path);
    final page = raw.select("SELECT rootpage FROM sqlite_master "
        "WHERE name = 'trades'").single['rootpage'] as int;
    final size = raw.select('PRAGMA page_size').single.values.single as int;
    raw.close();
    final handle = temp.file.openSync(mode: FileMode.append);
    handle.setPositionSync((page - 1) * size);
    handle.writeFromSync(List.filled(size, 255));
    handle.closeSync();

    var steps = 0;
    await expectLater(openNext(onStep: (_) async => steps++),
        throwsSql('malformed'));
    expect(steps, 0);
    expect(backup.readAsBytesSync(), good);
    expect(extraFiles(), ['ledger.sqlite.backup-v2']);
  });

  test('a backup left by an app killed after the migration is removed',
      () async {
    await writeLedger();
    await (await openNext()).close();
    backup.writeAsStringSync('left over');
    await openNext();
    expect(extraFiles(), isEmpty);
  });

  group('the backup of a lost ledger', () {
    File lost(String suffix) => File('${temp.file.path}.lost-$suffix');

    test('survives the new ledger, however often that is opened', () async {
      backup.writeAsStringSync('the only copy');
      for (var visit = 1; visit <= 3; visit++) {
        await (await temp.open(audit: false)).closeNow();
        expect(extraFiles(), ['ledger.sqlite.lost-v2'], reason: '$visit');
        expect(lost('v2').readAsStringSync(), 'the only copy');
      }
    });

    test('never replaces an earlier one', () async {
      for (final copy in ['first', 'second', 'third']) {
        backup.writeAsStringSync(copy);
        await (await temp.open(audit: false)).closeNow();
        temp.file.deleteSync();
      }
      expect(extraFiles(), [
        'ledger.sqlite.lost-v2',
        'ledger.sqlite.lost-v2-2',
        'ledger.sqlite.lost-v2-3',
      ]);
      expect(lost('v2').readAsStringSync(), 'first');
      expect(lost('v2-2').readAsStringSync(), 'second');
      expect(lost('v2-3').readAsStringSync(), 'third');
    });

    test('is kept if the app dies before the new ledger is complete', () async {
      backup.writeAsStringSync('the only copy');
      temp.file.createSync();
      await (await temp.open(audit: false)).closeNow();
      await (await temp.open(audit: false)).closeNow();
      expect(lost('v2').readAsStringSync(), 'the only copy');
    });

    test('a half-written one is not kept', () async {
      File('${backup.path}.tmp').writeAsStringSync('half');
      await temp.open(audit: false);
      expect(extraFiles(), isEmpty);
    });
  });

  test('meta and file must agree before a migration', () async {
    await writeLedger();
    final raw = sqlite3.open(temp.file.path);
    raw.execute('UPDATE meta SET schema_version = 3');
    raw.close();
    var steps = 0;
    await expectLater(
        openNext(onStep: (_) async => steps++),
        throwsA(isA<LedgerVersionMismatch>()
            .having((e) => e.meta, 'meta', 3)
            .having((e) => e.file, 'file', 2)));
    expect(steps, 0);
    expect(extraFiles(), isEmpty);
  });

  test('no migration, no backup: new, current, newer and in-memory ledgers',
      () async {
    // A directory in the way of the backup would make any attempt fail.
    Directory('${backup.path}.tmp').createSync();
    await writeLedger();
    await (await temp.open()).closeNow();
    final raw = sqlite3.open(temp.file.path);
    raw.execute('PRAGMA user_version = 4');
    raw.close();
    await expectLater(openNext(), throwsA(isA<LedgerTooNew>()));
    expect(extraFiles(), ['ledger.sqlite.backup-v2.tmp']);

    final memory = sqlite3.openInMemory();
    final old = LedgerDatabase(NativeDatabase.opened(memory,
        closeUnderlyingOnClose: false));
    await old.ensureInitialized(marketMs: ledgerStartMs);
    await old.close();
    final next = _NextLedger(NativeDatabase.opened(memory));
    addTearDown(next.close);
    expect(await next.value('SELECT schema_version FROM meta'), 3);
  });
}
