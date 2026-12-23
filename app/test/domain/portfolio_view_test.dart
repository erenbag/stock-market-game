import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/domain/portfolio_view.dart';

AccountState _account({
  int cash = 10000000,
  List<Position> positions = const [],
  List<FundOrder> fundOrders = const [],
  int starting = 10000000,
}) =>
    AccountState(
      cashKurus: cash,
      positions: positions,
      activeStops: const [],
      pendingFundOrders: fundOrders,
      cursorMs: 0,
      startingCashKurus: starting,
    );

Position _stock(String id, int qty, int cost) => Position(
    instrumentId: id,
    kind: InstrumentKind.stock,
    qty: qty,
    costBasisKurus: cost);

Position _fund(String id, int units, int cost) => Position(
    instrumentId: id,
    kind: InstrumentKind.fund,
    qty: units,
    costBasisKurus: cost);

FundOrder _pending(int id, {int? amount, int? units}) => FundOrder(
    id: id,
    clientOrderId: 'f$id',
    fundId: 'F1',
    side: amount == null ? TradeSide.sell : TradeSide.buy,
    amountKurus: amount,
    qty: units,
    status: FundOrderStatus.pending,
    createdMs: 0);

void main() {
  group('PortfolioView', () {
    test('10 shares bought at 42.10, now at 45.00', () {
      final v = PortfolioView.build(
          _account(cash: 9957858, positions: [_stock('C1', 10, 42142)]),
          {'C1': 4500}, {});
      expect(v.totalKurus, 10002858);
      expect(v.returnBp, 3); // 0.02858 %
      final line = v.lines.single;
      expect(line.valueKurus, 45000);
      expect(line.profitKurus, 2858);
      expect(line.profitBp, 678);
      expect(line.averageCost, 4214); // 42.142
      expect(line.shareBp, 45); // 0.4499 %
      expect(v.cashShareBp, 9955);
      expect(v.stockShareBp, 45);
      expect(v.fundShareBp, 0);
    });

    test('a loss is rounded like a profit', () {
      // Exactly half a basis point, up and down: 1 / 20 000.
      for (final (price, bp) in [(20001, 1), (19999, -1)]) {
        final v = PortfolioView.build(
            _account(
                cash: 0, positions: [_stock('C1', 1, 20000)], starting: 20000),
            {'C1': price}, {});
        expect(v.lines.single.profitBp, bp);
        expect(v.returnBp, bp);
      }
    });

    test('the return is against the cash the ledger started with', () {
      final v = PortfolioView.build(
          _account(cash: 5100000, starting: 5000000), {}, {});
      expect(v.totalKurus, 5100000);
      expect(v.returnBp, 200);
      expect(v.lines, isEmpty);
      expect(v.cashShareBp, 10000);
    });

    test('pending fund orders neither add nor take anything', () {
      // Cash 99 899.90, of it 500.50 set aside; 97.560975 units at 1.0250 are
      // 100.00, of them 90 in a pending sale.
      final v = PortfolioView.build(
          _account(cash: 9989990, positions: [
            _fund('F1', 97560975, 10010)
          ], fundOrders: [
            _pending(1, amount: 50000),
            _pending(2, units: 90000000),
          ]),
          {},
          {'F1': 10250});
      expect(v.totalKurus, 9999990);
      expect(v.reservedKurus, 50050);
      expect(v.lines.single.valueKurus, 10000);
      expect(v.lines.single.profitKurus, -10);
      expect(v.lines.single.profitBp, -10); // -0.0999 %
      expect(v.lines.single.averageCost, 10260); // 1.02602
    });

    test('one unknown price: no total, return or shares, but known rows', () {
      for (final prices in [
        {'C1': 4500},
        {'C1': 4500, 'C2': 0}
      ]) {
        final v = PortfolioView.build(
            _account(positions: [_stock('C1', 10, 42142), _stock('C2', 1, 5)]),
            prices, {});
        expect(v.totalKurus, isNull);
        expect(v.returnBp, isNull);
        expect(v.cashShareBp, isNull);
        expect(v.stockShareBp, isNull);
        expect(v.fundShareBp, isNull);
        expect(v.lines.first.valueKurus, 45000);
        expect(v.lines.first.shareBp, isNull);
        expect(v.lines.last.valueKurus, isNull);
        expect(v.lines.last.profitKurus, isNull);
        expect(v.lines.last.profitBp, isNull);
        expect(v.lines.last.averageCost, 5);
      }
    });

    test('stocks come before funds', () {
      final v = PortfolioView.build(
          _account(positions: [
            _fund('A', 1000000, 1),
            _stock('B', 1, 1),
            _fund('C', 1000000, 1),
            _stock('D', 1, 1),
          ]),
          {'B': 1, 'D': 1},
          {'A': 1, 'C': 1});
      expect([for (final l in v.lines) l.position.instrumentId],
          ['B', 'D', 'A', 'C']);
    });

    test('what cost nothing has a profit without a percentage', () {
      final v = PortfolioView.build(
          _account(positions: [_fund('F1', 1000000, 0)]), {}, {'F1': 10000});
      expect(v.lines.single.profitKurus, 100);
      expect(v.lines.single.profitBp, isNull);
      expect(v.lines.single.averageCost, 0);
    });

    test('a value beyond int64 is unknown, not a crash', () {
      final v = PortfolioView.build(
          _account(positions: [_stock('C1', 1 << 40, 1)]),
          {'C1': 1 << 40}, {});
      expect(v.lines.single.valueKurus, isNull);
      expect(v.totalKurus, isNull);
    });
  });

  group('allocationBp', () {
    test('the largest remainders get what rounding down leaves', () {
      expect(allocationBp([1, 1, 1]), [3334, 3333, 3333]);
      expect(allocationBp([1, 1, 1, 1, 1, 1]),
          [1667, 1667, 1667, 1667, 1666, 1666]);
      // 1428.57, 2857.14, 5714.28
      expect(allocationBp([1, 2, 4]), [1429, 2857, 5714]);
    });

    test('what is worth nothing gets nothing', () {
      expect(allocationBp([0, 1, 0, 1, 1]), [0, 3334, 0, 3333, 3333]);
      expect(allocationBp([5, 0]), [10000, 0]);
      expect(allocationBp([0, 0]), isNull);
      expect(allocationBp([]), isNull);
    });

    test('always adds up to 10 000', () {
      final r = Random(12);
      for (var i = 0; i < 2000; i++) {
        final values = [
          for (var k = 0; k <= r.nextInt(28); k++)
            r.nextInt(4) == 0 ? r.nextInt(3) : r.nextInt(1 << 31) << r.nextInt(30),
          1,
        ];
        final shares = allocationBp(values)!;
        expect(shares.reduce((a, b) => a + b), 10000, reason: '$values');
        expect(shares.every((s) => s >= 0), isTrue);
      }
    });
  });

  group('concentrationBpAfterBuy', () {
    int share(AccountState a, int qty,
            {Map<String, int> prices = const {'C1': 4210},
            Map<String, int> navs = const {}}) =>
        concentrationBpAfterBuy(a, prices, navs, 'C1', qty);

    test('a first buy: the commission is no longer in the portfolio', () {
      // 5 052 000 of 9 994 948, 4 631 000 of 9 995 369, 42 100 of 9 999 958
      expect(share(_account(), 1200), 5054);
      expect(share(_account(), 1100), 4633);
      expect(share(_account(), 10), 42);
    });

    test('shares already held count', () {
      // 1 200 shares, 5 052 000, of 5 052 000 + 4 947 569
      final a = _account(cash: 5368990, positions: [_stock('C1', 1100, 4635631)]);
      // cash after: 5 368 990 - 421 421 = 4 947 569
      expect(share(a, 100), 5052);
    });

    test('other holdings count at their current price and NAV', () {
      final a = _account(cash: 1000000, positions: [
        _stock('C2', 100, 1),
        const Position(
            instrumentId: 'F1',
            kind: InstrumentKind.fund,
            qty: 10000000,
            costBasisKurus: 1),
      ]);
      // C2 100 x 50.00 = 500 000; F1 10 x 3.0000 TL = 3 000.
      // 421 000 of 1 000 000 - 421 + 503 000 = 1 502 579
      expect(share(a, 100, prices: {'C1': 4210, 'C2': 5000}, navs: {'F1': 30000}),
          2801);
    });

    test('cash reserved for a fund order is still the player\'s', () {
      final a = _account(fundOrders: const [
        FundOrder(
            id: 1,
            clientOrderId: 'f',
            fundId: 'F1',
            side: TradeSide.buy,
            amountKurus: 4000000,
            status: FundOrderStatus.pending,
            createdMs: 0),
      ]);
      expect(share(a, 1200), 5054);
    });

    test('a holding without a price counts at its cost', () {
      final a = _account(cash: 1000000, positions: [_stock('C2', 100, 503000)]);
      expect(share(a, 100), 2801);
      expect(share(a, 100, prices: {'C1': 4210, 'C2': 0}), 2801);
    });

    test('huge numbers do not overflow', () {
      expect(
          share(_account(), 999999999999, prices: {'C1': 9000000000000000000}),
          10000);
    });
  });
}
