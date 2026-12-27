/// Reads the account, writes orders and applies market events
/// (docs/veri-modeli.md sections 6 and 7).
library;

import 'dart:math';

import 'package:drift/drift.dart' show Value;

import '../../domain/account.dart';
import '../../domain/catch_up_result.dart';
import '../../domain/level_rules.dart';
import '../../domain/market_events.dart';
import '../../domain/market_playback.dart';
import '../../domain/movement.dart';
import '../../domain/trade_math.dart';
import '../../domain/trade_preview.dart';
import '../market_snapshot.dart';
import 'ledger_catch_up.dart';
import 'ledger_database.dart';
import 'ledger_rows.dart';
import 'uuid.dart';

/// A new `client_order_id`. It is made when the confirmation opens, so that a
/// double tap or a retry sends the same one.
String newClientOrderId(Random secure) => uuidV4(secure);

/// The only writer of the ledger once it is initialised.
///
/// Every order, cancellation and catch-up is one transaction, the reads it is
/// decided on included; drift runs transactions one after the other. A refused
/// order is a returned [OrderRejected]. An exception means that nothing was
/// written, market events included.
class LedgerStore {
  LedgerStore(this._db) : _rows = LedgerRows(_db);

  final LedgerDatabase _db;
  final LedgerRows _rows;

  /// The account as it is stored; pending market events are not applied.
  ///
  /// Throws [StateError] if the ledger has no starting state yet.
  Future<AccountState> load() => _db.transaction(_rows.readAccount);

  /// The last [limit] trades and dividends, newest first.
  Future<List<Movement>> loadMovements([int limit = 20]) =>
      _db.transaction(() => _rows.readMovements(limit));

  /// Whether a dividend has ever been paid.
  Future<bool> hasDividend() => _db.transaction(_rows.hasDividend);

  /// What the market did after [afterMs] up to [untilMs], oldest first; see
  /// [LedgerRows.readEvents].
  Future<List<AppliedEvent>> loadEvents(
          {required int afterMs, required int untilMs}) =>
      _db.transaction(
          () => _rows.readEvents(afterMs: afterMs, untilMs: untilMs));

  /// Whether the player bought or sold shares after [afterMs], up to [untilMs].
  Future<bool> hasOwnTrade({required int afterMs, required int untilMs}) =>
      _db.transaction(
          () => _rows.hasOwnTrade(afterMs: afterMs, untilMs: untilMs));

  /// Applies the dividends, fund orders and stop-losses that have come due up
  /// to the last published tick at or before [nowMs]. Does nothing if that
  /// tick has been applied already or there is no data.
  ///
  /// There is no rejection here: every failure is thrown and leaves the ledger
  /// as it was. After one that [isLedgerStorageFailure] recognises, the same
  /// call may work later.
  Future<CatchUpResult> catchUp(MarketSnapshot s, int nowMs) async {
    final targetMs = catchUpTarget(s, nowMs);
    if (targetMs == null) return CatchUpResult(events: [], pending: false);
    return _db.transaction(() => applyMarketEvents(_rows, s, targetMs));
  }

  /// Buys or sells [qty] shares at the tick that covers [nowMs].
  ///
  /// A [clientOrderId] that already has a trade returns that trade, whatever
  /// the other arguments are.
  Future<OrderResult> tradeStock({
    required String clientOrderId,
    required String companyId,
    required TradeSide side,
    required int qty,
    required MarketSnapshot snapshot,
    required int nowMs,
  }) {
    return _runOrder(
      snapshot: snapshot,
      nowMs: nowMs,
      findExisting: () async {
        final trade = await _rows.findTrade(clientOrderId);
        return trade == null ? null : OrderDone(trade);
      },
      place: (tickMs, account) async {
        final price = _stockPrice(snapshot, companyId, tickMs);
        if (price == null) return const OrderRejected(TradeError.noPrice);
        if (qty <= 0) return const OrderRejected(TradeError.invalidQty);
        final held = account.position(companyId)?.qty ?? 0;
        if (side == TradeSide.sell && qty > held) {
          return const OrderRejected(TradeError.insufficientQty);
        }

        final TradeRecord trade;
        try {
          final gross = stockGrossKurus(qty, price);
          final commission = commissionKurus(gross);
          if (side == TradeSide.buy &&
              checkedSum(gross, commission) > account.availableKurus) {
            return const OrderRejected(TradeError.insufficientCash);
          }
          trade = await _rows.writeTrade(
            TradesCompanion.insert(
              clientOrderId: clientOrderId,
              timeMs: tickMs,
              instrumentKind: InstrumentKind.stock.dbName,
              instrumentId: companyId,
              side: side.dbName,
              qty: qty,
              priceKurus: Value(price),
              grossKurus: gross,
              commissionKurus: commission,
              source: TradeSource.user.dbName,
            ),
            account,
          );
        } on TradeOverflow {
          // Thrown before the first write.
          return const OrderRejected(TradeError.overflow);
        }
        if (side == TradeSide.sell && qty == held) {
          await _rows.cancelActiveStop(companyId, nowMs);
        }
        return OrderDone(trade);
      },
    );
  }

