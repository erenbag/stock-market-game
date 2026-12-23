import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/domain/fund_order_preview.dart';

AccountState _account({
  int cash = 10000000,
  int units = 97560975,
  List<FundOrder> pending = const [],
}) =>
    AccountState(
      cashKurus: cash,
      positions: [
        if (units > 0)
          Position(
              instrumentId: 'F',
              kind: InstrumentKind.fund,
              qty: units,
              costBasisKurus: 10010),
      ],
      activeStops: const [],
      pendingFundOrders: pending,
      cursorMs: 0,
      startingCashKurus: 10000000,
    );

FundOrder _pending({int? amount, int? units}) => FundOrder(
      id: 1,
      clientOrderId: 'p',
      fundId: 'F',
      side: amount == null ? TradeSide.sell : TradeSide.buy,
      amountKurus: amount,
      qty: units,
      status: FundOrderStatus.pending,
      createdMs: 0,
    );

FundOrderPreview _buy(int? amount, {AccountState? account, int? nav = 10250}) =>
    FundOrderPreview.buy(
        account: account ?? _account(), amountKurus: amount, navE4: nav);

FundOrderPreview _sell(int? units,
        {AccountState? account, int? nav = 10250}) =>
    FundOrderPreview.sell(
        account: account ?? _account(), fundId: 'F', units: units, navE4: nav);

void main() {
  group('buy', () {
    test('100 TL at NAV 1.0250', () {
      final p = _buy(10000);
      expect(p.error, isNull);
      expect(p.grossKurus, 10000);
      expect(p.commissionKurus, 10);
      expect(p.totalKurus, 10010);
      expect(p.units, 97560975);
    });

    test('the cash limit includes the commission', () {
      expect(_buy(9990010).error, isNull);
      expect(_buy(9990011).error, TradeError.insufficientCash);
      final reserved =
          _account(cash: 20020, pending: [_pending(amount: 10000)]);
      expect(_buy(10000, account: reserved).error, isNull);
      expect(_buy(10001, account: reserved).error, TradeError.insufficientCash);
    });

    test('refusals', () {
      expect(_buy(null).error, TradeError.invalidQty);
      expect(_buy(0).error, TradeError.invalidQty);
      expect(_buy(10000, nav: null).error, TradeError.noPrice);
      expect(_buy(10000, nav: 0).error, TradeError.noPrice);
      expect(_buy(1, nav: 100000001).error, TradeError.amountTooSmall);
      expect(_buy(9223372036854775807).error, TradeError.overflow);
    });

    test('without an account the amounts are known', () {
      final p =
          FundOrderPreview.buy(account: null, amountKurus: 10000, navE4: 10250);
      expect(p.totalKurus, 10010);
      expect(p.error, isNull);
    });
  });

  group('sell', () {
    test('all of 97.560975 units at NAV 1.0250', () {
      final p = _sell(97560975);
      expect(p.error, isNull);
      expect(p.units, 97560975);
      expect(p.grossKurus, 10000);
      expect(p.commissionKurus, 10);
      expect(p.totalKurus, 9990);
      expect(p.roundedToAll, isFalse);
    });

    test('a rest worth less than half a kurus goes with the sale', () {
      // 4 878 micro-units are 0.4999950 kurus, 4 879 are 0.5000975.
      final all = _sell(97556097);
      expect(all.units, 97560975);
      expect(all.roundedToAll, isTrue);
      final part = _sell(97556096);
      expect(part.units, 97556096);
      expect(part.roundedToAll, isFalse);
    });

    test('units in a pending sale are not available', () {
      final account = _account(pending: [_pending(units: 90000000)]);
      expect(_sell(7560975, account: account).units, 7560975);
      expect(_sell(7560976, account: account).error,
          TradeError.insufficientQty);
      final all = _sell(7560000, account: account);
      expect(all.units, 7560975);
      expect(all.roundedToAll, isTrue);
    });

    test('refusals', () {
      expect(_sell(null).error, TradeError.invalidQty);
      expect(_sell(0).error, TradeError.invalidQty);
      expect(_sell(97560976).error, TradeError.insufficientQty);
      expect(_sell(1, account: _account(units: 0)).error,
          TradeError.insufficientQty);
      expect(_sell(1).error, TradeError.amountTooSmall);
      expect(_sell(1, nav: null).error, TradeError.noPrice);
      expect(_sell(1, account: _account(units: 1)).error,
          TradeError.amountTooSmall);
    });
  });
}
