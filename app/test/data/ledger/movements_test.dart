import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/domain/movement.dart';

import '../../support/hand_snapshot.dart';
import '../../support/trading_desk.dart';

String _describe(Movement m) => [
      (m.timeMs - noon) ~/ 1000,
      m.kind.name,
      m.instrumentId,
      m.qty,
      m.price,
      m.cashKurus,
    ].join(' ');

void main() {
  /// C1 is at 42.10 and falls to 39.50 at 12:01:00; ex time of its dividend is
  /// 12:00:30.
  final market = handSnapshot(
    windows: [
      ticksFrom(noon, {
        'C1': [
          for (var i = 0; i < 10 * 360; i++) i < 6 ? 4210 : 3950,
        ],
      }),
    ],
    navs: {
      'F1': const [(noon - 54000000, 30000), (nav1, 30000)],
    },
    dividends: [dividend(noon + 30000, 25), dividend(noon + 40000, 0)],
  );

  Future<List<String>> movements(TradingDesk desk, {int limit = 20}) async =>
      [for (final m in await desk.store.loadMovements(limit)) _describe(m)];

  test('a new ledger has none: the starting cash is not one', () async {
    final desk = await TradingDesk.inMemory(market);
    expect(await movements(desk), isEmpty);
  });

  test('every kind, newest first, with what it did to the cash', () async {
    final desk = await TradingDesk.inMemory(market);
    await desk.buy(10);
    await desk.sell(2, at: noon + 10000);
    await desk.stop(4, 4000, at: noon + 10000);
    await desk.buyFund(10000, at: noon + 10000);
    await desk.catchUp(nav1);
    await desk.sellFund(33333333, at: nav1); // waits: not a movement
    expect(await movements(desk), [
      '32400 fundBuy F1 33333333 30000 -10010',
      '60 stopSale C1 4 3950 15784', // 158.00 - 0.16
      '30 dividend C1 8 25 200', // the dividend of 0 is not one
      '10 stockSale C1 2 4210 8412', // 84.20 - 0.08
      '0 stockBuy C1 10 4210 -42142',
    ]);
  });

  test('a fund sale', () async {
    final later = handSnapshot(
      windows: [
        ticksFrom(noon, {'C1': List.filled(40 * 360, 4210)}),
      ],
      navs: {
        'F1': const [(noon - 54000000, 30000), (nav1, 30000), (nav2, 31000)],
      },
    );
    final desk = await TradingDesk.inMemory(later);
    await desk.buyFund(10000);
    await desk.catchUp(nav1);
    await desk.sellFund(33333333, at: nav1);
    await desk.catchUp(nav2);
    expect(await movements(desk), [
      '118800 fundSale F1 33333333 31000 10323', // 103.33 - 0.10
      '32400 fundBuy F1 33333333 30000 -10010',
    ]);
  });

  test('cancelled orders are not movements', () async {
    final desk = await TradingDesk.inMemory(market);
    await desk.buy(1);
    await desk.stop(1, 4000);
    await desk.cancelStop(1);
    await desk.buyFund(10000);
    await desk.cancelFund(1);
    expect(await movements(desk), ['0 stockBuy C1 1 4210 -4214']);
  });

  test('hasDividend: a paid one, however long ago', () async {
    final desk = await TradingDesk.inMemory(market);
    expect(await desk.store.hasDividend(), isFalse);
    await desk.buy(10);
    expect(await desk.store.hasDividend(), isFalse);
    await desk.catchUp(noon + 30000);
    expect(await desk.store.hasDividend(), isTrue);
    for (var qty = 1; qty <= 20; qty++) {
      await desk.buy(qty, at: noon + 30000);
    }
    expect(await movements(desk), everyElement(contains('stockBuy')));
    expect(await desk.store.hasDividend(), isTrue);
  });

  test('hasDividend: one that rounds to 0 is not paid', () async {
    final desk = await TradingDesk.inMemory(handSnapshot(
      windows: market.windows,
      dividends: [dividend(noon + 30000, 0)],
    ));
    await desk.buy(10);
    await desk.catchUp(noon + 40000);
    expect(await desk.store.hasDividend(), isFalse);
  });

  test('the last 20 of 21; at the same time the later one first', () async {
    final desk = await TradingDesk.inMemory(market);
    for (var qty = 1; qty <= 21; qty++) {
      expect(await desk.buy(qty), isA<OrderDone>());
    }
    final quantities = [
      for (final m in await desk.store.loadMovements()) m.qty,
    ];
    expect(quantities, [
      21, 20, 19, 18, 17, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, //
    ]);
  });
}
