/// Reads the account and writes orders (docs/veri-modeli.md section 6).
library;

import 'dart:math';

import 'package:drift/drift.dart';
import 'package:drift/native.dart' show SqliteException;

import '../../domain/account.dart';
import '../../domain/market_playback.dart';
import '../../domain/trade_math.dart';
import '../market_snapshot.dart';
import 'ledger_database.dart';
import 'uuid.dart';

/// A new `client_order_id`. It is made when the confirmation opens, so that a
/// double tap or a retry sends the same one.
String newClientOrderId(Random secure) => uuidV4(secure);

/// The only writer of the ledger once it is initialised.
///
/// Every order is one transaction, the reads it is decided on included; drift
/// runs transactions one after the other. A refused order is a returned
/// [OrderRejected]. An exception means that nothing was written.
class LedgerStore {
  LedgerStore(this._db);

  final LedgerDatabase _db;

  /// The account as it is stored; pending market events are not applied.
  ///
  /// Throws [StateError] if the ledger has no starting state yet.
  Future<AccountState> load() => _db.transaction(_readAccount);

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
      findExisting: () => _findTrade(clientOrderId),
      place: (tickMs) async {
        final price = MarketPlayback(snapshot).priceAt(companyId, tickMs);
        // The file format allows a price of 0, the ledger does not.
        if (price == null || price <= 0) {
          return const OrderRejected(TradeError.noPrice);
        }
        if (qty <= 0) return const OrderRejected(TradeError.invalidQty);

        final account = await _readAccount();
        final held = account.positions
            .where((p) => p.instrumentId == companyId)
            .firstOrNull;
        if (side == TradeSide.sell && qty > (held?.qty ?? 0)) {
          return const OrderRejected(TradeError.insufficientQty);
        }

        final int gross;
        final int commission;
        try {
          gross = stockGrossKurus(qty, price);
          commission = commissionKurus(gross);
          final total = checkedSum(gross, commission);
          if (side == TradeSide.buy) {
            if (total > account.availableKurus) {
              return const OrderRejected(TradeError.insufficientCash);
            }
            checkedSum(held?.qty ?? 0, qty);
            checkedSum(held?.costBasisKurus ?? 0, total);
          } else {
            checkedSum(account.cashKurus, gross);
          }
        } on TradeOverflow {
          return const OrderRejected(TradeError.overflow);
        }

        final trade = await _writeTrade(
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
          cashKurus: account.cashKurus,
          held: held,
        );
        if (side == TradeSide.sell && qty == held?.qty) {
          await _cancelActiveStop(companyId, nowMs);
        }
        return OrderDone(trade);
      },
    );
  }

  /// The steps every order starts with (section 6, a to e), then [place] with
  /// the time of the tick that covers [nowMs].
  ///
  /// [place] must return a rejection before it writes anything; the cursor and
  /// the events applied before it are kept.
  Future<OrderResult> _runOrder({
    required MarketSnapshot snapshot,
    required int nowMs,
    required Future<OrderResult?> Function() findExisting,
    required Future<OrderResult> Function(int tickMs) place,
  }) async {
    try {
      return await _db.transaction(() async {
        final existing = await findExisting();
        if (existing != null) return existing;

        final appliedMs = await _readCursor();
        if (nowMs < appliedMs) {
          return const OrderRejected(TradeError.clockBehind);
        }
        final tickMs = MarketPlayback(snapshot).coveringTickMs(nowMs);
        if (tickMs == null) return const OrderRejected(TradeError.noPrice);
        // The cursor is a tick, so this needs data with another tick grid.
        if (tickMs < appliedMs) {
          return const OrderRejected(TradeError.clockBehind);
        }
        await _catchUpTo(tickMs);
        return await place(tickMs);
      });
    } catch (error) {
      final cause = ledgerErrorCause(error);
      if (cause is SqliteException &&
          _storageFailures.contains(cause.resultCode)) {
        return const OrderRejected(TradeError.storage);
      }
      rethrow;
    }
  }

  /// The device could not write the file; the same order may work later. Any
  /// other SQLite error is thrown: a constraint or trigger failure is a bug,
  /// and a corrupt file is not something another try can fix.
  static const _storageFailures = {
    5, // SQLITE_BUSY
    8, // SQLITE_READONLY
    10, // SQLITE_IOERR
    13, // SQLITE_FULL
    14, // SQLITE_CANTOPEN
  };

  /// Brings the ledger up to the tick at [tickMs], which is not behind the
  /// cursor. There are no market events yet, so only the cursor moves.
  Future<void> _catchUpTo(int tickMs) async {
    await _db.customUpdate(
      'UPDATE market_cursor SET applied_ms = ?',
      variables: [Variable.withInt(tickMs)],
    );
  }

  /// Writes a trade, its cash rows and its position (section 6, steps 3 to 5).
  /// [cashKurus] and [held] are the state before it, already checked.
  Future<TradeRecord> _writeTrade(
    TradesCompanion values, {
    required int cashKurus,
    required Position? held,
  }) async {
    final trade =
        _tradeRecord(await _db.into(_db.trades).insertReturning(values));
    final gross = trade.grossKurus;
    final commission = trade.commissionKurus;
    final isBuy = trade.side == TradeSide.buy;

    final afterGross = isBuy ? cashKurus - gross : cashKurus + gross;
    await _writeCashRow(
        trade, trade.side.dbName, isBuy ? -gross : gross, afterGross);
    if (commission > 0) {
      await _writeCashRow(
          trade, 'commission', -commission, afterGross - commission);
    }

    if (isBuy) {
      await _db.customUpdate(
        'INSERT INTO positions '
        '(instrument_id, instrument_kind, qty, cost_basis_kurus) '
        'VALUES (?, ?, ?, ?) ON CONFLICT (instrument_id) DO UPDATE SET '
        'qty = qty + excluded.qty, '
        'cost_basis_kurus = cost_basis_kurus + excluded.cost_basis_kurus',
        variables: [
          Variable.withString(trade.instrumentId),
          Variable.withString(trade.kind.dbName),
          Variable.withInt(trade.qty),
          Variable.withInt(gross + commission),
        ],
      );
    } else {
      final removed =
          removedCostKurus(held!.costBasisKurus, trade.qty, held.qty);
      final changed = await _db.customUpdate(
        'UPDATE positions SET qty = qty - ?1, '
        'cost_basis_kurus = cost_basis_kurus - ?2 '
        'WHERE instrument_id = ?3 AND qty >= ?1',
        variables: [
          Variable.withInt(trade.qty),
          Variable.withInt(removed),
          Variable.withString(trade.instrumentId),
        ],
      );
      if (changed != 1) {
        throw StateError('sale changed $changed positions instead of 1');
      }
    }
    return trade;
  }

  Future<void> _writeCashRow(
      TradeRecord trade, String kind, int amountKurus, int balanceKurus) async {
    await _db.into(_db.cashLedger).insert(CashLedgerCompanion.insert(
          timeMs: trade.timeMs,
          kind: kind,
          amountKurus: amountKurus,
          balanceAfterKurus: balanceKurus,
          tradeId: Value(trade.id),
        ));
  }

  /// Without this an old order would sell shares bought later.
  Future<void> _cancelActiveStop(String companyId, int nowMs) async {
    final active = _db.update(_db.stopOrders)
      ..where((s) =>
          s.instrumentId.equals(companyId) &
          s.status.equals(StopOrderStatus.active.dbName));
    await active.write(StopOrdersCompanion(
      status: Value(StopOrderStatus.cancelled.dbName),
      closedMs: Value(nowMs),
    ));
  }

  Future<OrderDone?> _findTrade(String clientOrderId) async {
    final query = _db.select(_db.trades)
      ..where((t) => t.clientOrderId.equals(clientOrderId));
    final row = await query.getSingleOrNull();
    return row == null ? null : OrderDone(_tradeRecord(row));
  }

  Future<int> _readCursor() async =>
      (await _db.select(_db.marketCursor).getSingle()).appliedMs;

  /// Several queries; call it inside a transaction.
  Future<AccountState> _readAccount() async {
    final meta = await _db.select(_db.meta).getSingle();
    final lastCashRow = _db.select(_db.cashLedger)
      ..orderBy([(l) => OrderingTerm.desc(l.id)])
      ..limit(1);
    final positions = _db.select(_db.positions)
      ..where((p) => p.qty.isBiggerThanValue(0))
      ..orderBy([(p) => OrderingTerm.asc(p.instrumentId)]);
    final stops = _db.select(_db.stopOrders)
      ..where((s) => s.status.equals(StopOrderStatus.active.dbName))
      ..orderBy([(s) => OrderingTerm.asc(s.id)]);
    final fundOrders = _db.select(_db.fundOrders)
      ..where((f) => f.status.equals(FundOrderStatus.pending.dbName))
      ..orderBy([(f) => OrderingTerm.asc(f.id)]);
    return AccountState(
      cashKurus: (await lastCashRow.getSingle()).balanceAfterKurus,
      positions: [for (final row in await positions.get()) _position(row)],
      activeStops: [for (final row in await stops.get()) _stopOrder(row)],
      pendingFundOrders: [
        for (final row in await fundOrders.get()) _fundOrder(row),
      ],
      cursorMs: await _readCursor(),
      startingCashKurus: meta.startingCashKurus,
    );
  }
}

