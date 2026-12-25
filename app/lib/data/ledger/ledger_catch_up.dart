/// Applies to the ledger what the market did since the last visit
/// (docs/veri-modeli.md section 7).
library;

import 'dart:math';

import 'package:drift/drift.dart' show Value;

import '../../domain/account.dart';
import '../../domain/catch_up_result.dart';
import '../../domain/market_events.dart';
import '../../domain/trade_math.dart';
import '../market_snapshot.dart';
import 'ledger_database.dart';
import 'ledger_rows.dart';

/// Applies every event up to the tick at [targetMs], then writes the cursor
/// once. Must run inside a transaction: an exception leaves it half done.
///
/// Account state read before this call is out of date after it.
Future<CatchUpResult> applyMarketEvents(
    LedgerRows rows, MarketSnapshot snapshot, int targetMs) async {
  var state = await rows.readAccount();
  final applied = <AppliedEvent>[];
  if (targetMs <= state.cursorMs) {
    return CatchUpResult(events: applied, pending: false);
  }
  var after = EventKey.afterCursor(state.cursorMs);
  while (true) {
    final event = nextEvent(snapshot, state, after: after, untilMs: targetMs);
    if (event == null) break;
    final result = switch (event) {
      DividendDue() => await _payDividend(rows, event, state),
      FundFillDue() => await _fillFundOrder(rows, event, state),
      StopHit() => await _sellAtStop(rows, event, state),
    };
    if (result != null) applied.add(result);
    after = event.key;
    // The stored cursor has not moved, as nextEvent requires.
    state = await rows.readAccount();
  }
  final coveredMs = coveredUntilMs(snapshot, state, untilMs: targetMs);
  if (coveredMs > state.cursorMs) await rows.writeCursor(coveredMs);
  return CatchUpResult(events: applied, pending: coveredMs < targetMs);
}

Future<DividendApplied?> _payDividend(
    LedgerRows rows, DividendDue event, AccountState state) async {
  // Every trade in the ledger is before the event, or comes after it in the
  // order of events: what is held now was held before the ex time.
  final qtyHeld = state.position(event.companyId)!.qty;
  final amount = await rows.writeDividend(
    companyId: event.companyId,
    exMs: event.timeMs,
    qtyHeld: qtyHeld,
    perShareKurus: event.amountPerShareKurus,
    cashKurus: state.cashKurus,
  );
  if (amount == null) return null;
  return DividendApplied(
    event.timeMs,
    companyId: event.companyId,
    qtyHeld: qtyHeld,
    amountPerShareKurus: event.amountPerShareKurus,
    amountKurus: amount,
  );
}

Future<AppliedEvent> _fillFundOrder(
    LedgerRows rows, FundFillDue event, AccountState state) async {
  final order =
      state.pendingFundOrders.singleWhere((o) => o.id == event.orderId);
  final FundFillDue(:timeMs, :navE4) = event;
  final isBuy = order.side == TradeSide.buy;

  var qty = 0;
  var gross = 0;
  // The file format allows a NAV of 0; nothing can be traded at it.
  if (navE4 > 0) {
    qty = isBuy ? fundUnitsForAmount(order.amountKurus!, navE4) : order.qty!;
    gross = isBuy ? order.amountKurus! : fundGrossKurus(qty, navE4);
  }
  final commission = commissionKurus(gross);
  final covered = isBuy
      ? checkedSum(gross, commission) <= state.cashKurus
      : qty <= (state.position(order.fundId)?.qty ?? 0);
  if (qty == 0 || gross == 0 || !covered) {
    return FundOrderVoided(timeMs,
        order: _closed(await rows.closeFundOrder(
            order.id, FundOrderStatus.voided, timeMs)));
  }

  final trade = await rows.writeTrade(
    TradesCompanion.insert(
      clientOrderId: 'fund:${order.id}',
      timeMs: timeMs,
      instrumentKind: InstrumentKind.fund.dbName,
      instrumentId: order.fundId,
      side: order.side.dbName,
      qty: qty,
      navE4: Value(navE4),
      grossKurus: gross,
      commissionKurus: commission,
      source: TradeSource.user.dbName,
      fundOrderId: Value(order.id),
    ),
    state,
  );
  return FundOrderFilled(timeMs,
      order: _closed(
          await rows.closeFundOrder(order.id, FundOrderStatus.filled, timeMs)),
      trade: trade);
}

Future<AppliedEvent> _sellAtStop(
    LedgerRows rows, StopHit event, AccountState state) async {
  final order = state.activeStops.singleWhere((o) => o.id == event.orderId);
  final StopHit(:timeMs, :priceKurus) = event;
  final qty = min(order.qty, state.position(order.instrumentId)?.qty ?? 0);
  // The file format allows a price of 0; nothing can be sold at it.
  if (qty == 0 || priceKurus == 0) {
    return StopVoided(timeMs,
        order: _closed(
            await rows.closeStop(order.id, StopOrderStatus.voided, timeMs)));
  }

  final gross = stockGrossKurus(qty, priceKurus);
  final trade = await rows.writeTrade(
    TradesCompanion.insert(
      clientOrderId: 'stop:${order.id}',
      timeMs: timeMs,
      instrumentKind: InstrumentKind.stock.dbName,
      instrumentId: order.instrumentId,
      side: TradeSide.sell.dbName,
      qty: qty,
      priceKurus: Value(priceKurus),
      grossKurus: gross,
      commissionKurus: commissionKurus(gross),
      source: TradeSource.stopLoss.dbName,
      stopOrderId: Value(order.id),
    ),
    state,
  );
  // The only active stop of the stock, so none is left behind if this sale
  // empties the position.
  return StopSold(timeMs,
      order: _closed(
          await rows.closeStop(order.id, StopOrderStatus.triggered, timeMs)),
      trade: trade);
}

T _closed<T extends Object>(T? order) =>
    order ?? (throw StateError('an open order could not be closed'));
