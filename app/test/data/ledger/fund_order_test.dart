import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/domain/account.dart';

import '../../support/hand_snapshot.dart';
import '../../support/ledger_harness.dart';
import '../../support/trading_desk.dart';

/// Prices at noon and around both NAV times. The NAV before noon is 1.0250.
MarketSnapshot fundMarket({int first = 10250, int second = 10260}) =>
    handSnapshot(windows: [
      ticksFrom(noon, {
        'C1': [4210, 4210, 4210],
      }),
      for (final nav in [nav1, nav2])
        ticksFrom(nav - 20000, {
          'C1': [4210, 4210, 4210, 4210],
        }),
    ], navs: {
      'F1': [(noon - 54000000, 10250), (nav1, first), (nav2, second)],
    });

void main() {
  late TradingDesk desk;

  setUp(() async => desk = await TradingDesk.inMemory(fundMarket()));

  /// 97 560 975 micro-units for 100.00 TL, filled at [nav1].
  Future<void> holdFund() async {
    await desk.buyFund(10000);
    await desk.catchUp(nav1);
  }

  test('a buy reserves cash, then fills at the next NAV', () async {
    final placed = await desk.buyFund(10000, at: noon + 5000, id: 'fund-a');
    final order = (placed as OrderQueued).order;
    expect((order.id, order.clientOrderId, order.fundId, order.side),
        (1, 'fund-a', 'F1', TradeSide.buy));
    expect((order.amountKurus, order.qty, order.createdMs, order.status),
        (10000, null, noon + 5000, FundOrderStatus.pending));

    await desk.catchUp(nav1 - 1);
    var account = await desk.store.load();
    expect((account.cashKurus, account.reservedKurus, account.availableKurus),
        (10000000, 10010, 9989990));
    expect(account.positions, isEmpty);

    final result = await desk.catchUp(nav1);
    expect(result.events.map(describeApplied),
        ['32400 fund 1 filled: buy 97560975 for 10000']);
    account = await desk.store.load();
    expect((account.cashKurus, account.reservedKurus), (9989990, 0));
    expect(account.positions, const [
      Position(
          instrumentId: 'F1',
          kind: InstrumentKind.fund,
          qty: 97560975,
          costBasisKurus: 10010),
    ]);
    expect(await desk.orders('fund_orders'), [('filled', nav1)]);
    expect(
        await desk.db.rows('SELECT client_order_id, time_ms, nav_e4, '
            'price_kurus, commission_kurus, source, fund_order_id FROM trades'),
        [
          {
            'client_order_id': 'fund:1',
            'time_ms': nav1,
            'nav_e4': 10250,
            'price_kurus': null,
            'commission_kurus': 10,
            'source': 'user',
            'fund_order_id': 1,
          }
        ]);
  });

  test('selling every unit', () async {
    await holdFund();
    final placed = await desk.sellFund(97560975, at: nav1);
    expect((placed as OrderQueued).order.qty, 97560975);
    expect((await desk.store.load()).reservedKurus, 0);
    final result = await desk.catchUp(nav2);
    expect(result.events.map(describeApplied),
        ['118800 fund 2 filled: sell 97560975 for 10010']);
    final account = await desk.store.load();
    // 9 989 990 + 10 010 - 10
    expect(account.cashKurus, 9999990);
    expect(account.positions, isEmpty);
  });

  test('T-24 fund_order_fills_at_next_nav', () async {
    await desk.buyFund(10000, at: nav1 - 1000);
    await desk.buyFund(10000, at: nav1);
    expect(await desk.orders('fund_orders'),
        [('filled', nav1), ('pending', null)]);
    expect(await desk.cancelFund(1, at: nav1),
        rejectedWith(TradeError.alreadyClosed));
    await desk.catchUp(nav2);
    expect(await desk.orders('fund_orders'),
        [('filled', nav1), ('filled', nav2)]);
    expect(await desk.db.rows('SELECT nav_e4 FROM trades ORDER BY id'), [
      {'nav_e4': 10250},
      {'nav_e4': 10260},
    ]);
  });

  group('T-08 oversell_rejected: units in a pending sale', () {
    test('cannot be sold twice', () async {
      await holdFund();
      expect(await desk.sellFund(97560976, at: nav1),
          rejectedWith(TradeError.insufficientQty));
      await desk.sellFund(97000000, at: nav1);
      expect(await desk.sellFund(560976, at: nav1),
          rejectedWith(TradeError.insufficientQty));
      expect(await desk.sellFund(560975, at: nav1), isA<OrderQueued>());
      // Cancelled, they are free again.
      await desk.cancelFund(2, at: nav1);
      expect(await desk.sellFund(97000000, at: nav1), isA<OrderQueued>());
    });

    test('nothing held, or only a pending buy', () async {
      expect(await desk.sellFund(1),
          rejectedWith(TradeError.insufficientQty));
      await desk.buyFund(10000);
      expect(await desk.sellFund(1),
          rejectedWith(TradeError.insufficientQty));
    });
  });

  test('pending buys and stock buys share the cash', () async {
    // 9 990 010 + 9 990 is everything.
    expect(await desk.buyFund(9990011),
        rejectedWith(TradeError.insufficientCash));
    expect(await desk.buyFund(9000000), isA<OrderQueued>());
    // 1 000 000 - 9 000 = 991 000 is left; 990 011 + 990 is one too much.
    expect(await desk.buyFund(990011),
        rejectedWith(TradeError.insufficientCash));
    expect(await desk.buyFund(990010), isA<OrderQueued>());
    expect((await desk.store.load()).availableKurus, 0);
    expect(await desk.buy(1), rejectedWith(TradeError.insufficientCash));
  });

  test('a buy for all the cash is filled and leaves 0', () async {
    // 9 990 010 + 9 990 is everything.
    expect(await desk.buyFund(9990010), isA<OrderQueued>());
    final result = await desk.catchUp(nav1);
    expect(result.events.map(describeApplied),
        ['32400 fund 1 filled: buy 97463512195 for 9990010']);
    expect(await desk.orders('fund_orders'), [('filled', nav1)]);
    expect(await desk.cash(), 0);
  });

  test('zero and negative amounts or units are invalidQty', () async {
    for (final n in [0, -1]) {
      expect(await desk.buyFund(n), rejectedWith(TradeError.invalidQty));
      expect(await desk.sellFund(n), rejectedWith(TradeError.invalidQty));
    }
    expect(await desk.orders('fund_orders'), isEmpty);
  });

  test('the wrong number for the side is a programming error', () async {
    Future<OrderResult> place(TradeSide side, {int? amount, int? units}) =>
        desk.store.placeFundOrder(
            clientOrderId: 'x',
            fundId: 'F1',
            side: side,
            amountKurus: amount,
            units: units,
            snapshot: desk.market,
            nowMs: noon);
    for (final wrong in [
      () => place(TradeSide.buy),
      () => place(TradeSide.buy, units: 5),
      () => place(TradeSide.buy, amount: 5, units: 5),
      () => place(TradeSide.sell),
      () => place(TradeSide.sell, amount: 5),
      () => place(TradeSide.sell, amount: 5, units: 5),
    ]) {
      await expectLater(wrong(), throwsArgumentError);
    }
  });

  test('amountTooSmall at the last known NAV', () async {
    // A NAV of 2 000 000.0000 TL: 1 micro-unit costs 200 kurus.
    desk.market = handSnapshot(windows: [
      ticksFrom(noon, {
        'C1': [4210],
      }),
    ], navs: {
      'F1': [(noon - 1000, 20000000000), (nav1, 1)],
    });
    expect(await desk.buyFund(199), rejectedWith(TradeError.amountTooSmall));
    expect(await desk.buyFund(200), isA<OrderQueued>());

    // At 1.0250, 4 878 micro-units are worth 0.499995 kurus.
    await desk.cancelFund(1);
    desk.market = fundMarket();
    await holdFund();
    expect(await desk.sellFund(4878, at: nav1),
        rejectedWith(TradeError.amountTooSmall));
    expect(await desk.sellFund(4879, at: nav1), isA<OrderQueued>());
  });

  test('a fund without a usable NAV is noPrice', () async {
    expect(await desk.buyFund(10000, fund: 'F9'),
        rejectedWith(TradeError.noPrice));
    desk.market = handSnapshot(windows: [
      ticksFrom(noon, {
        'C1': [4210],
      }),
    ], navs: {
      'F1': [(noon, 0)],
      'F2': [(noon + 1, 10250)],
    });
    expect(await desk.buyFund(10000), rejectedWith(TradeError.noPrice));
    expect(await desk.buyFund(10000, fund: 'F2'),
        rejectedWith(TradeError.noPrice));
  });

  test('a repeated id returns the order that is there', () async {
    await desk.buyFund(10000, id: 'same');
    final before = await desk.everything();
    final again = await desk.sellFund(-1, id: 'same', at: noon + 99999999);
    expect((again as OrderQueued).order.amountKurus, 10000);
    expect(await desk.everything(), before);
    await desk.catchUp(nav1);
    final filled = await desk.buyFund(10000, id: 'same', at: nav1);
    expect((filled as OrderQueued).order.status, FundOrderStatus.filled);
  });

  test('cancelling releases the cash', () async {
    await desk.buyFund(10000);
    final result = await desk.cancelFund(1, at: noon + 12345);
    expect((result as OrderCancelled).orderId, 1);
    expect(await desk.orders('fund_orders'), [('cancelled', noon + 12345)]);
    expect((await desk.store.load()).availableKurus, 10000000);
    for (final id in [1, 7]) {
      expect(await desk.cancelFund(id, at: noon + 12345),
          rejectedWith(TradeError.alreadyClosed));
    }
    expect((await desk.catchUp(nav1)).events, isEmpty);
  });

  group('an order that cannot be filled is void', () {
    test('no units, no gross, or no usable NAV', () async {
      await holdFund();
      await desk.sellFund(4879, at: nav1); // 0.49999992 kurus at 1.0248
      await desk.buyFund(100, at: nav1);
      desk.market = fundMarket(second: 10248);
      expect((await desk.catchUp(nav2)).events.map(describeApplied), [
        '118800 fund 2 voided',
        '118800 fund 3 filled: buy 975800 for 100',
      ]);

      final other = await TradingDesk.inMemory(fundMarket());
      await other.buyFund(100);
      await other.buyFund(100000);
      other.market = fundMarket(first: 0);
      expect((await other.catchUp(nav1)).events.map(describeApplied),
          ['32400 fund 1 voided', '32400 fund 2 voided']);
      expect(await other.orders('fund_orders'),
          [('void', nav1), ('void', nav1)]);
      expect((await other.store.load()).availableKurus, 10000000);

      final tiny = await TradingDesk.inMemory(fundMarket());
      await tiny.buyFund(100);
      tiny.market = fundMarket(first: 10000000001); // 0.99999 micro-units
      expect((await tiny.catchUp(nav1)).events.map(describeApplied),
          ['32400 fund 1 voided']);
    });

    test('cash or units that are unexpectedly missing', () async {
      final db = await openMemoryLedger(marketMs: noon);
      final broken = TradingDesk(db, fundMarket());
      // The store never writes such orders.
      await db.run("INSERT INTO fund_orders VALUES "
          "(1, 'a', 'F1', 'buy', 9990011, NULL, 'pending', $noon, NULL), "
          "(2, 'b', 'F1', 'sell', NULL, 1000000, 'pending', $noon, NULL)");
      final result = await broken.catchUp(nav1);
      expect(result.events.map(describeApplied),
          ['32400 fund 1 voided', '32400 fund 2 voided']);
      expect(await broken.cash(), 10000000);
    });
  });
}
