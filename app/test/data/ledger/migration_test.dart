import 'dart:io';

import 'package:drift/drift.dart' show Migrator;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:stockgame/data/ledger/audit.dart';
import 'package:stockgame/data/ledger/ledger_database.dart';

import '../../generated/ledger_schemas/schema.dart';
import '../../support/ledger_harness.dart';

/// A later version of the app, which adds a column. Only tests have one: the
/// app's own schema is still version 1.
class _NextLedger extends LedgerDatabase {
  _NextLedger(super.executor, {this.onStep});

  /// Runs after the column was added, inside the migration's transaction.
  final Future<void> Function(LedgerDatabase db)? onStep;

  @override
  int get schemaVersion => 2;

  @override
  Future<void> migrateSchema(Migrator m, int from, int to) async {
    await customStatement('ALTER TABLE progress ADD COLUMN note TEXT');
    await onStep?.call(this);
  }
}

/// What a v1 file contains, table by table.
List<Object?> _contents(File file) {
  final raw = sqlite3.open(file.path, mode: OpenMode.readOnly);
  try {
    return [
      raw.userVersion,
      for (final table in [
        'meta', 'market_cursor', 'stop_orders', 'fund_orders', 'trades', //
        'dividend_payouts', 'cash_ledger', 'positions', 'progress',
      ])
        raw.select('SELECT * FROM $table ORDER BY 1').rows,
    ];
  } finally {
    raw.close();
  }
}

