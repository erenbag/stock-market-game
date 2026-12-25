import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/domain/account.dart';

import '../../support/hand_snapshot.dart';
import '../../support/trading_desk.dart';

void main() {
  late TradingDesk desk;

  /// C1 opens at 42.10 and falls below 40.00 at 12:00:30.
  final falling = handSnapshot(windows: [
    ticksFrom(noon, {
      'C1': [4210, 4300, 4100, 3950, 3900],
      'C2': [100, 100, 100, 100, 100],
    }),
  ]);

  setUp(() async => desk = await TradingDesk.inMemory(falling));

  group('placing a stop-loss', () {
    test('writes an active order at now and nothing else', () async {
      await desk.buy(10);
      final result = await desk.stop(10, 4000, at: noon + 1234, id: 'stop-a');
      final order = (result as StopPlaced).order;
      expect((order.id, order.clientOrderId, order.instrumentId, order.qty),
          (1, 'stop-a', 'C1', 10));
      expect((order.triggerPriceKurus, order.createdMs, order.closedMs),
          (4000, noon + 1234, null));
      expect(order.status, StopOrderStatus.active);
      expect(await desk.orders('stop_orders'), [('active', null)]);
      expect(await desk.cash(), 9957858);
    });

    test('the trigger must be below the current price', () async {
      await desk.buy(10);
      for (final trigger in [4210, 4211]) {
        expect(await desk.stop(10, trigger),
            rejectedWith(TradeError.triggerNotBelowPrice));
      }
      // One tick later the price is 43.00.
      expect(await desk.stop(10, 4299, at: noon + 10000), isA<StopPlaced>());
    });

    test('no more than the shares that are held', () async {
      expect(await desk.stop(1, 4000),
          rejectedWith(TradeError.insufficientQty));
      await desk.buy(10);
      expect(await desk.stop(11, 4000),
          rejectedWith(TradeError.insufficientQty));
      expect(await desk.stop(10, 4000), isA<StopPlaced>());
    });

    test('quantity and trigger must be positive', () async {
      await desk.buy(10);
      for (final (qty, trigger) in [(0, 4000), (-1, 4000), (10, 0), (10, -5)]) {
        expect(await desk.stop(qty, trigger),
            rejectedWith(TradeError.invalidQty));
      }
      expect(await desk.orders('stop_orders'), isEmpty);
    });

    test('a stock without a price is noPrice', () async {
      expect(await desk.stop(1, 1, company: 'C9'),
          rejectedWith(TradeError.noPrice));
    });

    test('one active order per stock', () async {
      await desk.buy(10);
      await desk.buy(10, company: 'C2');
      await desk.stop(5, 4000);
      expect(await desk.stop(5, 3900), rejectedWith(TradeError.stopExists));
      expect(await desk.stop(5, 90, company: 'C2'), isA<StopPlaced>());
      await desk.cancelStop(1);
      expect(await desk.stop(5, 3900), isA<StopPlaced>());
    });

    test('a repeated id returns the order that is there', () async {
      await desk.buy(10);
      await desk.stop(10, 4000, id: 'same');
      final before = await desk.everything();
      final again = await desk.stop(3, 9999, id: 'same', at: noon + 99999999);
      expect((again as StopPlaced).order.id, 1);
      expect(again.order.triggerPriceKurus, 4000);
      expect(await desk.everything(), before);

      await desk.catchUp(noon + 30000);
      final closed = await desk.stop(10, 4000, id: 'same');
      expect((closed as StopPlaced).order.status, StopOrderStatus.triggered);
    });
  });

  group('cancelling a stop-loss', () {
    test('closes an active order at now', () async {
      await desk.buy(10);
      await desk.stop(10, 4000);
      final result = await desk.cancelStop(1, at: noon + 12345);
      expect((result as OrderCancelled).orderId, 1);
      expect(await desk.orders('stop_orders'), [('cancelled', noon + 12345)]);
      expect((await desk.catchUp(noon + 40000)).events, isEmpty);
      expect((await desk.store.load()).positions.single.qty, 10);
    });

    test('a closed or unknown order is alreadyClosed', () async {
      await desk.buy(10);
      await desk.stop(10, 4000);
      await desk.cancelStop(1);
      for (final id in [1, 7]) {
        expect(await desk.cancelStop(id, at: noon + 10000),
            rejectedWith(TradeError.alreadyClosed));
      }
      expect(await desk.orders('stop_orders'), [('cancelled', noon)]);
    });

    test('an order that has fired meanwhile stays sold', () async {
      await desk.buy(10);
      await desk.stop(10, 4000);
      expect(await desk.cancelStop(1, at: noon + 40000),
          rejectedWith(TradeError.alreadyClosed));
      expect(await desk.orders('stop_orders'), [('triggered', noon + 30000)]);
      expect(await desk.cash(), 9997318);
      expect(await desk.cursor(), noon + 40000);
    });
  });

  test('T-25 full_sale_cancels_stop', () async {
    await desk.buy(10);
    await desk.stop(10, 4000);
    await desk.sell(10, at: noon + 10000);
    expect(await desk.orders('stop_orders'), [('cancelled', noon + 10000)]);
    await desk.buy(10, at: noon + 20000);
    expect((await desk.catchUp(noon + 40000)).events, isEmpty);
    expect((await desk.store.load()).positions.single.qty, 10);
  });

  test('after a partial sale the stop sells what is left', () async {
    await desk.buy(10);
    await desk.stop(10, 4000);
    await desk.sell(7, at: noon + 10000);
    final result = await desk.catchUp(noon + 40000);
    expect(result.events.map(describeApplied),
        ['30 stop 1 triggered: 3 at 3950']);
    expect((await desk.store.load()).positions, isEmpty);
    // 9 957 858 + 30 100 - 30 + 11 850 - 12
    expect(await desk.cash(), 9999766);
  });

  test('shares bought after a partial sale are sold up to its quantity',
      () async {
    await desk.buy(10);
    await desk.stop(10, 4000);
    await desk.sell(7, at: noon + 10000);
    await desk.buy(20, at: noon + 20000);
    final result = await desk.catchUp(noon + 40000);
    expect(result.events.map(describeApplied),
        ['30 stop 1 triggered: 10 at 3950']);
    expect((await desk.store.load()).positions.single.qty, 13);
  });

  test('a stop for part of the holding leaves the rest', () async {
    await desk.buy(10);
    await desk.stop(4, 4000);
    await desk.catchUp(noon + 40000);
    final left = (await desk.store.load()).positions.single;
    // 42 142 x 4 / 10 = 16 856.8 goes out.
    expect((left.qty, left.costBasisKurus), (6, 25285));
  });

  test('an order that finds its shares gone is invalid afterwards', () async {
    // The stop sells before the manual sale is decided.
    await desk.buy(10);
    await desk.stop(10, 4000);
    expect(await desk.sell(10, at: noon + 40000),
        rejectedWith(TradeError.insufficientQty));
    expect(await desk.cash(), 9997318);
  });
}
