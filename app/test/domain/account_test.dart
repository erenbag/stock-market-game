import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/domain/trade_math.dart';

FundOrder _buy(int id, int amountKurus) => FundOrder(
      id: id,
      clientOrderId: 'c$id',
      fundId: 'F1',
      side: TradeSide.buy,
      amountKurus: amountKurus,
      status: FundOrderStatus.pending,
      createdMs: 1000,
    );

const _sell = FundOrder(
  id: 9,
  clientOrderId: 'c9',
  fundId: 'F1',
  side: TradeSide.sell,
  qty: 500000000,
  status: FundOrderStatus.pending,
  createdMs: 1000,
);

AccountState _state(List<FundOrder> orders) => AccountState(
      cashKurus: 10000000,
      positions: const [],
      activeStops: const [],
      pendingFundOrders: orders,
      cursorMs: 1000,
      startingCashKurus: 10000000,
    );

void main() {
  group('AccountState', () {
    test('nothing is reserved without pending buys', () {
      final state = _state(const [_sell]);
      expect(state.reservedKurus, 0);
      expect(state.availableKurus, 10000000);
    });

    test('pending buys reserve amount plus commission, order by order', () {
      // 425.00 TL + 0.43, and 5.00 TL + 0.01; the sell reserves nothing.
      final state = _state([_buy(1, 42500), _buy(2, 500), _sell]);
      expect(state.reservedKurus, 43044);
      expect(state.availableKurus, 9956956);
    });

    test('a reservation that does not fit is reported, not wrapped', () {
      // Two buys of 4.7e18 kurus: 9.4e18 is above the int64 maximum.
      final state =
          _state([_buy(1, 4700000000000000000), _buy(2, 4700000000000000000)]);
      expect(() => state.reservedKurus, throwsA(isA<TradeOverflow>()));
      expect(() => state.availableKurus, throwsA(isA<TradeOverflow>()));
    });

    test('units in pending sales cannot be sold again', () {
      final state = AccountState(
        cashKurus: 0,
        positions: const [
          Position(
              instrumentId: 'F1',
              kind: InstrumentKind.fund,
              qty: 700000000,
              costBasisKurus: 7000),
          Position(
              instrumentId: 'F2',
              kind: InstrumentKind.fund,
              qty: 5,
              costBasisKurus: 1),
        ],
        activeStops: const [],
        // The pending buy of F1 brings no units yet.
        pendingFundOrders: [_buy(1, 42500), _sell],
        cursorMs: 1000,
        startingCashKurus: 10000000,
      );
      expect(state.availableUnits('F1'), 200000000);
      expect(state.availableUnits('F2'), 5);
      expect(state.availableUnits('F9'), 0);
      expect(state.position('F2')?.costBasisKurus, 1);
      expect(state.position('F9'), isNull);
    });

    test('its lists cannot be changed from outside', () {
      final orders = [_buy(1, 42500)];
      final state = _state(orders);
      orders.clear();
      expect(state.reservedKurus, 42543);
      expect(() => state.pendingFundOrders.clear(), throwsUnsupportedError);
      expect(() => state.positions.clear(), throwsUnsupportedError);
      expect(() => state.activeStops.clear(), throwsUnsupportedError);
    });
  });

  test('enums map to the values stored in the database', () {
    expect({for (final v in InstrumentKind.values) v.name: v.dbName},
        {'stock': 'stock', 'fund': 'fund'});
    expect({for (final v in TradeSide.values) v.name: v.dbName},
        {'buy': 'buy', 'sell': 'sell'});
    expect({for (final v in TradeSource.values) v.name: v.dbName},
        {'user': 'user', 'stopLoss': 'stop_loss'});
    expect({for (final v in StopOrderStatus.values) v.name: v.dbName}, {
      'active': 'active',
      'triggered': 'triggered',
      'cancelled': 'cancelled',
      'voided': 'void',
    });
    expect({for (final v in FundOrderStatus.values) v.name: v.dbName}, {
      'pending': 'pending',
      'filled': 'filled',
      'cancelled': 'cancelled',
      'voided': 'void',
    });
  });

  test('positions compare by value', () {
    Position position({
      String id = 'C1',
      InstrumentKind kind = InstrumentKind.stock,
      int qty = 10,
      int cost = 42142,
    }) =>
        Position(
            instrumentId: id, kind: kind, qty: qty, costBasisKurus: cost);

    expect(position(), position());
    expect(position().hashCode, position().hashCode);
    expect(position(), isNot(position(id: 'C2')));
    expect(position(), isNot(position(kind: InstrumentKind.fund)));
    expect(position(), isNot(position(qty: 11)));
    expect(position(), isNot(position(cost: 42143)));
  });
}
