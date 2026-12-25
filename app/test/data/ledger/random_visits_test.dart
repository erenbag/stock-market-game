import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/data/ledger/audit.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/domain/catch_up_result.dart';

import '../../support/ledger_harness.dart';
import '../../support/random_market.dart';
import '../../support/trading_desk.dart';

void main() {
  test('random orders: clean audits, and visits in between change nothing',
      () async {
    final r = Random(20261223);
    final seen = <String, int>{};
    void count(String what) => seen[what] = (seen[what] ?? 0) + 1;

    for (var m = 0; m < 5; m++) {
      final market = randomMarket(r);
      // The same orders go to both; only the first is visited in between.
      final often =
          TradingDesk(
              await openMemoryLedger(marketMs: marketStartMs, level: 3),
              market);
      final seldom =
          TradingDesk(
              await openMemoryLedger(marketMs: marketStartMs, level: 3),
              market);
      final desks = [often, seldom];

      var now = marketStartMs;
      for (var step = 0; now < lastVisitMs; step++) {
        final why = 'market $m, step $step';
        final before = now;
        now = nextRandomTime(r, now);
        final visits = [
          for (var i = r.nextInt(4); i > 0; i--)
            before + r.nextInt(now - before + 1),
        ]..sort();
        for (final at in visits) {
          final result = await often.catchUp(at);
          expect(result.pending, isFalse, reason: why);
          for (final e in result.events) {
            count('${e.runtimeType}');
          }
        }

        final chosen =
            randomOrder(r, market, await often.store.load(), now);
        final results = [for (final d in desks) await chosen(d)];

        String describe(OrderResult o) =>
            o is OrderRejected ? o.error.name : '${o.runtimeType}';
        count(describe(results.first));
        expect(describe(results.last), describe(results.first), reason: why);
        for (final d in desks) {
          expect(await runAudit(d.db), isEmpty, reason: why);
          final after = await d.store.load();
          expect(after.cashKurus, greaterThanOrEqualTo(0), reason: why);
          expect(after.availableKurus, greaterThanOrEqualTo(0), reason: why);
        }
        // Between the windows an order is refused before it catches up.
        if (describe(results.first) != 'noPrice') {
          expect(await seldom.everything(), await often.everything(),
              reason: why);
        }
      }

      for (final d in desks) {
        await d.catchUp(marketEndMs);
      }
      expect(await often.cursor(), marketEndMs - 10000);
      expect(await seldom.everything(), await often.everything());
    }

    // The steps really cover what they are meant to.
    for (final (what, least) in [
      ('OrderDone', 60),
      ('StopPlaced', 15),
      ('OrderQueued', 30),
      ('OrderCancelled', 4),
      ('insufficientQty', 5),
      ('insufficientCash', 2),
      ('noPrice', 2),
      ('$StopSold', 5),
      ('$FundOrderFilled', 5),
      ('$DividendApplied', 10),
    ]) {
      expect(seen[what] ?? 0, greaterThanOrEqualTo(least),
          reason: '$what in $seen');
    }
  });
}
