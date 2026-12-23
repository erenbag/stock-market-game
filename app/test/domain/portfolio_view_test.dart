import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/domain/portfolio_view.dart';

AccountState _account({
  int cash = 10000000,
  List<Position> positions = const [],
  List<FundOrder> fundOrders = const [],
}) =>
    AccountState(
      cashKurus: cash,
      positions: positions,
      activeStops: const [],
      pendingFundOrders: fundOrders,
      cursorMs: 0,
      startingCashKurus: 10000000,
    );

Position _stock(String id, int qty, int cost) => Position(
    instrumentId: id,
    kind: InstrumentKind.stock,
    qty: qty,
    costBasisKurus: cost);

void main() {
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