void main() {
  late TempLedger temp;
  late File backup;

  setUp(() {
    temp = TempLedger.create();
    backup = File('${temp.file.path}.backup-v1');
  });

  Future<void> writeV1() async {
    final db = await temp.open();
    await db.ensureInitialized(marketMs: ledgerStartMs);
    await seedLedger(db);
    await db.closeNow();
  }

  Future<_NextLedger> openNext(
      {File? file, Future<void> Function(LedgerDatabase db)? onStep}) async {
    final db = await LedgerDatabase.openWith(
        file ?? temp.file, (e) => _NextLedger(e, onStep: onStep));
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

  group('schema v1', () {
    final verifier = SchemaVerifier(GeneratedHelper());

    test('a new ledger has the committed schema', () async {
      final db = LedgerDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await verifier.migrateAndValidate(db, 1,
          options: const ValidationOptions(validateDropped: true));
    });

    test('a ledger created from the committed schema opens and works',
        () async {
      final db = LedgerDatabase(await verifier.startAt(1));
      addTearDown(db.close);
      await verifier.migrateAndValidate(db, 1,
          options: const ValidationOptions(validateDropped: true));
      await db.ensureInitialized(marketMs: ledgerStartMs);
      await seedLedger(db);
      expect(await runAudit(db), isEmpty);
    });

    test('the verifier sees a difference', () async {
      final schema = await verifier.schemaAt(1);
      schema.rawDatabase.execute('ALTER TABLE progress ADD COLUMN note TEXT');
      final db = LedgerDatabase(schema.newConnection());
      addTearDown(db.close);
      await expectLater(verifier.migrateAndValidate(db, 1),
          throwsA(isA<SchemaMismatch>()));
    });
  });

  group('T-16 migration_vN_to_vN+1_preserves_ledger', () {
    test('rows stay, both version numbers move, the backup is removed',
        () async {
      await writeV1();
      final before = _contents(temp.file);

      final db = await openNext();

      expect(await db.value('PRAGMA user_version'), 2);
      expect(await db.value('SELECT schema_version FROM meta'), 2);
      expect(await db.rows('SELECT * FROM progress'), [
        {'id': 1, 'level': 1, 'note': null}
      ]);
      expect(await runAudit(db), isEmpty);
      // stop_orders to positions: everything but the version numbers and the
      // new column.
      expect(_contents(temp.file).sublist(2, 9), before.sublist(2, 9));
      expect(extraFiles(), isEmpty);
    });

    test('the backup is complete before anything changes', () async {
      await writeV1();
      final before = _contents(temp.file);
      List<Object?>? copy, original;
      await openNext(onStep: (_) async {
        copy = _contents(backup);
        // Another connection sees the file without the open transaction.
        original = _contents(temp.file);
      });
      expect(copy, before);
      expect(original, before);
      expect(copy!.first, 1);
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
              rows = _contents(File('${copy.path}.backup-v1'))[7]);
      expect(rows, hasLength(8));
    });
  });

  group('a migration that fails', () {
    Future<void> fail(LedgerDatabase db) async {
      await db.customStatement('DROP TABLE settings');
      throw const FormatException('bug in the migration');
    }

    test('leaves the old ledger and the backup, and can be repeated', () async {
      await writeV1();
      final before = _contents(temp.file);

      for (var attempt = 1; attempt <= 2; attempt++) {
        await expectLater(openNext(onStep: fail), throwsFormatException);
        expect(_contents(temp.file), before);
        expect(_contents(backup), before);
        expect(extraFiles(), ['ledger.sqlite.backup-v1']);
      }

      final db = await openNext();
      expect(await db.value('PRAGMA user_version'), 2);
      expect(await runAudit(db), isEmpty);
      expect(extraFiles(), isEmpty);
    });

    test('still opens in the old app, which then removes the backup', () async {
      await writeV1();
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
      await writeV1();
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
      await writeV1();
      temp.file.copySync(backup.path);
      final good = backup.readAsBytesSync();
      blockBackup();
      await expectLater(openNext(), throwsA(anything));
      expect(backup.readAsBytesSync(), good);
    });

    test('a half-written one from a killed app is replaced', () async {
      await writeV1();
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
    await writeV1();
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
    expect(extraFiles(), ['ledger.sqlite.backup-v1']);
  });

  test('a backup left by an app killed after the migration is removed',
      () async {
    await writeV1();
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
        expect(extraFiles(), ['ledger.sqlite.lost-v1'], reason: '$visit');
        expect(lost('v1').readAsStringSync(), 'the only copy');
      }
    });

    test('never replaces an earlier one', () async {
      for (final copy in ['first', 'second', 'third']) {
        backup.writeAsStringSync(copy);
        await (await temp.open(audit: false)).closeNow();
        temp.file.deleteSync();
      }
      expect(extraFiles(), [
        'ledger.sqlite.lost-v1',
        'ledger.sqlite.lost-v1-2',
        'ledger.sqlite.lost-v1-3',
      ]);
      expect(lost('v1').readAsStringSync(), 'first');
      expect(lost('v1-2').readAsStringSync(), 'second');
      expect(lost('v1-3').readAsStringSync(), 'third');
    });

    test('is kept if the app dies before the new ledger is complete', () async {
      backup.writeAsStringSync('the only copy');
      temp.file.createSync();
      await (await temp.open(audit: false)).closeNow();
      await (await temp.open(audit: false)).closeNow();
      expect(lost('v1').readAsStringSync(), 'the only copy');
    });

    test('a half-written one is not kept', () async {
      File('${backup.path}.tmp').writeAsStringSync('half');
      await temp.open(audit: false);
      expect(extraFiles(), isEmpty);
    });
  });

  test('meta and file must agree before a migration', () async {
    await writeV1();
    final raw = sqlite3.open(temp.file.path);
    raw.execute('UPDATE meta SET schema_version = 2');
    raw.close();
    var steps = 0;
    await expectLater(
        openNext(onStep: (_) async => steps++),
        throwsA(isA<LedgerVersionMismatch>()
            .having((e) => e.meta, 'meta', 2)
            .having((e) => e.file, 'file', 1)));
    expect(steps, 0);
    expect(extraFiles(), isEmpty);
  });

  test('no migration, no backup: new, current, newer and in-memory ledgers',
      () async {
    // A directory in the way of the backup would make any attempt fail.
    Directory('${backup.path}.tmp').createSync();
    await writeV1();
    await (await temp.open()).closeNow();
    final raw = sqlite3.open(temp.file.path);
    raw.execute('PRAGMA user_version = 3');
    raw.close();
    await expectLater(openNext(), throwsA(isA<LedgerTooNew>()));
    expect(extraFiles(), ['ledger.sqlite.backup-v1.tmp']);

    final memory = sqlite3.openInMemory();
    final old = LedgerDatabase(NativeDatabase.opened(memory,
        closeUnderlyingOnClose: false));
    await old.ensureInitialized(marketMs: ledgerStartMs);
    await old.close();
    final next = _NextLedger(NativeDatabase.opened(memory));
    addTearDown(next.close);
    expect(await next.value('SELECT schema_version FROM meta'), 2);
  });
}