TradeSide _side(String dbName) =>
    TradeSide.values.firstWhere((v) => v.dbName == dbName);

InstrumentKind _kind(String dbName) =>
    InstrumentKind.values.firstWhere((v) => v.dbName == dbName);

TradeRecord _tradeRecord(TradeRow row) => TradeRecord(
      id: row.id,
      clientOrderId: row.clientOrderId,
      timeMs: row.timeMs,
      kind: _kind(row.instrumentKind),
      instrumentId: row.instrumentId,
      side: _side(row.side),
      qty: row.qty,
      priceKurus: row.priceKurus,
      navE4: row.navE4,
      grossKurus: row.grossKurus,
      commissionKurus: row.commissionKurus,
      source: TradeSource.values.firstWhere((v) => v.dbName == row.source),
      stopOrderId: row.stopOrderId,
      fundOrderId: row.fundOrderId,
    );

Position _position(PositionRow row) => Position(
      instrumentId: row.instrumentId,
      kind: _kind(row.instrumentKind),
      qty: row.qty,
      costBasisKurus: row.costBasisKurus,
    );

StopOrder _stopOrder(StopOrderRow row) => StopOrder(
      id: row.id,
      clientOrderId: row.clientOrderId,
      instrumentId: row.instrumentId,
      qty: row.qty,
      triggerPriceKurus: row.triggerPriceKurus,
      status:
          StopOrderStatus.values.firstWhere((v) => v.dbName == row.status),
      createdMs: row.createdMs,
      closedMs: row.closedMs,
    );

FundOrder _fundOrder(FundOrderRow row) => FundOrder(
      id: row.id,
      clientOrderId: row.clientOrderId,
      fundId: row.fundId,
      side: _side(row.side),
      amountKurus: row.amountKurus,
      qty: row.qty,
      status:
          FundOrderStatus.values.firstWhere((v) => v.dbName == row.status),
      createdMs: row.createdMs,
      closedMs: row.closedMs,
    );
