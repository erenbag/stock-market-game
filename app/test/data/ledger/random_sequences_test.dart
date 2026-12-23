import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/data/ledger/audit.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/domain/catch_up_result.dart';

import '../../support/ledger_harness.dart';
import '../../support/random_market.dart';
import '../../support/trading_desk.dart';

/// Where a failure is injected: every write the store can make.
const _writes = [
  'INSERT ON main.trades',
  "INSERT ON main.cash_ledger WHEN NEW.kind = 'commission'",
  "INSERT ON main.cash_ledger WHEN NEW.kind <> 'commission'",
  'INSERT ON main.positions',
  'UPDATE ON main.positions',
  'UPDATE ON main.market_cursor',
  'INSERT ON main.stop_orders',
  'UPDATE ON main.stop_orders',
  'INSERT ON main.fund_orders',
  'UPDATE ON main.fund_orders',
  'INSERT ON main.dividend_payouts',
];

void main() {
  test('T-17 random_operation_sequences_keep_invariants', () async {
    final r = Random(1);
    final seen = <String, int>{};
    void count(String what) => seen[what] = (seen[what] ?? 0) + 1;

    late TradingDesk desk;
    var now = marketEndMs;
    for (var step = 1; step <= 1000; step++) {
      final why = 'step $step';
      if (now >= lastVisitMs) {
        // The market is over; go on with a new one and an empty ledger.
        desk = TradingDesk(
            await openMemoryLedger(marketMs: marketStartMs, level: 3),
            randomMarket(r));
        now = marketStartMs;
      }
      now = nextRandomTime(r, now);
      final at = now;

      // The same call can be repeated, as after an error or a double tap.
      final order = randomOrder(r, desk.market, await desk.store.load(), at,
          id: 'step-$step');
      final Future<Object> Function() operation =
          r.nextInt(5) == 0 ? () => desk.catchUp(at) : () => order(desk);

      final before = await desk.everything();
      Object? result;
      if (r.nextBool()) {
        final write = _writes[r.nextInt(_writes.length)];
        // ROLLBACK is what SQLite itself may do on a full disk: it ends the
        // transaction before drift can.
        final how = r.nextBool() ? 'ABORT' : 'ROLLBACK';
        await desk.db.customStatement('CREATE TEMP TRIGGER injected AFTER '
            "$write BEGIN SELECT RAISE($how, 'injected'); END");
        try {
          result = await operation(); // it does not make this write
        } catch (error) {
          expect('$error', contains('injected'), reason: why);
          count('failed $write');
          count(how);
        }
        await desk.db.customStatement('DROP TRIGGER temp.injected');
        if (result == null) {
          expect(await desk.everything(), before, reason: '$why: $write');
          expect(await runAudit(desk.db), isEmpty, reason: '$why: $write');
        }
      }
      result ??= await operation(); // a failed one now goes through
      count(result is OrderRejected
          ? result.error.name
          : '${result.runtimeType}');
      if (result is CatchUpResult) {
        for (final event in result.events) {
          count('${event.runtimeType}');
        }
      }
      expect(await runAudit(desk.db), isEmpty, reason: why);

      if (r.nextInt(4) == 0) {
        final after = await desk.everything();
        await operation();
        expect(await desk.everything(), after, reason: '$why, repeated');
      }
    }

    // The steps really cover what they are meant to.
    for (final (what, least) in [
      ('OrderDone', 100),
      ('StopPlaced', 20),
      ('OrderQueued', 40),
      ('OrderCancelled', 5),
      ('CatchUpResult', 60),
      ('insufficientQty', 10),
      ('insufficientCash', 3),
      ('$StopSold', 5),
      ('$FundOrderFilled', 3),
      ('$DividendApplied', 5),
      ('ABORT', 40),
      ('ROLLBACK', 40),
      for (final write in _writes) ('failed $write', 2),
    ]) {
      expect(seen[what] ?? 0, greaterThanOrEqualTo(least),
          reason: '$what in $seen');
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
}