  /// Places a stop-loss: [qty] shares are sold at the first tick after [nowMs]
  /// at or below [triggerKurus].
  ///
  /// A [clientOrderId] that is already there returns that order as it is now.
  /// Needs the level of [Feature.stopLoss]; an order that is there does not.
  Future<OrderResult> placeStop({
    required String clientOrderId,
    required String companyId,
    required int qty,
    required int triggerKurus,
    required MarketSnapshot snapshot,
    required int nowMs,
  }) {
    return _runOrder(
      snapshot: snapshot,
      nowMs: nowMs,
      findExisting: () async {
        final order = await _rows.findStop(clientOrderId);
        return order == null ? null : StopPlaced(order);
      },
      place: (tickMs, account) async {
        if (await _rows.readLevel() < requiredLevel(Feature.stopLoss)) {
          return const OrderRejected(TradeError.levelLocked);
        }
        final error = stopOrderError(
          account: account,
          companyId: companyId,
          qty: qty,
          triggerKurus: triggerKurus,
          priceKurus: _stockPrice(snapshot, companyId, tickMs),
        );
        if (error != null) return OrderRejected(error);
        return StopPlaced(await _rows.insertStop(StopOrdersCompanion.insert(
          clientOrderId: clientOrderId,
          instrumentId: companyId,
          qty: qty,
          triggerPriceKurus: triggerKurus,
          status: StopOrderStatus.active.dbName,
          createdMs: nowMs,
        )));
      },
    );
  }

  /// Places a fund order that is filled at the first NAV after [nowMs]. Until
  /// then a buy reserves its amount and commission, a sale its units.
  ///
  /// A buy takes [amountKurus], a sale [units] (micro-units); anything else is
  /// an [ArgumentError]. A [clientOrderId] that is already there returns that
  /// order as it is now. Buying a sector fund needs the level of
  /// [Feature.sectorFund]; selling it does not.
  Future<OrderResult> placeFundOrder({
    required String clientOrderId,
    required String fundId,
    required TradeSide side,
    int? amountKurus,
    int? units,
    required MarketSnapshot snapshot,
    required int nowMs,
  }) async {
    final isBuy = side == TradeSide.buy;
    final value = isBuy ? amountKurus : units;
    if (value == null || (isBuy ? units : amountKurus) != null) {
      throw ArgumentError('a buy takes amountKurus only, a sale units only');
    }
    return _runOrder(
      snapshot: snapshot,
      nowMs: nowMs,
      findExisting: () async {
        final order = await _rows.findFundOrder(clientOrderId);
        return order == null ? null : OrderQueued(order);
      },
      place: (_, account) async {
        final kind = snapshot.universe.funds
            .where((f) => f.id == fundId)
            .firstOrNull
            ?.kind;
        // A fund that is not in the universe has no NAV either.
        if (isBuy &&
            kind != null &&
            fundLocked(kind, await _rows.readLevel())) {
          return const OrderRejected(TradeError.levelLocked);
        }
        final nav = MarketPlayback(snapshot).navAt(fundId, nowMs);
        // Without a NAV the order might wait forever.
        if (nav == null || nav <= 0) {
          return const OrderRejected(TradeError.noPrice);
        }
        if (value <= 0) return const OrderRejected(TradeError.invalidQty);
        try {
          if (isBuy) {
            if (checkedSum(value, commissionKurus(value)) >
                account.availableKurus) {
              return const OrderRejected(TradeError.insufficientCash);
            }
          } else if (value > account.availableUnits(fundId)) {
            return const OrderRejected(TradeError.insufficientQty);
          }
          final atLastNav = isBuy
              ? fundUnitsForAmount(value, nav)
              : fundGrossKurus(value, nav);
          if (atLastNav == 0) {
            return const OrderRejected(TradeError.amountTooSmall);
          }
        } on TradeOverflow {
          return const OrderRejected(TradeError.overflow);
        }
        return OrderQueued(
            await _rows.insertFundOrder(FundOrdersCompanion.insert(
          clientOrderId: clientOrderId,
          fundId: fundId,
          side: side.dbName,
          amountKurus: Value(amountKurus),
          qty: Value(units),
          status: FundOrderStatus.pending.dbName,
          createdMs: nowMs,
        )));
      },
    );
  }

