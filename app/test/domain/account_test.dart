import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/domain/account.dart';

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
