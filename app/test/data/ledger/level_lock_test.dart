import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/domain/catch_up_result.dart';

import '../../support/hand_snapshot.dart';
import '../../support/ledger_harness.dart';
import '../../support/trading_app.dart' show fundMarket;
import '../../support/trading_desk.dart';

/// C1 at 42.10 from [noon], one hour.
final _stocks = handSnapshot(windows: [
  ticksFrom(noon, {'C1': List.filled(360, 4210)}),
]);

void main() {
  group('stop-loss', () {
    test('level 1 cannot place one, level 2 can', () async {
      final desk = await TradingDesk.inMemory(_stocks, level: 1);
      await desk.buy(10);
      expect(await desk.stop(10, 4000), rejectedWith(TradeError.levelLocked));
      expect(await desk.orders('stop_orders'), isEmpty);
      await raiseLevel(desk.db, 2);
      expect(await desk.stop(10, 4000), isA<StopPlaced>());
    });

    test('the lock is the first check after the common ones', () async {
      final desk = await TradingDesk.inMemory(_stocks, level: 1);
      await desk.buy(10);
      expect(await desk.stop(0, 0), rejectedWith(TradeError.levelLocked));
      expect(await desk.stop(1, 4000, company: 'C9'),
          rejectedWith(TradeError.levelLocked));
      await desk.catchUp(noon + 20000);
      expect(await desk.stop(1, 4000, at: noon + 10000),
          rejectedWith(TradeError.clockBehind));
      expect(await desk.stop(1, 4000, at: noon + 3600000),
          rejectedWith(TradeError.noPrice));
    });

    // Its stop order 2 sells 6 C1 at 35.00; the cursor is at 6000.
    Future<TradingDesk> fromV1(List<int> prices) async {
      final temp = TempLedger.create();
      File('test/fixtures/ledger_v1.sqlite').copySync(temp.file.path);
      final db = await temp.open();
      expect(await db.value('SELECT level FROM progress'), 1);
      return TradingDesk(
          db, handSnapshot(windows: [ticksFrom(0, {'C1': prices})]));
    }

    test('one from the previous version still sells at level 1', () async {
      final desk = await fromV1([4000, 3490]);
      final result = await desk.catchUp(10000);
      expect(result.events.single, isA<StopSold>());
      expect((await desk.orders('stop_orders')).last, ('triggered', 10000));
      // 9 964 042 + 6 x 34.90 = 209.40, commission 0.21
      expect(await desk.cash(), 9984961);
    });

    test('and can be cancelled, but not replaced', () async {
      final desk = await fromV1([4000, 4000]);
      expect(await desk.cancelStop(2, at: 10000), isA<OrderCancelled>());
      expect((await desk.orders('stop_orders')).last, ('cancelled', 10000));
      expect(await desk.stop(6, 3500, at: 10000),
          rejectedWith(TradeError.levelLocked));
    });
  });

  group('sector fund', () {
    MarketSnapshot market() => fundMarket();

    test('level 1 cannot buy one, but the other funds', () async {
      final desk = await TradingDesk.inMemory(market(), level: 1);
      expect(await desk.buyFund(10000, fund: 'TKFN'),
          rejectedWith(TradeError.levelLocked));
      expect(await desk.buyFund(0, fund: 'TKFN'),
          rejectedWith(TradeError.levelLocked));
      expect(await desk.orders('fund_orders'), isEmpty);
      expect(await desk.buyFund(10000, fund: 'KMBR'), isA<OrderQueued>());
      expect(await desk.buyFund(10000, fund: 'DNGE'), isA<OrderQueued>());
      await raiseLevel(desk.db, 2);
      expect(await desk.buyFund(10000, fund: 'TKFN'), isA<OrderQueued>());
    });

    test('a pending buy is filled and what is held can be sold', () async {
      final desk = await TradingDesk.inMemory(market(), level: 1);
      // As the previous version of the app wrote it.
      await desk.db.run("INSERT INTO fund_orders VALUES "
          "(1, 'old', 'TKFN', 'buy', 10000, NULL, 'pending', $noon, NULL)");
      // 100.00 TL at a NAV of 9.9999.
      expect([for (final e in (await desk.catchUp(nav1)).events)
          describeApplied(e)], ['32400 fund 1 filled: buy 10000100 for 10000']);
      expect(await desk.sellFund(10000100, fund: 'TKFN', at: nav1),
          isA<OrderQueued>());
      expect(await desk.cancelFund(2, at: nav1), isA<OrderCancelled>());
    });

    test('a fund that is not in the universe is not locked', () async {
      final desk = await TradingDesk.inMemory(
          handSnapshot(windows: [
            ticksFrom(noon, const {
              'C1': [4210]
            })
          ], navs: const {
            'F1': [(noon - 1, 30000)]
          }),
          level: 1);
      expect(await desk.buyFund(10000), isA<OrderQueued>());
    });
  });
}
