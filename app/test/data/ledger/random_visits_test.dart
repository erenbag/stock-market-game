import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/data/ledger/audit.dart';
import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/domain/catch_up_result.dart';
import 'package:stockgame/domain/market_playback.dart';

import '../../support/hand_snapshot.dart';
import '../../support/ledger_harness.dart';
import '../../support/trading_desk.dart';

const _hour = 3600000;
const _day = 86400000;

/// Start of the market day of [noon].
const _start = nav1 - _day;
const _end = _start + 5 * _day;
const _stocks = ['A', 'B', 'C'];
const _funds = ['F1', 'F2'];

/// Five market days of random prices. Days 1, 2 and 5 have ticks; the days
/// between them are known from hourly and daily candles only.
MarketSnapshot _market(Random r) {
  final path = {
    for (final id in _stocks)
      id: () {
        var p = 4000;
        return [
          for (var t = _start; t < _end; t += 10000)
            p = max(500, p + r.nextInt(11) - 5),
        ];
      }(),
  };
  List<int> part(String id, int from, int to) =>
      path[id]!.sublist((from - _start) ~/ 10000, (to - _start) ~/ 10000);
  Map<String, List<Candle>> candles(int from, int size) => {
        for (final id in _stocks)
          id: [
            for (var t = from; t < _end; t += size)
              () {
                final p = part(id, t, t + size);
                return Candle(
                    tMs: t,
                    o: p.first,
                    h: p.reduce(max),
                    l: p.reduce(min),
                    c: p.last);
              }(),
          ],
      };
  return handSnapshot(
    windows: [
      for (final d in [0, 1, 4])
        ticksFrom(_start + d * _day, {
          for (final id in _stocks)
            id: part(id, _start + d * _day, _start + (d + 1) * _day),
        }),
    ],
    c1h: candles(_start + _day, _hour),
    c1d: candles(_start, _day),
    dividends: [
      for (var h = 3; h < 5 * 24; h += 4)
        dividend(_start + h * _hour, r.nextInt(60),
            company: _stocks[r.nextInt(3)]),
    ],
    navs: {
      for (final id in _funds)
        id: [
          for (var t = _start; t < _end; t += _day) (t, 9000 + r.nextInt(3000)),
        ],
    },
  );
}

void main() {
  test('random orders: clean audits, and visits in between change nothing',
      () async {
    final r = Random(20261223);
    final seen = <String, int>{};
    void count(String what) => seen[what] = (seen[what] ?? 0) + 1;

    for (var m = 0; m < 5; m++) {
      final market = _market(r);
      // The same orders go to both; only the first is visited in between.
      final often =
          TradingDesk(await openMemoryLedger(marketMs: _start), market);
      final seldom =
          TradingDesk(await openMemoryLedger(marketMs: _start), market);
      final desks = [often, seldom];

      var now = _start;
      for (var step = 0; now < _end - _day ~/ 4; step++) {
        final why = 'market $m, step $step';
        final before = now;
        now += r.nextInt(40) == 0 ? r.nextInt(_day) : r.nextInt(_hour);
        // Most jumps into the days without ticks go on to the next ticks.
        final inHole = now >= _start + 2 * _day && now < _start + 4 * _day;
        if (inHole && r.nextInt(8) > 0) now = _start + 4 * _day + r.nextInt(_hour);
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

        final account = await often.store.load();
        final stock = _stocks[r.nextInt(3)];
        final fund = _funds[r.nextInt(2)];
        final held = account.position(stock)?.qty ?? 0;
        final units = account.availableUnits(fund);
        final cash = account.availableKurus;
        // One more than possible now and then.
        int some(int most, {int part = 1}) => r.nextInt(8) == 0
            ? most + 1
            : 1 + r.nextInt((most ~/ part).clamp(1, 1 << 32));
        final qty = some(cash ~/ 3000, part: 6);
        final sale = some(held);
        final amount = some(cash, part: 3);
        final sold = some(units);
        final trigger =
            (MarketPlayback(market).priceAt(stock, now) ?? 4000) +
                5 -
                r.nextInt(150);
        final stopId = account.activeStops.isEmpty
            ? 1
            : account.activeStops[r.nextInt(account.activeStops.length)].id;
        final fundOrder = account.pendingFundOrders.isEmpty
            ? 1
            : account.pendingFundOrders.last.id;
        final act = <Future<OrderResult> Function(TradingDesk)>[
          (d) => d.buy(qty, company: stock, at: now),
          (d) => d.buy(qty, company: stock, at: now),
          (d) => d.sell(sale, company: stock, at: now),
          (d) => d.sell(max(1, held), company: stock, at: now),
          (d) => d.stop(sale, trigger, company: stock, at: now),
          (d) => d.stop(max(1, held), trigger, company: stock, at: now),
          (d) => d.buyFund(amount, fund: fund, at: now),
          (d) => d.sellFund(sold, fund: fund, at: now),
          if (r.nextInt(3) == 0) (d) => d.cancelStop(stopId, at: now),
          if (r.nextInt(3) == 0) (d) => d.cancelFund(fundOrder, at: now),
        ];
        final chosen = act[r.nextInt(act.length)];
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
        await d.catchUp(_end);
      }
      expect(await often.cursor(), _end - 10000);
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
