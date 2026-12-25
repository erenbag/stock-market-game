import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:stockgame/data/ledger/audit.dart';
import 'package:stockgame/data/ledger/ledger_database.dart';

import '../../support/ledger_harness.dart';

/// Each test breaks the seeded ledger in one way. Triggers and checks that
/// would stop the damage are switched off first; a bug or a damaged file does
/// not have to go through them.
void main() {
  late LedgerDatabase db;

  setUp(() async {
    db = await openMemoryLedger(audit: false);
    await seedLedger(db);
  });

  Future<void> finds(List<String> codes, String corruption) async {
    expect(await runAudit(db), isEmpty, reason: 'before the damage');
    await db.run(corruption);
    expect(await runAudit(db), codes);
  }

  /// A stock trade after the seed with its cash rows; [balance] is the balance
  /// after both.
  String trade(int id, String side, String stock, int qty, int price,
      {required int commission, required int balance, String? clientId}) {
    final gross = qty * price;
    final amount = side == 'buy' ? -gross : gross;
    return '''
INSERT INTO trades (id, client_order_id, time_ms, instrument_kind, instrument_id, side, qty, price_kurus, gross_kurus, commission_kurus, source)
  VALUES ($id, '${clientId ?? 'user-$id'}', 6000, 'stock', '$stock', '$side', $qty, $price, $gross, $commission, 'user');
INSERT INTO cash_ledger (time_ms, kind, amount_kurus, balance_after_kurus, trade_id)
  VALUES (6000, '$side', $amount, ${balance + commission}, $id), (6000, 'commission', -$commission, $balance, $id);''';
  }

  /// Adds 1 kurus to the amount of ledger row [id] and to every balance from
  /// there on, so that the running balance still adds up.
  String shiftAmount(int id) => '''
DROP TRIGGER cash_ledger_no_update;
UPDATE cash_ledger SET amount_kurus = amount_kurus + 1 WHERE id = $id;
UPDATE cash_ledger SET balance_after_kurus = balance_after_kurus + 1 WHERE id >= $id''';

  String moveTime(int id, int timeMs) => '''
DROP TRIGGER cash_ledger_no_update;
UPDATE cash_ledger SET time_ms = $timeMs WHERE id = $id''';

  test('a healthy ledger has no findings', () async {
    expect(await runAudit(db), isEmpty);
  });

  test('a ledger without its starting state fails A-10, A-11 and A-14', () async {
    final empty = await openMemoryLedger(marketMs: null);
    expect(await runAudit(empty), ['A-10', 'A-11', 'A-14']);
  });

  test('A-1 balance differs from the sum of the amounts', () async {
    await finds(['A-1'], '''
DROP TRIGGER cash_ledger_no_update;
UPDATE cash_ledger SET balance_after_kurus = 9964043 WHERE id = 8''');
  });

  test('A-2 cash was negative for a moment', () async {
    await finds(['A-2'], '''
PRAGMA ignore_check_constraints = ON;
${trade(4, 'buy', 'C2', 1, 20000000, commission: 20000, balance: -10055958)}
${trade(5, 'sell', 'C2', 1, 20000000, commission: 20000, balance: 9924042)}
INSERT INTO positions VALUES ('C2', 'stock', 0, 0)''');
  });

  group('A-3 positions and trades disagree (A-13 sees it too)', () {
    test('quantity', () async {
      await finds(['A-3', 'A-13'],
          "UPDATE positions SET qty = 7 WHERE instrument_id = 'C1'");
    });
    test('missing position', () async {
      await finds(['A-3', 'A-13'],
          "DELETE FROM positions WHERE instrument_id = 'C1'");
    });
    test('position without trades', () async {
      await finds(
          ['A-3', 'A-13'], "INSERT INTO positions VALUES ('C2', 'stock', 1, 0)");
    });
  });

  test('A-4 more was sold than was held at that moment', () async {
    await finds(['A-4', 'A-13'], '''
${trade(4, 'sell', 'C2', 5, 1000, commission: 5, balance: 9969037)}
${trade(5, 'buy', 'C2', 5, 1000, commission: 5, balance: 9964032)}
INSERT INTO positions VALUES ('C2', 'stock', 0, 0)''');
  });

  group('A-5 a trade without its cash rows', () {
    test('none', () async {
      await finds(['A-5'], '''
INSERT INTO trades (client_order_id, time_ms, instrument_kind, instrument_id, side, qty, price_kurus, gross_kurus, commission_kurus, source)
  VALUES ('user-4', 6000, 'stock', 'C2', 'buy', 1, 1000, 1000, 1, 'user');
INSERT INTO positions VALUES ('C2', 'stock', 1, 1001)''');
    });
    test('no commission row', () async {
      await finds(['A-5'], '''
INSERT INTO trades (id, client_order_id, time_ms, instrument_kind, instrument_id, side, qty, price_kurus, gross_kurus, commission_kurus, source)
  VALUES (4, 'user-4', 6000, 'stock', 'C2', 'buy', 1, 1000, 1000, 1, 'user');
INSERT INTO cash_ledger (time_ms, kind, amount_kurus, balance_after_kurus, trade_id)
  VALUES (6000, 'buy', -1000, 9963042, 4);
INSERT INTO positions VALUES ('C2', 'stock', 1, 1001)''');
    });
  });

  group('A-5 a cash row that differs from its trade', () {
    for (final (kind, id) in [('buy', 2), ('commission', 3), ('sell', 7)]) {
      test('$kind amount', () => finds(['A-5'], shiftAmount(id)));
    }
    test('sell time', () => finds(['A-5'], moveTime(7, 4999)));
    test('commission time', () => finds(['A-5'], moveTime(8, 5001)));
  });

  test('A-6 a ledger row refers to a deleted payout', () async {
    await finds(['A-6'], '''
PRAGMA foreign_keys = OFF;
DROP TRIGGER dividend_payouts_no_delete;
DELETE FROM dividend_payouts WHERE id = 1''');
  });

  test('A-7 the same order was applied twice', () async {
    // The UNIQUE constraint can only be removed by rebuilding the table.
    await finds(['A-7'], '''
PRAGMA foreign_keys = OFF;
CREATE TABLE trades_copy AS SELECT * FROM trades;
DROP TABLE trades;
CREATE TABLE trades AS SELECT * FROM trades_copy;
DROP TABLE trades_copy;
CREATE UNIQUE INDEX trades_id ON trades(id);
${trade(4, 'buy', 'C2', 1, 1000, commission: 1, balance: 9963041, clientId: 'user-1')}
INSERT INTO positions VALUES ('C2', 'stock', 1, 1001)''');
  });

  group('A-8', () {
    test('paid dividend without a ledger row', () async {
      await finds(['A-8'],
          "INSERT INTO dividend_payouts VALUES (3, 'C1', 6000, 'paid', 6, 5, 30)");
    });
    test('dividend row with another amount than its payout',
        () => finds(['A-8'], shiftAmount(6)));
    test('dividend row at another time than its payout',
        () => finds(['A-8'], moveTime(6, 4001)));

    String reversal(int id, int amount, int balance) => '''
DROP TRIGGER cash_ledger_reversal;
INSERT INTO cash_ledger (time_ms, kind, amount_kurus, balance_after_kurus, reverses_id)
  VALUES (6000, 'reversal', $amount, $balance, $id)''';
    test('an exact reversal of a dividend is fine',
        () => finds([], reversal(6, -250, 9963792)));
    test('reversal with another amount',
        () => finds(['A-8'], reversal(6, -249, 9963793)));
    test('reversal of a row that is not a dividend',
        () => finds(['A-8'], reversal(8, 16, 9964058)));
    group('payout for a quantity that was not held before the ex time:', () {
      test('one share too many', () => finds(['A-8'], '''
DROP TRIGGER dividend_payouts_no_update;
UPDATE dividend_payouts SET qty_held = 11 WHERE id = 2'''));
      // Trade 1 bought at 2000 and trade 3 sold 4 of 10 at 5000.
      for (final (exMs, qty, codes) in [
        (2000, 10, ['A-8']), // bought at the ex time: too late
        (2000, 0, <String>[]),
        (2001, 10, <String>[]),
        (5000, 10, <String>[]), // sold at the ex time: still entitled
        (5000, 6, ['A-8']),
        (5001, 6, <String>[]),
      ]) {
        test('$qty shares at $exMs', () => finds(codes, '''
INSERT INTO dividend_payouts VALUES (3, 'C1', $exMs, 'skipped', $qty, 0, 0)'''));
      }
      test('a company that was never held', () => finds(['A-8'], '''
INSERT INTO dividend_payouts VALUES (3, 'C2', 6000, 'skipped', 1, 0, 0)'''));
    });
    test('triggered stop order without a trade', () async {
      await finds(['A-8'],
          "UPDATE stop_orders SET status = 'triggered', closed_ms = 6000 WHERE id = 2");
    });
    test('filled fund order without a trade', () async {
      await finds(['A-8'],
          "UPDATE fund_orders SET status = 'filled', closed_ms = 6000 WHERE id = 2");
    });
    for (final change in [
      'closed_ms = 5001',
      "instrument_id = 'C2'",
      'qty = 3',
      'trigger_price_kurus = 3989',
      'created_ms = 5000',
    ]) {
      test('stop order that does not match its trade: $change', () async {
        await finds(['A-8'], '''
DROP TRIGGER stop_orders_transition;
UPDATE stop_orders SET $change WHERE id = 1''');
      });
    }
    for (final change in [
      'closed_ms = 3001',
      "fund_id = 'F2'",
      'amount_kurus = 10001',
      'created_ms = 3000',
    ]) {
      test('fund order that does not match its trade: $change', () async {
        await finds(['A-8'], '''
DROP TRIGGER fund_orders_transition;
UPDATE fund_orders SET $change WHERE id = 1''');
      });
    }
  });

  test('A-9 market time went backwards', () async {
    await finds(['A-9'], '''
DROP TRIGGER cash_ledger_monotonic;
INSERT INTO dividend_payouts VALUES (3, 'C1', 4999, 'paid', 10, 1, 10);
INSERT INTO cash_ledger (time_ms, kind, amount_kurus, balance_after_kurus, dividend_id)
  VALUES (4999, 'dividend', 10, 9964052, 3)''');
  });

  group('A-10', () {
    test('starting cash differs from the first row', () async {
      await finds(['A-10'], 'UPDATE meta SET starting_cash_kurus = 9999999');
    });
    test('no meta row', () async {
      await finds(['A-10'], 'DELETE FROM meta');
    });
  });

  group('A-11', () {
    test('cursor behind the ledger', () async {
      await finds(['A-11'], '''
DROP TRIGGER market_cursor_monotonic;
UPDATE market_cursor SET applied_ms = 4999''');
    });
    test('cursor behind a skipped payout', () async {
      await finds(['A-11'],
          "INSERT INTO dividend_payouts VALUES (3, 'C1', 6001, 'skipped', 6, 0, 0)");
    });
    test('cursor at a skipped payout', () async {
      await finds([],
          "INSERT INTO dividend_payouts VALUES (3, 'C1', 6000, 'skipped', 6, 0, 0)");
    });
    test('no cursor', () async {
      await finds(['A-11'], '''
DROP TRIGGER market_cursor_no_delete;
DELETE FROM market_cursor''');
    });
  });

  group('A-12', () {
    // 9 964 042 in cash, 50 050 already reserved.
    String buy(int amount) => 'INSERT INTO fund_orders VALUES '
        "(4, 'fund-order-4', 'F1', 'buy', $amount, NULL, 'pending', 6000, NULL)";

    test('reserved cash may use the whole balance', () async {
      await finds([], buy(9904088)); // + 9904 commission
    });
    test('reserved cash exceeds the balance by 1 kurus', () async {
      await finds(['A-12'], buy(9904089));
      // The commission rate is a parameter.
      expect(await runAudit(db, commissionPpm: 0), isEmpty);
    });
    test('pending sales may use the whole position', () async {
      await finds([], '''
INSERT INTO fund_orders VALUES (4, 'fund-order-4', 'F1', 'sell', NULL, 32333333, 'pending', 6000, NULL)''');
    });
    test('pending sales exceed the position by 1 micro-unit', () async {
      await finds(['A-12'], '''
INSERT INTO fund_orders VALUES (4, 'fund-order-4', 'F1', 'sell', NULL, 32333334, 'pending', 6000, NULL)''');
    });
  });

  group('A-14', () {
    // The cursor is at 6000.
    String reach(int level, int attainedMs) => '''
INSERT INTO level_events VALUES ($level, $attainedMs);
UPDATE progress SET level = $level''';

    test('two levels at the same instant are fine', () async {
      await finds([], '${reach(2, 6000)};${reach(3, 6000)}');
    });
    test('a later level that was reached earlier', () async {
      await finds(['A-14'], '${reach(2, 5000)};${reach(3, 4999)}');
    });
    test('an event without its level', () async {
      await finds(['A-14'], 'INSERT INTO level_events VALUES (2, 6000)');
    });
    test('a level without its event', () async {
      await finds(['A-14'], '''
DROP TRIGGER progress_transition;
UPDATE progress SET level = 2''');
    });
    test('no level at all', () async {
      await finds(['A-14'], '''
DROP TRIGGER progress_no_delete;
DELETE FROM progress''');
    });
    test('a gap in the levels', () async {
      await finds(['A-14'], '''
DROP TRIGGER level_events_in_order;
DROP TRIGGER progress_transition;
INSERT INTO level_events VALUES (3, 6000);
UPDATE progress SET level = 2''');
    });
    test('a level ahead of the cursor',
        () => finds(['A-14'], reach(2, 6001)));
    for (final table in ['lesson_progress', 'lesson_popups']) {
      test('$table at the cursor',
          () => finds([], "INSERT INTO $table VALUES ('komisyon', 6000)"));
      test('$table ahead of the cursor',
          () => finds(['A-14'], "INSERT INTO $table VALUES ('komisyon', 6001)"));
    }
    test('comes after A-13', () async {
      await finds(['A-13', 'A-14'], '''
INSERT INTO level_events VALUES (2, 6000);
UPDATE positions SET cost_basis_kurus = 25284 WHERE instrument_id = 'C1\'''');
    });
  });

  group('an audit that cannot finish', () {
    // The sum in A-1 leaves int64 at row 6; the other audits still run.
    const overflow = '''
DROP TRIGGER cash_ledger_no_update;
UPDATE cash_ledger SET amount_kurus = 9223372036854775807 WHERE id = 6''';

    test('is a finding and does not hide the others', () async {
      await finds(['A-1', 'A-8'], overflow);
    });

    test('is a finding on the background isolate too', () async {
      final file = await TempLedger.create().open(audit: false);
      await file.ensureInitialized(marketMs: ledgerStartMs);
      await seedLedger(file);
      await file.run(overflow);
      expect(await runAudit(file), ['A-1', 'A-8']);
    });

    test('the replay reports a total outside int64', () async {
      await finds(['A-5', 'A-13'], '''
DROP TRIGGER trades_no_update;
UPDATE trades SET commission_kurus = 9223372036854775807 WHERE id = 1''');
    });

    test('an unreadable database is an error, not a finding', () async {
      final temp = TempLedger.create();
      final db = await temp.open(audit: false);
      await db.ensureInitialized(marketMs: ledgerStartMs);
      await seedLedger(db);
      await db.closeNow();

      final raw = sqlite3.open(temp.file.path);
      final page = raw.select("SELECT rootpage FROM sqlite_master "
          "WHERE name = 'trades'").single['rootpage'] as int;
      final size = raw.select('PRAGMA page_size').single.values.single as int;
      raw.close();
      final handle = temp.file.openSync(mode: FileMode.append);
      handle.setPositionSync((page - 1) * size);
      handle.writeFromSync(List.filled(size, 255));
      handle.closeSync();

      final damaged = await temp.open(audit: false);
      await expectLater(runAudit(damaged), throwsSql('malformed'));
    });
  });

  group('A-13 T-29 replay_audit_catches_wrong_cost', () {
    test('cost', () async {
      await finds(['A-13'],
          "UPDATE positions SET cost_basis_kurus = 25284 WHERE instrument_id = 'C1'");
    });
    test('kind', () async {
      await finds(['A-13'],
          "UPDATE positions SET instrument_kind = 'fund' WHERE instrument_id = 'C1'");
    });
    test('an instrument traded as a stock and as a fund', () async {
      await finds(['A-13'], '''
${trade(4, 'buy', 'F1', 1, 1000, commission: 1, balance: 9963041)}
UPDATE positions SET qty = 33333334, cost_basis_kurus = 11011 WHERE instrument_id = 'F1\'''');
    });
    test('a mixed instrument whose row has the kind of the last trade',
        () async {
      await finds(['A-13'], '''
${trade(4, 'buy', 'F1', 1, 1000, commission: 1, balance: 9963041)}
UPDATE positions SET instrument_kind = 'stock', qty = 33333334, cost_basis_kurus = 11011 WHERE instrument_id = 'F1\'''');
    });
    test('a sold-out instrument without a row', () async {
      await finds(['A-13'], '''
${trade(4, 'buy', 'C2', 5, 1000, commission: 5, balance: 9959037)}
${trade(5, 'sell', 'C2', 5, 1000, commission: 5, balance: 9964032)}''');
    });
    test('an empty row without trades is fine', () async {
      await finds([], "INSERT INTO positions VALUES ('C2', 'stock', 0, 0)");
    });
    test('cost left on an empty row without trades', () async {
      await finds(['A-13'], '''
PRAGMA ignore_check_constraints = ON;
INSERT INTO positions VALUES ('C2', 'stock', 0, 1)''');
    });
  });
}