  /// Cancels stop order [id]. One that is not active, or does not exist, is
  /// [TradeError.alreadyClosed].
  Future<OrderResult> cancelStop({
    required int id,
    required MarketSnapshot snapshot,
    required int nowMs,
  }) =>
      _cancel(id, snapshot, nowMs,
          () => _rows.closeStop(id, StopOrderStatus.cancelled, nowMs));

  /// Cancels fund order [id]; see [cancelStop].
  Future<OrderResult> cancelFundOrder({
    required int id,
    required MarketSnapshot snapshot,
    required int nowMs,
  }) =>
      _cancel(id, snapshot, nowMs,
          () => _rows.closeFundOrder(id, FundOrderStatus.cancelled, nowMs));

  /// [close] returns null if the order is not open.
  Future<OrderResult> _cancel(int id, MarketSnapshot snapshot, int nowMs,
          Future<Object?> Function() close) =>
      _runOrder(
        snapshot: snapshot,
        nowMs: nowMs,
        findExisting: () async => null,
        place: (_, _) async => await close() == null
            ? const OrderRejected(TradeError.alreadyClosed)
            : OrderCancelled(id),
      );

  /// The price of a tick. The file format allows 0, the ledger does not.
  static int? _stockPrice(
      MarketSnapshot snapshot, String companyId, int tickMs) {
    final price = MarketPlayback(snapshot).priceAt(companyId, tickMs);
    return price == null || price <= 0 ? null : price;
  }

  /// The steps every order and cancellation starts with (section 6, a to e),
  /// then [place] with the time of the tick that covers [nowMs] and the account
  /// at that tick.
  ///
  /// [place] must return a rejection before it writes anything; the cursor and
  /// the events applied before it are kept.
  Future<OrderResult> _runOrder({
    required MarketSnapshot snapshot,
    required int nowMs,
    required Future<OrderResult?> Function() findExisting,
    required Future<OrderResult> Function(int tickMs, AccountState account)
        place,
  }) async {
    try {
      return await _db.transaction(() async {
        final existing = await findExisting();
        if (existing != null) return existing;

        final appliedMs = await _rows.readCursor();
        if (nowMs < appliedMs) {
          return const OrderRejected(TradeError.clockBehind);
        }
        final tickMs = MarketPlayback(snapshot).coveringTickMs(nowMs);
        if (tickMs == null) return const OrderRejected(TradeError.noPrice);
        // The cursor is a tick, so this needs data with another tick grid.
        if (tickMs < appliedMs) {
          return const OrderRejected(TradeError.clockBehind);
        }
        final caughtUp = await applyMarketEvents(_rows, snapshot, tickMs);
        if (caughtUp.pending) {
          return const OrderRejected(TradeError.eventsPending);
        }
        return await place(tickMs, await _rows.readAccount());
      });
    } catch (error) {
      if (isLedgerStorageFailure(error)) {
        return const OrderRejected(TradeError.storage);
      }
      rethrow;
    }
  }
}
