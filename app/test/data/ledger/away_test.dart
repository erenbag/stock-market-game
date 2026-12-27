import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/data/ledger/progress_store.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/domain/catch_up_result.dart';

import '../../support/hand_snapshot.dart';
import '../../support/ledger_harness.dart';
import '../../support/trading_desk.dart';

void main() {
  /// C1 is at 42.10 and falls to 39.50 at 12:01:00. It pays 0.85 at 12:00:30
  /// and nothing at 12:00:40.
  final market = handSnapshot(
    windows: [
      ticksFrom(noon, {
        'C1': [for (var i = 0; i < 10 * 360; i++) i < 6 ? 4210 : 3950],
      }),
    ],
    navs: {
      'F1': const [(noon - 54000000, 30000), (nav1, 30000)],
    },
    dividends: [
      dividend(noon + 30000, 85),
      dividend(noon + 40000, 0),
    ],
  );

  Future<List<String>> events(TradingDesk desk, int afterMs, int untilMs) async =>
      [
        for (final e
            in await desk.store.loadEvents(afterMs: afterMs, untilMs: untilMs))
          describeApplied(e),
      ];

  group('events of the ledger', () {
    test('every kind, oldest first, without a dividend of 0', () async {
      final desk = await TradingDesk.inMemory(market);
      await desk.buy(10);
      await desk.stop(10, 4000);
      await desk.buyFund(10000);
      final applied = await desk.catchUp(nav1);
      const expected = [
        '30 C1 pays 10 x 85 = 850',
        '60 stop 1 triggered: 10 at 3950',
        '32400 fund 1 filled: buy 33333333 for 10000',
      ];
      expect(await events(desk, noon, nav1), expected);
      // What the catch-up said, apart from the dividend of 0.
      expect([for (final e in applied.events) describeApplied(e)], [
        expected[0],
        '40 C1 pays 10 x 0 = 0',
        ...expected.skip(1),
      ]);
    });

    test('of a sale: the order and the trade it led to', () async {
      final desk = await TradingDesk.inMemory(market);
      await desk.buy(10);
      await desk.stop(10, 4000);
      await desk.catchUp(noon + 60000);
      final sold = (await desk.store
              .loadEvents(afterMs: noon + 30000, untilMs: noon + 60000))
          .single as StopSold;
      expect(sold.order.triggerPriceKurus, 4000);
      expect(sold.trade.source, TradeSource.stopLoss);
      expect(sold.trade.grossKurus - sold.trade.commissionKurus, 39460);
      expect(await desk.cash(), 9998168); // 9 957 858 + 850 + 39 460
    });

    test('at the first time not, at the last time yes', () async {
      final desk = await TradingDesk.inMemory(market);
      await desk.buy(10);
      await desk.stop(10, 4000);
      await desk.catchUp(noon + 60000);
      const paid = '30 C1 pays 10 x 85 = 850';
      const sold = '60 stop 1 triggered: 10 at 3950';
      expect(await events(desk, noon + 29999, noon + 60000), [paid, sold]);
      expect(await events(desk, noon + 30000, noon + 60000), [sold]);
      expect(await events(desk, noon, noon + 59999), [paid]);
      expect(await events(desk, noon + 60000, noon + 90000), isEmpty);
    });

    test('orders that closed without a trade, but not cancelled ones',
        () async {
      final desk = await TradingDesk.inMemory(market);
      await desk.buy(10);
      await desk.stop(10, 3000);
      await desk.buyFund(10000);
      await desk.cancelStop(1, at: noon + 10000);
      await desk.cancelFund(1, at: noon + 10000);
      await desk.stop(5, 3000, at: noon + 10000);
      await desk.buyFund(20000, at: noon + 10000);
      await desk.db.run("UPDATE stop_orders SET status = 'void', "
          'closed_ms = ${noon + 20000} WHERE id = 2;'
          "UPDATE fund_orders SET status = 'void', "
          'closed_ms = ${noon + 20000} WHERE id = 2');
      // At one time in the order in which the market applies them.
      expect(await events(desk, noon, noon + 20000),
          ['20 fund 2 voided', '20 stop 2 voided']);
    });
  });

  group('the time of leaving', () {
    test('is not there at first', () async {
      final store = ProgressStore(await openMemoryLedger());
      final state = await store.loadStored();
      expect((state.awaySinceMs, state.awayTotalKurus), (null, null));
    });

    test('is stored with the total, for the next start too', () async {
      final temp = TempLedger.create();
      final first = await temp.open();
      await first.ensureInitialized(marketMs: noon);
      await ProgressStore(first).markAway(noon, 9999958);
      await first.closeNow();

      final db = await temp.open();
      expect(
          await db.rows('SELECT * FROM settings ORDER BY "key"'), [
        {'key': 'away_since_ms', 'value': '1798804800000'},
        {'key': 'away_total_kurus', 'value': '9999958'},
      ]);
      final state = (await ProgressStore(db).loadStored()).withNext(null);
      expect((state.awaySinceMs, state.awayTotalKurus), (noon, 9999958));
    });

    test('an unknown total does not leave the old one', () async {
      final store = ProgressStore(await openMemoryLedger());
      await store.markAway(noon, 9999958);
      await store.markAway(noon + 10000, null);
      final state = await store.loadStored();
      expect((state.awaySinceMs, state.awayTotalKurus), (noon + 10000, null));
    });

    test('never moves back', () async {
      final store = ProgressStore(await openMemoryLedger());
      await store.markAway(noon + 10000, 2);
      await store.markAway(noon, 1);
      final state = await store.loadStored();
      expect((state.awaySinceMs, state.awayTotalKurus), (noon + 10000, 2));
    });

    test('what was told goes when the time passes it', () async {
      final db = await openMemoryLedger();
      final store = ProgressStore(db);
      DividendApplied paid(int timeMs) => DividendApplied(timeMs,
          companyId: 'C1',
          qtyHeld: 10,
          amountPerShareKurus: 85,
          amountKurus: 850);
      await store.markAway(noon, 1, leftMs: noon + 30000);
      await store.markTold([paid(noon + 10000)]);
      await store.markTold([paid(noon + 10000), paid(noon + 20000)]);
      var state = (await store.loadStored()).withNext(null);
      expect(state.awayLeftMs, noon + 30000);
      expect(state.awayTold,
          {'1798804810000:dividend:C1', '1798804820000:dividend:C1'});
      await store.markAway(noon + 10000, 2);
      state = await store.loadStored();
      expect(state.awayLeftMs, isNull);
      expect(state.awayTold, {'1798804820000:dividend:C1'});
      await store.markAway(noon + 20000, 2);
      expect((await store.loadStored()).awayTold, isEmpty);
      expect(
          await db.rows("SELECT * FROM settings WHERE \"key\" = 'away_told'"),
          isEmpty);
    });

    test('a broken list of what was told locks nothing', () async {
      final db = await openMemoryLedger();
      final store = ProgressStore(db);
      await db.run("INSERT INTO settings VALUES ('away_told', 'x  :y')");
      expect((await store.loadStored()).awaySinceMs, isNull);
      await store.markAway(noon, 1);
      expect((await store.loadStored()).awayTold, isEmpty);
    });

    test('is written whole or not at all', () async {
      final db = await openMemoryLedger();
      final store = ProgressStore(db);
      await store.markAway(noon, 1);
      await db.customStatement('CREATE TEMP TRIGGER bug '
          'BEFORE INSERT ON main.settings '
          "WHEN NEW.key = 'away_total_kurus' "
          "BEGIN SELECT RAISE(ABORT, 'injected'); END");
      await expectLater(store.markAway(noon + 10000, 2), throwsSql('injected'));
      final state = await store.loadStored();
      expect((state.awaySinceMs, state.awayTotalKurus), (noon, 1));
    });
  });
}
