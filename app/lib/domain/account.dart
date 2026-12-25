/// The player's account as the screens see it (docs/veri-modeli.md section 4).
///
/// Records mirror the ledger tables; money is in kurus, stock quantities are
/// whole shares and fund quantities micro-units. Times are market times in ms.
/// Errors are codes; screen text comes from the ARB files.
library;

import 'trade_math.dart';

// `dbName` is the text stored in the ledger; every database mapping goes
// through it, so renaming a Dart value cannot change stored data.

enum InstrumentKind {
  stock('stock'),
  fund('fund');

  const InstrumentKind(this.dbName);
  final String dbName;
}

enum TradeSide {
  buy('buy'),
  sell('sell');

  const TradeSide(this.dbName);
  final String dbName;
}

enum TradeSource {
  user('user'),
  stopLoss('stop_loss');

  const TradeSource(this.dbName);
  final String dbName;
}

/// `void` is a reserved word in Dart, hence `voided`.
enum StopOrderStatus {
  active('active'),
  triggered('triggered'),
  cancelled('cancelled'),
  voided('void');

  const StopOrderStatus(this.dbName);
  final String dbName;
}

enum FundOrderStatus {
  pending('pending'),
  filled('filled'),
  cancelled('cancelled'),
  voided('void');

  const FundOrderStatus(this.dbName);
  final String dbName;
}

enum TradeError {
  insufficientCash,
  insufficientQty,
  invalidQty,
  amountTooSmall,
  noPrice,
  eventsPending,
  clockBehind,
  triggerNotBelowPrice,
  stopExists,
  alreadyClosed,
  overflow,
  storage,

  /// The file of the ledger is damaged, so trying again does not help.
  ledgerDamaged,

  /// The ledger belongs to a market that is gone.
  marketReset,

  /// The player's level is too low for this kind of order.
  levelLocked,
}

/// One row of `trades`. Stock trades have [priceKurus], fund trades [navE4].
class TradeRecord {
  const TradeRecord({
    required this.id,
    required this.clientOrderId,
    required this.timeMs,
    required this.kind,
    required this.instrumentId,
    required this.side,
    required this.qty,
    this.priceKurus,
    this.navE4,
    required this.grossKurus,
    required this.commissionKurus,
    required this.source,
    this.stopOrderId,
    this.fundOrderId,
  });

  final int id;
  final String clientOrderId;
  final int timeMs;
  final InstrumentKind kind;
  final String instrumentId;
  final TradeSide side;
  final int qty;
  final int? priceKurus;
  final int? navE4;
  final int grossKurus;
  final int commissionKurus;
  final TradeSource source;
  final int? stopOrderId;
  final int? fundOrderId;
}

/// One row of `positions`.
class Position {
  const Position({
    required this.instrumentId,
    required this.kind,
    required this.qty,
    required this.costBasisKurus,
  });

  final String instrumentId;
  final InstrumentKind kind;
  final int qty;

  /// Cost of the held quantity, buy commissions included.
  final int costBasisKurus;

  @override
  bool operator ==(Object other) =>
      other is Position &&
      other.instrumentId == instrumentId &&
      other.kind == kind &&
      other.qty == qty &&
      other.costBasisKurus == costBasisKurus;

  @override
  int get hashCode => Object.hash(instrumentId, kind, qty, costBasisKurus);

  @override
  String toString() =>
      'Position($instrumentId, ${kind.name}, qty $qty, cost $costBasisKurus)';
}

/// One row of `stop_orders` (stocks only).
class StopOrder {
  const StopOrder({
    required this.id,
    required this.clientOrderId,
    required this.instrumentId,
    required this.qty,
    required this.triggerPriceKurus,
    required this.status,
    required this.createdMs,
    this.closedMs,
  });

  final int id;
  final String clientOrderId;
  final String instrumentId;
  final int qty;
  final int triggerPriceKurus;
  final StopOrderStatus status;
  final int createdMs;

  /// Null while [status] is active.
  final int? closedMs;
}

/// One row of `fund_orders`. A buy has [amountKurus], a sale [qty].
class FundOrder {
  const FundOrder({
    required this.id,
    required this.clientOrderId,
    required this.fundId,
    required this.side,
    this.amountKurus,
    this.qty,
    required this.status,
    required this.createdMs,
    this.closedMs,
  });

  final int id;
  final String clientOrderId;
  final String fundId;
  final TradeSide side;

  /// Gross amount of a buy, without commission.
  final int? amountKurus;

  /// Micro-units of a sale.
  final int? qty;
  final FundOrderStatus status;
  final int createdMs;

  /// Null while [status] is pending.
  final int? closedMs;
}

/// What an order or cancellation led to.
sealed class OrderResult {
  const OrderResult();
}

final class OrderDone extends OrderResult {
  const OrderDone(this.trade);
  final TradeRecord trade;
}

/// A fund order that waits for its NAV. For a repeated `client_order_id` it is
/// the order as it is now, which may be closed; so is that of [StopPlaced].
final class OrderQueued extends OrderResult {
  const OrderQueued(this.order);
  final FundOrder order;
}

final class StopPlaced extends OrderResult {
  const StopPlaced(this.order);
  final StopOrder order;
}

final class OrderCancelled extends OrderResult {
  const OrderCancelled(this.orderId);
  final int orderId;
}

final class OrderRejected extends OrderResult {
  const OrderRejected(this.error);
  final TradeError error;
}

class AccountState {
  /// The lists are copied and cannot be modified.
  AccountState({
    required this.cashKurus,
    required List<Position> positions,
    required List<StopOrder> activeStops,
    required List<FundOrder> pendingFundOrders,
    required this.cursorMs,
    required this.startingCashKurus,
  })  : positions = List.unmodifiable(positions),
        activeStops = List.unmodifiable(activeStops),
        pendingFundOrders = List.unmodifiable(pendingFundOrders);

  /// Ledger balance, the reserved part included.
  final int cashKurus;

  /// Held positions only (`qty > 0`): the table keeps a row after everything is
  /// sold, that row is left out here.
  final List<Position> positions;
  final List<StopOrder> activeStops;
  final List<FundOrder> pendingFundOrders;

  /// Tick up to which market events have been applied.
  final int cursorMs;
  final int startingCashKurus;

  /// Cash held back for pending fund buys: amount plus commission, order by
  /// order. Computed, never stored.
  ///
  /// Throws [TradeOverflow] if the total does not fit in int64.
  int get reservedKurus {
    var total = BigInt.zero;
    for (final order in pendingFundOrders) {
      final amount = order.amountKurus;
      if (order.side == TradeSide.buy && amount != null) {
        total += BigInt.from(amount) + BigInt.from(commissionKurus(amount));
      }
    }
    if (!total.isValidInt) throw TradeOverflow();
    return total.toInt();
  }

  int get availableKurus => cashKurus - reservedKurus;

  /// The held position in [instrumentId], null if there is none.
  Position? position(String instrumentId) =>
      positions.where((p) => p.instrumentId == instrumentId).firstOrNull;

  /// The active stop-loss on [companyId], null if there is none.
  StopOrder? activeStop(String companyId) =>
      activeStops.where((s) => s.instrumentId == companyId).firstOrNull;

  /// Micro-units of [fundId] that can still be sold: those held, less those in
  /// pending sales.
  int availableUnits(String fundId) {
    var units = position(fundId)?.qty ?? 0;
    for (final order in pendingFundOrders) {
      if (order.fundId == fundId && order.side == TradeSide.sell) {
        units -= order.qty ?? 0;
      }
    }
    return units;
  }
}
