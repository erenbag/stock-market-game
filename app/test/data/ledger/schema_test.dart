import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show CouldNotRollBackException;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:stockgame/data/ledger/audit.dart';
import 'package:stockgame/data/ledger/ledger_database.dart';
import 'package:stockgame/data/ledger/uuid.dart';

import '../../support/ledger_harness.dart';

/// The n-th ```sql block of a section of docs/veri-modeli.md.
String docSql(String section, int index) {
  final doc =
      File('../docs/veri-modeli.md').readAsStringSync().replaceAll('\r', '');
  final start = doc.indexOf('\n## $section');
  final body = doc.substring(start, doc.indexOf('\n## ', start + 1));
  return RegExp(r'```sql\n(.*?)```', dotAll: true)
      .allMatches(body)
      .elementAt(index)
      .group(1)!;
}

void main() {
  group('connection settings', () {
    Future<List<Object?>> settings(LedgerDatabase db) async => [
          await db.value('PRAGMA journal_mode'),
          await db.value('PRAGMA synchronous'),
          await db.value('PRAGMA foreign_keys'),
          await db.value('PRAGMA recursive_triggers'),
        ];

    test('are applied when the file is created and when it is reopened',
        () async {
      final temp = TempLedger.create();
      final created = await temp.open(audit: false);
      expect(await settings(created), ['wal', 2, 1, 1]);
      await created.closeNow();
      expect(await settings(await temp.open(audit: false)), ['wal', 2, 1, 1]);
    });

    test('are applied to an in-memory executor', () async {
      final db = await openMemoryLedger(marketMs: null);
      expect(await settings(db), ['memory', 2, 1, 1]);
    });

    test('a file that cannot use WAL still opens', () async {
      final temp = TempLedger.create();
      // SQLite refuses WAL when file locking is switched off.
      final uri = temp.file.uri.replace(query: 'nolock=1').toString();
      final db =
          LedgerDatabase(NativeDatabase.opened(sqlite3.open(uri, uri: true)));
      addTearDown(db.close);
      await db.ensureInitialized(marketMs: 1000);
      expect(await settings(db), ['delete', 2, 1, 1]);
      expect(db.journalMode, 'delete');
    });

    test('the journal mode in use is known', () async {
      final db = await TempLedger.create().open(audit: false);
      expect(db.journalMode, 'wal');
    });

    test('a dangling reference is rejected', () async {
      final db = await openMemoryLedger();
      await seedLedger(db);
      // The triggers normally answer first.
      await db.run('DROP TRIGGER dividend_payouts_no_delete');
      await expectLater(db.run('DELETE FROM dividend_payouts WHERE id = 1'),
          throwsSql('FOREIGN KEY constraint failed'));
    });
  });

  group('schema', () {
    test('ledger.drift is the SQL of the data model document', () {
      final drift = File('lib/data/ledger/ledger.drift')
          .readAsStringSync()
          .replaceAll('\r', '');
      final start = drift.indexOf('-- Single row: install identity');
      expect(drift.substring(start), '${docSql('4.', 0)}\n${docSql('4.', 1)}');
    });

    test('the audit SQL is the SQL of the data model document', () {
      final fromDoc = <String, String>{};
      for (final part in docSql('5.', 0).split(RegExp('^-- (?=A-)', multiLine: true))) {
        if (part.isEmpty) continue;
        fromDoc[part.split(' ').first] = part
            .split('\n')
            .skip(1)
            .where((line) => !line.startsWith('--'))
            .join('\n')
            .trim();
      }
      expect(fromDoc, hasLength(13)); // A-13 is not SQL
      expect({for (final e in auditQueries.entries) e.key: '${e.value.trim()};'},
          fromDoc);
    });

    test('the committed v2 dump is the schema of a new database', () async {
      final db = await openMemoryLedger(marketMs: null);
      final live = {
        for (final row in await db.rows('SELECT name, sql FROM sqlite_master '
            "WHERE sql IS NOT NULL AND name NOT LIKE 'sqlite_%'"))
          row['name']: row['sql'],
      };
      final dump = jsonDecode(
          File('drift_schemas/drift_schema_v2.json').readAsStringSync()) as Map;
      final dumped = {
        for (final e in (dump['fixed_sql'] as List).cast<Map>())
          e['name']: ((e['sql'] as List).single as Map)['sql'],
      };
      // SQLite stores the statement without these two parts.
      String squash(Object? sql) => '$sql'
          .replaceAll(RegExp(r'\s+'), ' ')
          .replaceAll(' IF NOT EXISTS', '')
          .replaceAll(RegExp(r';$'), '');
      expect(dumped.map((k, v) => MapEntry(k, squash(v))),
          live.map((k, v) => MapEntry(k, squash(v))));
      expect(live, hasLength(44)); // 13 tables, 3 indexes, 28 triggers
    });

    test('T-28 non_integer_values_rejected', () async {
      final db = await openMemoryLedger();
      for (final bad in ['0.5', "'abc'"]) {
        await expectLater(
            db.run("INSERT INTO positions VALUES ('C1', 'stock', $bad, 0)"),
            throwsSql('cannot store'));
        await expectLater(db.run('UPDATE market_cursor SET applied_ms = $bad'),
            throwsSql('cannot store'));
      }
      expect(
          await db.rows('SELECT name FROM pragma_table_list '
              "WHERE schema = 'main' AND name NOT LIKE 'sqlite_%' "
              'AND NOT strict'),
          isEmpty);
    });
  });

  group('opening a file', () {
    test('T-27 newer_schema_is_not_opened', () async {
      for (final mode in ['delete', 'wal']) {
        final temp = TempLedger.create();
        final raw = sqlite3.open(temp.file.path);
        raw.execute('PRAGMA journal_mode = $mode');
        raw.execute('CREATE TABLE future (x INTEGER)');
        raw.execute('INSERT INTO future VALUES (7)');
        raw.execute('PRAGMA user_version = 3');
        raw.close();
        final before = temp.file.readAsBytesSync();

        await expectLater(
            LedgerDatabase.open(temp.file),
            throwsA(isA<LedgerTooNew>()
                .having((e) => e.found, 'found', 3)
                .having((e) => e.supported, 'supported', 2)));

        expect(temp.file.readAsBytesSync(), before, reason: mode);
      }
    });

    test('a newer database is refused through any executor', () async {
      final raw = sqlite3.openInMemory()..execute('PRAGMA user_version = 3');
      final db = LedgerDatabase(NativeDatabase.opened(raw));
      addTearDown(db.close);
      await expectLater(
          db.ensureInitialized(marketMs: 1000), throwsA(isA<LedgerTooNew>()));
      expect(raw.select('SELECT * FROM sqlite_master'), isEmpty);
    });

    test('meta must carry the version of the file', () async {
      final temp = TempLedger.create();
      final db = await temp.open(audit: false);
      await db.ensureInitialized(marketMs: 1000);
      await db.run('UPDATE meta SET schema_version = 3');
      await db.closeNow();
      await expectLater(
          LedgerDatabase.open(temp.file),
          throwsA(isA<LedgerVersionMismatch>()
              .having((e) => e.meta, 'meta', 3)
              .having((e) => e.file, 'file', 2)));
    });

    test('a file that is not a database is refused and kept', () async {
      final temp = TempLedger.create();
      final garbage = List.filled(4096, 65);
      temp.file.writeAsBytesSync(garbage);
      await expectLater(LedgerDatabase.open(temp.file),
          throwsSql('file is not a database'));
      expect(temp.file.readAsBytesSync(), garbage);
    });

    test('a schema that fails half-way leaves nothing behind', () async {
      final temp = TempLedger.create();
      // An index of the ledger has this name, so creating it fails.
      final raw = sqlite3.open(temp.file.path);
      raw.execute('CREATE TABLE one_row_per_trade_kind (x INTEGER)');
      raw.close();

      await expectLater(LedgerDatabase.open(temp.file),
          throwsSql('one_row_per_trade_kind'));

      final after = sqlite3.open(temp.file.path);
      addTearDown(after.close);
      expect(after.userVersion, 0);
      expect(
          after.select('SELECT name FROM sqlite_master').rows,
          [
            ['one_row_per_trade_kind']
          ]);
      after.execute('DROP TABLE one_row_per_trade_kind');
      expect(await (await temp.open(audit: false)).rows('SELECT * FROM meta'),
          isEmpty);
    });
  });

  group('first run', () {
    test('writes the starting state once', () async {
      final db = await openMemoryLedger(marketMs: 5000);
      final installId = await db.value('SELECT install_id FROM meta');
      await db.ensureInitialized(marketMs: 9000);

      expect(await db.rows('SELECT * FROM meta'), [
        {
          'id': 1,
          'schema_version': 2,
          'install_id': installId,
          'created_ms': 5000,
          'starting_cash_kurus': 10000000,
        }
      ]);
      expect(await db.rows('SELECT * FROM cash_ledger'), [
        {
          'id': 1,
          'time_ms': 5000,
          'kind': 'initial',
          'amount_kurus': 10000000,
          'balance_after_kurus': 10000000,
          'trade_id': null,
          'dividend_id': null,
          'reverses_id': null,
        }
      ]);
      expect(await db.rows('SELECT * FROM market_cursor'), [
        {'id': 1, 'applied_ms': 5000}
      ]);
      expect(await db.rows('SELECT * FROM progress'), [
        {'id': 1, 'level': 1}
      ]);
    });

    test('T-22 first_run_is_atomic', () async {
      final temp = TempLedger.create();
      final db = await temp.open(audit: false);
      // A temporary trigger belongs to this connection only.
      await db.customStatement(
          'CREATE TEMP TRIGGER injected BEFORE INSERT ON main.market_cursor '
          "BEGIN SELECT RAISE(ABORT, 'injected_failure'); END");
      await expectLater(
          db.ensureInitialized(marketMs: 1000), throwsSql('injected_failure'));
      for (final table in ['meta', 'cash_ledger', 'market_cursor', 'progress']) {
        expect(await db.value('SELECT COUNT(*) FROM $table'), 0, reason: table);
      }
      await db.closeNow();

      final reopened = await temp.open();
      await reopened.ensureInitialized(marketMs: 2000);
      expect(
          await reopened
              .rows('SELECT time_ms, kind, amount_kurus FROM cash_ledger'),
          [
            {'time_ms': 2000, 'kind': 'initial', 'amount_kurus': 10000000}
          ]);
      expect(await reopened.value('SELECT applied_ms FROM market_cursor'), 2000);
    });

    test('two calls at once write one starting state', () async {
      final db = await openMemoryLedger(marketMs: null);
      await Future.wait([
        db.ensureInitialized(marketMs: 1000),
        db.ensureInitialized(marketMs: 1000),
      ]);
      expect(await db.value('SELECT COUNT(*) FROM cash_ledger'), 1);
    });

    test('install ids are random version 4 UUIDs', () {
      final format = RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');
      final ids = {for (var i = 0; i < 200; i++) uuidV4()};
      expect(ids, hasLength(200));
      expect(ids, everyElement(matches(format)));
    });
  });

  group('an error for the device log', () {
    test('has the statement but not its values', () async {
      final temp = TempLedger.create();
      final db = await temp.open(); // on a background isolate, like the app
      await db.ensureInitialized(marketMs: 1000);
      Object? error;
      try {
        await db.customStatement(
            'INSERT INTO cash_ledger (time_ms, kind, amount_kurus, '
            "balance_after_kurus) VALUES (?, 'initial', ?, ?)",
            [5000, 777001, 777002]);
      } catch (e) {
        error = e;
      }
      expect('$error', contains('777001'), reason: 'the raw error has them');

      final shown = ledgerErrorForLog(error!);
      expect(
          shown,
          isA<SqliteException>()
              .having((e) => e.extendedResultCode, 'code', 1811)
              .having((e) => e.message, 'message', 'ledger_balance_mismatch')
              .having((e) => e.operation, 'operation', 'executing statement')
              .having((e) => e.causingStatement, 'statement',
                  contains("VALUES (?, 'initial', ?, ?)"))
              .having((e) => e.parametersToStatement, 'parameters', isNull));
      expect('$shown', isNot(contains('77700')));
      expect('$shown', isNot(contains('parameters')));
    });

    test('is found below the error of a failed rollback', () {
      final shown = ledgerErrorForLog(CouldNotRollBackException(
          SqliteException(
              extendedResultCode: 13,
              message: 'disk is full',
              causingStatement: 'UPDATE positions SET qty = ?',
              parametersToStatement: [777001]),
          StackTrace.empty,
          StateError('no transaction')));
      expect('$shown', contains('UPDATE positions SET qty = ?'));
      expect('$shown', isNot(contains('777001')));
    });

    test('is unchanged if it is not from SQLite', () {
      final error = StateError('bug');
      expect(ledgerErrorForLog(error), same(error));
    });
  });

  group('constraints', () {
    late LedgerDatabase db;
    setUp(() async {
      db = await openMemoryLedger();
      await seedLedger(db);
    });

    Future<void> rejects(String code, String sql) =>
        expectLater(db.customStatement(sql), throwsSql(code), reason: sql);

    /// A ledger row after the last one (balance 9 964 042 at time 5000).
    String ledgerRow(String kind, int amount, int balance,
            {int time = 5000, String ref = '', String refValue = ''}) =>
        'INSERT INTO cash_ledger (time_ms, kind, amount_kurus, '
        "balance_after_kurus$ref) VALUES ($time, '$kind', $amount, $balance"
        '$refValue)';

    test('T-11 append_only_tables_reject_update_delete', () async {
      for (final (table, code) in [
        ('cash_ledger', 'ledger_append_only'),
        ('trades', 'trades_append_only'),
        ('dividend_payouts', 'payouts_append_only'),
      ]) {
        final before = await db.rows('SELECT * FROM $table');
        await rejects(code, 'UPDATE $table SET id = id');
        await rejects(code, 'DELETE FROM $table');
        expect(await db.rows('SELECT * FROM $table'), before);
      }
    });

    test('T-11 append_only_tables_reject_replace', () async {
      final before = [
        for (final table in ['cash_ledger', 'trades', 'dividend_payouts'])
          await db.rows('SELECT * FROM $table'),
      ];
      // The replacement continues the running balance, so only the delete
      // trigger is left to stop it.
      await rejects(
          'ledger_append_only',
          'INSERT OR REPLACE INTO cash_ledger (id, time_ms, kind, '
              'amount_kurus, balance_after_kurus) '
              "VALUES (1, 5000, 'initial', 100, 9964142)");
      // One that does not is stopped earlier, by the balance trigger.
      await rejects(
          'ledger_balance_mismatch',
          'INSERT OR REPLACE INTO cash_ledger (id, time_ms, kind, '
              'amount_kurus, balance_after_kurus) '
              "VALUES (1, 5000, 'initial', 100, 100)");
      await rejects(
          'trades_append_only',
          'INSERT OR REPLACE INTO trades (id, client_order_id, time_ms, '
              'instrument_kind, instrument_id, side, qty, price_kurus, '
              'gross_kurus, commission_kurus, source) VALUES '
              "(1, 'user-1', 2000, 'stock', 'C1', 'buy', 1, 1, 1, 0, 'user')");
      await rejects(
          'payouts_append_only',
          'INSERT OR REPLACE INTO dividend_payouts VALUES '
              "(1, 'C1', 4000, 'paid', 10, 99, 990)");
      expect([
        for (final table in ['cash_ledger', 'trades', 'dividend_payouts'])
          await db.rows('SELECT * FROM $table'),
      ], before);
    });

    test('T-12 market time never goes backwards in the ledger', () async {
      await db.run("INSERT INTO dividend_payouts VALUES (3, 'C2', 4999, 'paid', 1, 5, 5)");
      await rejects(
          'ledger_time_backwards',
          ledgerRow('dividend', 5, 9964047,
              time: 4999, ref: ', dividend_id', refValue: ', 3'));
      // Remove the unpaid payout so that the final audit stays clean.
      await db.run('DROP TRIGGER dividend_payouts_no_delete; '
          'DELETE FROM dividend_payouts WHERE id = 3');
    });

    group('T-13 ledger_rows_must_match_source', () {
      test('running balance', () async {
        await rejects('ledger_balance_mismatch',
            ledgerRow('initial', 100, 9964143));
      });

      test('trade amount, side and time', () async {
        // Rolled back at the end: trade 4 has no cash rows of its own.
        await expectLater(db.transaction(() async {
          await db.run('''
INSERT INTO trades (id, client_order_id, time_ms, instrument_kind, instrument_id, side, qty, price_kurus, gross_kurus, commission_kurus, source)
  VALUES (4, 'user-4', 5500, 'stock', 'C2', 'buy', 1, 1000, 1000, 1, 'user')''');
          String row(String kind, int amount, int balance, {int time = 5500}) =>
              ledgerRow(kind, amount, balance,
                  time: time, ref: ', trade_id', refValue: ', 4');
          const code = 'ledger_trade_mismatch';
          await rejects(code, row('buy', -999, 9963043));
          await rejects(code, row('buy', 1000, 9965042));
          await rejects(code, row('sell', 1000, 9965042));
          await rejects(code, row('buy', -1000, 9963042, time: 5501));
          await rejects(code, row('commission', -2, 9964040));
          await db.customStatement(row('buy', -1000, 9963042));
          await db.customStatement(row('commission', -1, 9963041));
          throw const FormatException('rollback');
        }), throwsFormatException);
      });

      test('dividend amount, time and status', () async {
        await expectLater(db.transaction(() async {
          await db.run('''
INSERT INTO dividend_payouts VALUES (3, 'C2', 5500, 'paid', 10, 5, 50);
INSERT INTO dividend_payouts VALUES (4, 'C3', 5500, 'skipped', 10, 0, 0)''');
          String row(int amount, int balance, {int time = 5500, int id = 3}) =>
              ledgerRow('dividend', amount, balance,
                  time: time, ref: ', dividend_id', refValue: ', $id');
          const code = 'ledger_dividend_mismatch';
          await rejects(code, row(51, 9964093));
          await rejects(code, row(50, 9964092, time: 5501));
          await rejects(code, row(50, 9964092, id: 4));
          await db.customStatement(row(50, 9964092));
          throw const FormatException('rollback');
        }), throwsFormatException);
      });

      test('only a dividend row can be reversed, exactly and once', () async {
        String row(int id, int amount, int balance) =>
            ledgerRow('reversal', amount, balance,
                ref: ', reverses_id', refValue: ', $id');
        const code = 'reversal_mismatch';
        await rejects(code, row(1, -10000000, -35958)); // initial
        await rejects(code, row(2, 42100, 10006142)); // buy
        await rejects(code, row(3, 42, 9964084)); // commission
        await rejects(code, row(7, -15960, 9948082)); // sell
        await rejects(code, row(6, -249, 9963793)); // wrong amount
        await db.customStatement(row(6, -250, 9963792));
        await rejects(code, row(9, 250, 9964042)); // reversal
        await rejects('UNIQUE constraint failed: cash_ledger.reverses_id',
            row(6, -250, 9963542));
      });

      test('trade that fills a fund order', () async {
        String fill({
          String id = 'fund:2',
          int time = 6001,
          String fund = 'F1',
          String side = 'buy',
          int qty = 166666666,
          int gross = 50000,
          int order = 2,
        }) =>
            'INSERT INTO trades (client_order_id, time_ms, instrument_kind, '
            'instrument_id, side, qty, nav_e4, gross_kurus, commission_kurus, '
            "source, fund_order_id) VALUES ('$id', $time, 'fund', '$fund', "
            "'$side', $qty, 30000, $gross, 0, 'user', $order)";
        await expectLater(db.transaction(() async {
          const code = 'trade_order_mismatch';
          await rejects(code, fill(id: 'fund:3'));
          await rejects(code, fill(time: 6000));
          await rejects(code, fill(fund: 'F2'));
          await rejects(code, fill(side: 'sell'));
          await rejects(code, fill(gross: 50001));
          await rejects(code, fill(id: 'fund:1', order: 1, gross: 10000));
          await rejects(
              code,
              fill(
                  id: 'fund:3', order: 3, side: 'sell', qty: 999999, gross: 3));
          await db.customStatement(fill());
          await db.customStatement(fill(
              id: 'fund:3', order: 3, side: 'sell', qty: 1000000, gross: 300));
          throw const FormatException('rollback');
        }), throwsFormatException);
      });

      test('trade of a stop order', () async {
        String sell({
          String id = 'stop:2',
          int time = 6001,
          String stock = 'C1',
          int qty = 6,
          int price = 3500,
          int order = 2,
        }) =>
            'INSERT INTO trades (client_order_id, time_ms, instrument_kind, '
            'instrument_id, side, qty, price_kurus, gross_kurus, '
            'commission_kurus, source, stop_order_id) VALUES '
            "('$id', $time, 'stock', '$stock', 'sell', $qty, $price, "
            "${qty * price}, 0, 'stop_loss', $order)";
        await expectLater(db.transaction(() async {
          const code = 'trade_order_mismatch';
          await rejects(code, sell(id: 'stop:3'));
          await rejects(code, sell(time: 6000));
          await rejects(code, sell(stock: 'C2'));
          await rejects(code, sell(qty: 7));
          await rejects(code, sell(price: 3501));
          await rejects(code, sell(id: 'stop:1', order: 1, qty: 4));
          await db.customStatement(sell(qty: 5));
          throw const FormatException('rollback');
        }), throwsFormatException);
      });
    });

    test('T-18 order_transition_rules: stop orders', () async {
      const code = 'stop_order_transition';
      await rejects(code,
          "UPDATE stop_orders SET status = 'cancelled' WHERE id = 1"); // closed
      for (final change in [
        'id = 9',
        "client_order_id = 'x'",
        "instrument_id = 'C2'",
        'qty = 5',
        'trigger_price_kurus = 3400',
        'created_ms = 6001',
      ]) {
        await rejects(code, 'UPDATE stop_orders SET $change WHERE id = 2');
        await rejects(
            code,
            "UPDATE stop_orders SET status = 'cancelled', closed_ms = 7000, "
            '$change WHERE id = 2');
      }
      await rejects('stop_orders_no_delete', 'DELETE FROM stop_orders');
      await rejects(
          'stop_orders_no_delete',
          'INSERT OR REPLACE INTO stop_orders VALUES '
              "(1, 'stop-order-1', 'C1', 4, 4000, 'cancelled', 4600, 5000)");
      await rejects(
          "CHECK constraint failed: (status = 'active') = (closed_ms IS NULL)",
          "UPDATE stop_orders SET status = 'cancelled' WHERE id = 2");
      await db.run("UPDATE stop_orders SET status = 'cancelled', "
          'closed_ms = 7000 WHERE id = 2');
    });

    test('T-18 order_transition_rules: fund orders', () async {
      const code = 'fund_order_transition';
      await rejects(code,
          "UPDATE fund_orders SET status = 'cancelled' WHERE id = 1"); // closed
      for (final (change, id) in [
        ('id = 9', 2),
        ("client_order_id = 'x'", 2),
        ("fund_id = 'F2'", 2),
        ("side = 'sell'", 2),
        ('amount_kurus = 50001', 2),
        ('qty = 1000001', 3),
        ('created_ms = 6001', 2),
      ]) {
        await rejects(code, 'UPDATE fund_orders SET $change WHERE id = $id');
        await rejects(
            code,
            "UPDATE fund_orders SET status = 'cancelled', closed_ms = 7000, "
            '$change WHERE id = $id');
      }
      await rejects('fund_orders_no_delete', 'DELETE FROM fund_orders');
      await rejects(
          'fund_orders_no_delete',
          'INSERT OR REPLACE INTO fund_orders VALUES (1, '
              "'fund-order-1', 'F1', 'buy', 1, NULL, 'cancelled', 2500, 3000)");
      await db.run("UPDATE fund_orders SET status = 'void', closed_ms = 7000 "
          'WHERE id = 2');
    });

    test('T-23 the cursor never moves back and is never removed', () async {
      await rejects('cursor_backwards',
          'UPDATE market_cursor SET applied_ms = 5999');
      await rejects('cursor_no_delete', 'DELETE FROM market_cursor');
      await rejects('cursor_no_delete',
          'INSERT OR REPLACE INTO market_cursor VALUES (1, 7000)');
      await db.run('UPDATE market_cursor SET applied_ms = 6000');
      expect(await db.value('SELECT applied_ms FROM market_cursor'), 6000);
    });

    group('T-34 level_rules', () {
      Future<Object?> level() => db.value('SELECT level FROM progress');

      test('levels are earned one at a time, event first', () async {
        await rejects(
            'level_order', 'INSERT INTO level_events VALUES (3, 6000)');
        await rejects(
            'level_transition', 'UPDATE progress SET level = 2'); // no event
        await db.customStatement('INSERT INTO level_events VALUES (2, 6000)');
        await rejects('level_transition', 'UPDATE progress SET level = 3');
        await rejects('level_transition', 'UPDATE progress SET level = 1');
        await rejects('level_transition', 'UPDATE progress SET id = 2, level = 2');
        await db.customStatement('UPDATE progress SET level = 2');
        await rejects('level_transition', 'UPDATE progress SET level = 1');
        await rejects(
            'level_order', 'INSERT INTO level_events VALUES (2, 6000)');
        await rejects(
            'level_order', 'INSERT INTO level_events VALUES (4, 6000)');
        // Two levels may be reached at the same instant.
        await db.customStatement('INSERT INTO level_events VALUES (3, 6000)');
        await db.customStatement('UPDATE progress SET level = 3');
        expect(await level(), 3);
      });

      test('there is no event for level 1', () async {
        await db.run('DROP TRIGGER level_events_in_order');
        await rejects('CHECK constraint failed: level >= 2',
            'INSERT INTO level_events VALUES (1, 6000)');
      });

      test('progress is never removed or replaced', () async {
        await rejects('progress_no_delete', 'DELETE FROM progress');
        await rejects('progress_no_delete',
            'INSERT OR REPLACE INTO progress VALUES (1, 3)');
        expect(await level(), 1);
      });

      test('events, lessons and pop-ups are append-only', () async {
        await db.run('''
INSERT INTO level_events VALUES (2, 6000);
INSERT INTO lesson_progress VALUES ('komisyon', 6000);
INSERT INTO lesson_popups VALUES ('komisyon', 6000)''');
        for (final (table, column, code, key) in [
          ('level_events', 'attained_ms', 'levels_append_only', '2'),
          ('lesson_progress', 'completed_ms', 'lessons_append_only', "'komisyon'"),
          ('lesson_popups', 'seen_ms', 'popups_append_only', "'komisyon'"),
        ]) {
          await rejects(code, 'UPDATE $table SET $column = 5000');
          await rejects(code, 'DELETE FROM $table');
          await rejects(
              code, 'INSERT OR REPLACE INTO $table VALUES ($key, 5000)');
          expect(await db.value('SELECT $column FROM $table'), 6000);
        }
        // The final audit wants the level that belongs to the event.
        await db.run('UPDATE progress SET level = 2');
      });
    });

    test('T-07 T-08 T-25 negative cash, oversell and a second active stop',
        () async {
      // A payout cannot be negative, so only an initial row gets this far.
      await rejects(
          'balance_after_kurus >= 0', ledgerRow('initial', -9964043, -1));
      await rejects('qty >= 0',
          "UPDATE positions SET qty = qty - 7 WHERE instrument_id = 'C1'");
      await rejects(
          'UNIQUE constraint failed: stop_orders.instrument_id',
          'INSERT INTO stop_orders VALUES '
              "(3, 'stop-order-3', 'C1', 1, 3000, 'active', 6000, NULL)");
    });
  });
}
