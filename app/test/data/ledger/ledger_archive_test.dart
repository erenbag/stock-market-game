import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:stockgame/data/ledger/ledger_archive.dart';
import 'package:stockgame/data/ledger/ledger_database.dart';

import '../../support/ledger_harness.dart';

/// Everything below [dir]: relative path and content.
Map<String, String> _tree(Directory dir) => {
      for (final entry in dir.listSync(recursive: true))
        if (entry is File)
          p.url.joinAll(p.split(p.relative(entry.path, from: dir.path))):
              entry.readAsStringSync(),
    };

void main() {
  late Directory dir;
  late File ledger;

  File next(String suffix) => File('${ledger.path}$suffix');

  setUp(() {
    dir = Directory.systemTemp.createTempSync('ledger_archive_');
    addTearDown(() => dir.deleteSync(recursive: true));
    ledger = File(p.join(dir.path, 'ledger.sqlite'));
  });

  test('the ledger and the files SQLite keeps beside it move together',
      () async {
    ledger.writeAsStringSync('main');
    next('-wal').writeAsStringSync('wal');
    next('-shm').writeAsStringSync('shm');
    next('-journal').writeAsStringSync('journal');
    next('.backup-v1').writeAsStringSync('backup');
    File(p.join(dir.path, 'manifest.json')).writeAsStringSync('market');
    final folder = await archiveLedger(ledger, ArchiveReason.damaged);
    expect(p.basename(folder.path), 'ledger-damaged-1');
    expect(_tree(dir), {
      'ledger-damaged-1/ledger.sqlite': 'main',
      'ledger-damaged-1/ledger.sqlite-wal': 'wal',
      'ledger-damaged-1/ledger.sqlite-shm': 'shm',
      'ledger-damaged-1/ledger.sqlite-journal': 'journal',
      'ledger.sqlite.backup-v1': 'backup',
      'manifest.json': 'market',
    });
  });

  test('every archive has its own folder, numbered for each reason', () async {
    for (final (reason, folder) in [
      (ArchiveReason.damaged, 'ledger-damaged-1'),
      (ArchiveReason.damaged, 'ledger-damaged-2'),
      (ArchiveReason.market, 'ledger-market-1'),
      (ArchiveReason.replaced, 'ledger-replaced-1'),
      (ArchiveReason.damaged, 'ledger-damaged-3'),
    ]) {
      ledger.writeAsStringSync(folder);
      expect(p.basename((await archiveLedger(ledger, reason)).path), folder);
    }
    expect(_tree(dir), {
      for (final folder in [
        'ledger-damaged-1', 'ledger-damaged-2', 'ledger-damaged-3', //
        'ledger-market-1', 'ledger-replaced-1',
      ])
        '$folder/ledger.sqlite': folder,
    });
  });

  test('ten comes after nine', () async {
    for (final n in [9, 10]) {
      final folder = Directory(p.join(dir.path, 'ledger-damaged-$n'))
        ..createSync();
      File(p.join(folder.path, 'ledger.sqlite')).writeAsStringSync('$n');
    }
    ledger.writeAsStringSync('new');
    final folder = await archiveLedger(ledger, ArchiveReason.damaged);
    expect(p.basename(folder.path), 'ledger-damaged-11');
  });

  test('a move that stopped halfway leaves the ledger and is completed',
      () async {
    ledger.writeAsStringSync('main');
    next('-wal').writeAsStringSync('wal');
    await expectLater(archiveLedger(StuckFile(ledger), ArchiveReason.damaged),
        throwsA(isA<FileSystemException>()));
    expect(_tree(dir), {
      'ledger.sqlite': 'main',
      'ledger-damaged-1/ledger.sqlite-wal': 'wal',
    });
    await archiveLedger(ledger, ArchiveReason.damaged);
    expect(_tree(dir), {
      'ledger-damaged-1/ledger.sqlite': 'main',
      'ledger-damaged-1/ledger.sqlite-wal': 'wal',
    });
  });

  test('a ledger that was used in between does not replace what was moved',
      () async {
    ledger.writeAsStringSync('main');
    next('-wal').writeAsStringSync('old wal');
    await expectLater(archiveLedger(StuckFile(ledger), ArchiveReason.damaged),
        throwsA(isA<FileSystemException>()));
    next('-wal').writeAsStringSync('new wal');
    await archiveLedger(ledger, ArchiveReason.damaged);
    ledger.writeAsStringSync('later');
    await archiveLedger(ledger, ArchiveReason.damaged);
    expect(_tree(dir), {
      'ledger-damaged-1/ledger.sqlite-wal': 'old wal',
      'ledger-damaged-2/ledger.sqlite': 'main',
      'ledger-damaged-2/ledger.sqlite-wal': 'new wal',
      'ledger-damaged-3/ledger.sqlite': 'later',
    });
  });

  test('only a damaged file is damaged', () {
    SqliteException sql(int code) =>
        SqliteException(extendedResultCode: code, message: 'x');
    for (final (Object error, damaged) in [
      (sql(11), true), // SQLITE_CORRUPT
      (sql(779), true), // SQLITE_CORRUPT_INDEX
      (sql(26), true), // SQLITE_NOTADB
      (const LedgerVersionMismatch(meta: 1, file: 2), true),
      (sql(13), false), // SQLITE_FULL
      (sql(10), false), // SQLITE_IOERR
      (sql(19), false), // SQLITE_CONSTRAINT
      (const LedgerTooNew(found: 9, supported: 2), false),
      (const FileSystemException('no space'), false),
      (StateError('bug'), false),
    ]) {
      expect(isLedgerDamaged(error), damaged, reason: '$error');
    }
  });

  test('an error from the background isolate is recognised', () async {
    final temp = TempLedger.create();
    final db = await temp.open(audit: false);
    await db.ensureInitialized(marketMs: ledgerStartMs);
    final page =
        await db.value("SELECT rootpage FROM sqlite_master WHERE name = 'meta'")
            as int;
    await db.closeNow();
    // Past the header: the file opens, reading the table fails.
    temp.file.openSync(mode: FileMode.append)
      ..setPositionSync((page - 1) * 4096)
      ..writeFromSync(List.filled(4096, 65))
      ..closeSync();
    await expectLater(temp.open(audit: false),
        throwsA(predicate<Object>(isLedgerDamaged, 'damaged')));
  });
}
