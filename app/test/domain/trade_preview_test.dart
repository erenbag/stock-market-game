import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/domain/trade_preview.dart';

AccountState _account({int held = 0, int cash = 10000000, int reserve = 0}) =>
    AccountState(
      cashKurus: cash,
      positions: [
        if (held > 0)
          Position(
              instrumentId: 'C1',
              kind: InstrumentKind.stock,
              qty: held,
              costBasisKurus: 42142),
      ],
      activeStops: const [],
      pendingFundOrders: [
        if (reserve > 0)
          FundOrder(
              id: 1,
              clientOrderId: 'f',
              fundId: 'F1',
              side: TradeSide.buy,
              amountKurus: reserve,
              status: FundOrderStatus.pending,
              createdMs: 0),
      ],
      cursorMs: 0,
      startingCashKurus: 10000000,
    );

/// (gross, commission, total, available after, error)
(int?, int?, int?, int?, TradeError?) _preview(
    AccountState? account, TradeSide side, int? qty, int? price) {
  final p = StockTradePreview.of(
      account: account,
      side: side,
      companyId: 'C1',
      qty: qty,
      priceKurus: price);
  return (
    p.grossKurus,
    p.commissionKurus,
    p.totalKurus,
    p.availableAfterKurus,
    p.error
  );
}

void main() {
  const buy = TradeSide.buy;
  const sell = TradeSide.sell;

  test('a buy adds the commission, a sale takes it off', () {
    expect(_preview(_account(), buy, 10, 4210), (42100, 42, 42142, 9957858, null));
    expect(_preview(_account(held: 10, cash: 9957858), sell, 3, 4300),
        (12900, 13, 12887, 9970745, null));
  });

  test('cash reserved for a fund order cannot be spent', () {
    // Available: 10 000 000 - 10 000 - 10 = 9 989 990
    expect(_preview(_account(reserve: 10000), buy, 10, 4210),
        (42100, 42, 42142, 9947848, null));
    expect(_preview(_account(reserve: 9960000), buy, 10, 4210),
        (42100, 42, 42142, null, TradeError.insufficientCash));
  });

  test('refusals', () {
    expect(_preview(_account(), buy, 2372, 4210),
        (9986120, 9986, 9996106, 3894, null));
    expect(_preview(_account(), buy, 2373, 4210),
        (9990330, 9990, 10000320, null, TradeError.insufficientCash));
    expect(_preview(_account(held: 10), sell, 11, 4300),
        (47300, 47, 47253, null, TradeError.insufficientQty));
    expect(_preview(_account(), sell, 1, 4300).$5, TradeError.insufficientQty);
    expect(_preview(_account(), buy, 0, 4210),
        (null, null, null, null, TradeError.invalidQty));
    expect(_preview(_account(), buy, null, 4210).$5, TradeError.invalidQty);
    expect(_preview(_account(), buy, 1, null).$5, TradeError.noPrice);
    expect(_preview(_account(), buy, 1, 0).$5, TradeError.noPrice);
    expect(_preview(_account(), buy, 999999999999, 100000000),
        (null, null, null, null, TradeError.overflow));
  });

  test('without an account the amounts are still known', () {
    expect(_preview(null, buy, 10, 4210), (42100, 42, 42142, null, null));
  });

  group('stopOrderError', () {
    TradeError? error(int? qty, int? trigger, {int? price = 4500, int? stop}) =>
        stopOrderError(
          account: AccountState(
            cashKurus: 0,
            positions: const [
              Position(
                  instrumentId: 'C1',
                  kind: InstrumentKind.stock,
                  qty: 10,
                  costBasisKurus: 42142),
            ],
            activeStops: [
              if (stop != null)
                StopOrder(
                    id: stop,
                    clientOrderId: 's',
                    instrumentId: 'C1',
                    qty: 1,
                    triggerPriceKurus: 1,
                    status: StopOrderStatus.active,
                    createdMs: 0),
            ],
            pendingFundOrders: const [],
            cursorMs: 0,
            startingCashKurus: 1,
          ),
          companyId: 'C1',
          qty: qty,
          triggerKurus: trigger,
          priceKurus: price,
        );

    test('is the refusal of the ledger', () {
      expect(error(10, 4499), isNull);
      expect(error(10, 4500), TradeError.triggerNotBelowPrice);
      expect(error(11, 4000), TradeError.insufficientQty);
      for (final (qty, trigger) in [
        (0, 4000), (null, 4000), (10, 0), (10, null), //
      ]) {
        expect(error(qty, trigger), TradeError.invalidQty);
      }
      expect(error(10, 4000, price: null), TradeError.noPrice);
      expect(error(10, 4000, price: 0), TradeError.noPrice);
      expect(error(10, 4000, stop: 1), TradeError.stopExists);
    });
  });
}
