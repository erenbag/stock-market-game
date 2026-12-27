import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/data/ledger/audit.dart';
import 'package:stockgame/data/ledger/ledger_archive.dart';
import 'package:stockgame/data/ledger/ledger_carry.dart';
import 'package:stockgame/data/ledger/ledger_database.dart';
import 'package:stockgame/data/ledger/progress_store.dart';
import 'package:stockgame/domain/catch_up_result.dart';

import '../../support/ledger_harness.dart';
import '../../support/reset_market.dart';

const _carried = CarriedProgress(
  level: 3,
  lessons: ['al-sat', 'komisyon'],
  popups: ['al-sat'],
  settings: {'level_shown': '2', 'tour_done': '1'},
);

void main() {
  group('the file with the progress', () {
    late Directory dir;
    late ProgressCarry carry;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('ledger_carry_');
      addTearDown(() => dir.deleteSync(recursive: true));
      carry = ProgressCarry(File('${dir.path}/carry.json'));
    });

    test('gives back what was written, until it is cleared', () async {
      expect(await carry.read(), isNull);
      await carry.write(const CarriedProgress(
          level: 1, lessons: [], popups: [], settings: {}));
      await carry.write(_carried);
      final read = (await carry.read())!;
      expect(read.level, 3);
      expect(read.lessons, ['al-sat', 'komisyon']);
      expect(read.popups, ['al-sat']);
      expect(read.settings, {'level_shown': '2', 'tour_done': '1'});
      expect(dir.listSync(), hasLength(1));
      await carry.clear();
      expect(await carry.read(), isNull);
      await carry.clear();
      expect(dir.listSync(), isEmpty);
    });

    test('one that was half written does not count', () async {
      File('${carry.file.path}.tmp').writeAsStringSync('{"level": 3, "less');
      expect(await carry.read(), isNull);
      await carry.write(_carried);
      expect((await carry.read())!.level, 3);
    });

    test('one that makes no sense is a FormatException', () async {
      for (final text in ['', '{"level": 3', '[]', '{"level": "3"}', '{}']) {
        carry.file.writeAsStringSync(text);
        await expectLater(carry.read(), throwsFormatException, reason: text);
      }
      carry.file.writeAsBytesSync([0x7b, 0xff, 0xfe, 0x80]); // not UTF-8
      await expectLater(carry.read(), throwsFormatException);
    });
  });

  group('a new ledger', () {
    test('starts with the titles and lessons at its own time', () async {
      final db = await openMemoryLedger(marketMs: null, audit: false);
      await ProgressStore(db)
          .start(marketMs: 7000, marketMarker: resetMarker, carried: _carried);
      expect(await runAudit(db), isEmpty);
      expect(await db.rows('SELECT * FROM level_events'), [
        {'level': 2, 'attained_ms': 7000},
        {'level': 3, 'attained_ms': 7000},
      ]);
      expect(await db.rows('SELECT * FROM lesson_progress ORDER BY 1'), [
        {'lesson_id': 'al-sat', 'completed_ms': 7000},
        {'lesson_id': 'komisyon', 'completed_ms': 7000},
      ]);
      expect(await db.rows('SELECT * FROM lesson_popups'), [
        {'lesson_id': 'al-sat', 'seen_ms': 7000},
      ]);
      expect(await db.rows('SELECT * FROM settings ORDER BY 1'), [
        {'key': 'level_shown', 'value': '2'},
        {'key': 'market_marker', 'value': resetMarker},
        {'key': 'tour_done', 'value': '1'},
      ]);
      expect(await db.value('SELECT balance_after_kurus FROM cash_ledger'),
          10000000);
    });

    test('has all of it or nothing', () async {
      final db = await openMemoryLedger(marketMs: null, audit: false);
      await db.customStatement('CREATE TRIGGER stop BEFORE INSERT ON '
          "lesson_popups BEGIN SELECT RAISE(ABORT, 'full'); END");
      await expectLater(
          ProgressStore(db).start(marketMs: 7000, carried: _carried),
          throwsSql('full'));
      expect(await db.isInitialized(), isFalse);
      expect(await db.rows('SELECT * FROM level_events'), isEmpty);
    });
  });

  group('what is taken along', () {
    test('not what belongs to the old market', () async {
      final db = await openMemoryLedger(level: 2);
      final store = ProgressStore(db);
      await store.completeLesson('al-sat');
      await store.markPopupSeen('komisyon');
      await store.markLevelShown(2);
      await store.markNewsSeen(900);
      await store.markNewsSeen(900, companyId: 'C1');
      await store.markAway(1000, 10000000, leftMs: 1000);
      await store.markTold([
        const DividendApplied(2000,
            companyId: 'C1',
            qtyHeld: 1,
            amountPerShareKurus: 85,
            amountKurus: 85),
      ]);
      await db.run("INSERT INTO settings VALUES ('guest_warned', '1'), "
          "('market_marker', 'x')");
      final carried = await store.loadCarried();
      expect(carried.level, 2);
      expect(carried.lessons, ['al-sat']);
      expect(carried.popups, ['komisyon']);
      expect(carried.settings, {'level_shown': '2', 'guest_warned': '1'});
    });

    test('a player who has traded needs no tour', () async {
      final db = await openMemoryLedger();
      await seedLedger(db);
      expect((await ProgressStore(db).loadCarried()).settings,
          {'tour_done': '1'});
    });
  });

  test('the log is in the file itself before a healthy ledger is moved',
      () async {
    final temp = TempLedger.create();
    final db = await temp.open();
    await db.ensureInitialized(marketMs: ledgerStartMs);
    await seedLedger(db);
    final wal = File('${temp.file.path}-wal');
    expect(wal.lengthSync(), greaterThan(0));
    await db.emptyLog();
    expect(wal.lengthSync(), 0);
    // The file alone, as if the app had died here.
    final copy = temp.file.copySync('${temp.file.path}-copy');
    final alone = await LedgerDatabase.open(copy);
    expect(await alone.value('SELECT COUNT(*) FROM trades'), 3);
    await alone.close();
  });

  test('a log that something else still reads is not in the file', () async {
    final temp = TempLedger.create();
    final db = await temp.open();
    await db.ensureInitialized(marketMs: ledgerStartMs);
    final other = await LedgerDatabase.open(temp.file);
    await other.customStatement('BEGIN');
    await other.value('SELECT COUNT(*) FROM trades');
    await seedLedger(db);
    await db.customStatement('PRAGMA busy_timeout = 10');
    await expectLater(db.emptyLog(), throwsA(anything));
    await other.customStatement('ROLLBACK');
    await other.close();
    await db.emptyLog();
  });

  test('a healthy ledger with a log is not moved, a damaged one is', () async {
    final temp = TempLedger.create();
    temp.file.writeAsStringSync('main');
    final wal = File('${temp.file.path}-wal')..writeAsStringSync('wal');
    for (final reason in [ArchiveReason.market, ArchiveReason.replaced]) {
      await expectLater(archiveLedger(temp.file, reason), throwsStateError);
    }
    expect(temp.file.parent.listSync(), hasLength(2));
    wal.writeAsStringSync('');
    await archiveLedger(temp.file, ArchiveReason.market);
    expect(temp.file.existsSync(), isFalse);
  });
}
