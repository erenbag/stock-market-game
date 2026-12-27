/// The ledger's rows as domain objects: queries and single writes
/// (docs/veri-modeli.md sections 4 and 6).
///
/// Nothing here decides whether an order is allowed, and nothing opens a
/// transaction: every method runs inside the caller's.
library;

import 'package:drift/drift.dart';

import '../../domain/account.dart';
import '../../domain/catch_up_result.dart';
import '../../domain/market_events.dart';
import '../../domain/movement.dart';
import '../../domain/trade_math.dart';
import 'ledger_database.dart';

class LedgerRows {
  LedgerRows(this._db);

  final LedgerDatabase _db;

  /// Throws [StateError] if the ledger has no starting state yet.
  Future<AccountState> readAccount() async {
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
      cursorMs: await readCursor(),
      startingCashKurus: meta.startingCashKurus,
    );
  }

  /// The last [limit] trades and paid dividends, newest first; of those at the
  /// same time the one written later comes first.
  Future<List<Movement>> readMovements(int limit) async {
    // Each has exactly one such cash row, and time never goes back from one row
    // to the next (I-5, I-8, I-9).
    final query = _db.select(_db.cashLedger).join([
      leftOuterJoin(
          _db.trades, _db.trades.id.equalsExp(_db.cashLedger.tradeId)),
      leftOuterJoin(_db.dividendPayouts,
          _db.dividendPayouts.id.equalsExp(_db.cashLedger.dividendId)),
    ])
      ..where(_db.cashLedger.kind.isIn(['buy', 'sell', 'dividend']))
      ..orderBy([OrderingTerm.desc(_db.cashLedger.id)])
      ..limit(limit);
    return [
      for (final row in await query.get())
        if (row.readTableOrNull(_db.trades) case final trade?)
          _tradeMovement(_tradeRecord(trade))
        else
          _dividendMovement(row.readTable(_db.dividendPayouts)),
    ];
  }

  Future<bool> hasDividend() async {
    final query = _db.select(_db.cashLedger)
      ..where((l) => l.kind.equals('dividend'))
      ..limit(1);
    return (await query.get()).isNotEmpty;
  }

  /// What the market did after [afterMs] up to [untilMs], in the order in which
  /// it was applied. Without the dividends that paid nothing and the orders that
  /// the player cancelled.
  Future<List<AppliedEvent>> readEvents(
      {required int afterMs, required int untilMs}) async {
    Expression<bool> within(Expression<int> timeMs) =>
        timeMs.isBiggerThanValue(afterMs) &
        timeMs.isSmallerOrEqualValue(untilMs);

    final dividends = _db.select(_db.dividendPayouts)
      ..where((d) => d.status.equals('paid') & within(d.exMs));
    final fundOrders = _db.select(_db.fundOrders).join([
      leftOuterJoin(
          _db.trades, _db.trades.fundOrderId.equalsExp(_db.fundOrders.id)),
    ])
      ..where(_db.fundOrders.status.isIn(
              [FundOrderStatus.filled.dbName, FundOrderStatus.voided.dbName]) &
          within(_db.fundOrders.closedMs));
    final stops = _db.select(_db.stopOrders).join([
      leftOuterJoin(
          _db.trades, _db.trades.stopOrderId.equalsExp(_db.stopOrders.id)),
    ])
      ..where(_db.stopOrders.status.isIn([
            StopOrderStatus.triggered.dbName,
            StopOrderStatus.voided.dbName
          ]) &
          within(_db.stopOrders.closedMs));

    final events = <(EventKey, AppliedEvent)>[
      for (final row in await dividends.get())
        (
          EventKey(row.exMs, MarketEventKind.dividend,
              companyId: row.companyId),
          DividendApplied(row.exMs,
              companyId: row.companyId,
              qtyHeld: row.qtyHeld,
              amountPerShareKurus: row.amountPerShareKurus,
              amountKurus: row.amountKurus),
        ),
    ];
    for (final row in await fundOrders.get()) {
      final order = _fundOrder(row.readTable(_db.fundOrders));
      final trade = row.readTableOrNull(_db.trades);
      final timeMs = order.closedMs!;
      events.add((
        EventKey(timeMs, MarketEventKind.fundFill, orderId: order.id),
        trade == null
            ? FundOrderVoided(timeMs, order: order)
            : FundOrderFilled(timeMs, order: order, trade: _tradeRecord(trade)),
      ));
    }
    for (final row in await stops.get()) {
      final order = _stopOrder(row.readTable(_db.stopOrders));
      final trade = row.readTableOrNull(_db.trades);
      final timeMs = order.closedMs!;
      events.add((
        EventKey(timeMs, MarketEventKind.stop, orderId: order.id),
        trade == null
            ? StopVoided(timeMs, order: order)
            : StopSold(timeMs, order: order, trade: _tradeRecord(trade)),
      ));
    }
    events.sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final (_, event) in events) event];
  }

  Future<int> readCursor() async =>
      (await _db.select(_db.marketCursor).getSingle()).appliedMs;

  Future<void> writeCursor(int tickMs) async {
    await _db.customUpdate(
      'UPDATE market_cursor SET applied_ms = ?',
      variables: [Variable.withInt(tickMs)],
      updates: {_db.marketCursor},
    );
  }

  Future<TradeRecord?> findTrade(String clientOrderId) async {
    final query = _db.select(_db.trades)
      ..where((t) => t.clientOrderId.equals(clientOrderId));
    final row = await query.getSingleOrNull();
    return row == null ? null : _tradeRecord(row);
  }

  Future<StopOrder?> findStop(String clientOrderId) async {
    final query = _db.select(_db.stopOrders)
      ..where((s) => s.clientOrderId.equals(clientOrderId));
    final row = await query.getSingleOrNull();
    return row == null ? null : _stopOrder(row);
  }

  Future<FundOrder?> findFundOrder(String clientOrderId) async {
    final query = _db.select(_db.fundOrders)
      ..where((f) => f.clientOrderId.equals(clientOrderId));
    final row = await query.getSingleOrNull();
    return row == null ? null : _fundOrder(row);
  }

  Future<StopOrder> insertStop(StopOrdersCompanion values) async =>
      _stopOrder(await _db.into(_db.stopOrders).insertReturning(values));

  Future<FundOrder> insertFundOrder(FundOrdersCompanion values) async =>
      _fundOrder(await _db.into(_db.fundOrders).insertReturning(values));

  /// Closes stop order [id]; null if it is not active.
  Future<StopOrder?> closeStop(int id, StopOrderStatus status, int closedMs) =>
      _closeStop((s) => s.id.equals(id), status, closedMs);

  /// Cancels the active stop order on [companyId], if there is one. Without
  /// this an old order would sell shares bought later.
  Future<void> cancelActiveStop(String companyId, int nowMs) => _closeStop(
      (s) => s.instrumentId.equals(companyId),
      StopOrderStatus.cancelled,
      nowMs);

  Future<StopOrder?> _closeStop(Expression<bool> Function(StopOrders) which,
      StopOrderStatus status, int closedMs) async {
    final active = _db.update(_db.stopOrders)
      ..where((s) =>
          which(s) & s.status.equals(StopOrderStatus.active.dbName));
    final rows = await active.writeReturning(StopOrdersCompanion(
      status: Value(status.dbName),
      closedMs: Value(closedMs),
    ));
    return rows.isEmpty ? null : _stopOrder(rows.single);
  }

  /// Closes fund order [id]; null if it is not pending.
  Future<FundOrder?> closeFundOrder(
      int id, FundOrderStatus status, int closedMs) async {
    final pending = _db.update(_db.fundOrders)
      ..where((f) =>
          f.id.equals(id) & f.status.equals(FundOrderStatus.pending.dbName));
    final rows = await pending.writeReturning(FundOrdersCompanion(
      status: Value(status.dbName),
      closedMs: Value(closedMs),
    ));
    return rows.isEmpty ? null : _fundOrder(rows.single);
  }

  /// Writes a trade, its cash rows and its position (section 6, steps 3 to 5).
  /// [account] is the state before it. The caller has checked that cash and
  /// quantity are enough.
  ///
  /// Throws [TradeOverflow], before anything is written, if the new balance,
  /// quantity or cost does not fit in int64.
  Future<TradeRecord> writeTrade(
      TradesCompanion values, AccountState account) async {
    final held = account.position(values.instrumentId.value);
    final qty = values.qty.value;
    final gross = values.grossKurus.value;
    final commission = values.commissionKurus.value;
    final isBuy = values.side.value == TradeSide.buy.dbName;
    if (isBuy) {
      checkedSum(held?.qty ?? 0, qty);
      checkedSum(held?.costBasisKurus ?? 0, checkedSum(gross, commission));
    } else {
      checkedSum(account.cashKurus, gross);
    }

    final row = await _db.into(_db.trades).insertReturningOrNull(values,
        onConflict: DoNothing(target: [_db.trades.clientOrderId]));
    if (row == null) {
      throw StateError('order ${values.clientOrderId.value} has a trade');
    }
    final trade = _tradeRecord(row);

    final afterGross = account.cashKurus + (isBuy ? -gross : gross);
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
          Variable.withInt(qty),
          Variable.withInt(gross + commission),
        ],
        updates: {_db.positions},
      );
    } else {
      final changed = await _db.customUpdate(
        'UPDATE positions SET qty = qty - ?1, '
        'cost_basis_kurus = cost_basis_kurus - ?2 '
        'WHERE instrument_id = ?3 AND qty >= ?1',
        variables: [
          Variable.withInt(qty),
          Variable.withInt(
              removedCostKurus(held!.costBasisKurus, qty, held.qty)),
          Variable.withString(trade.instrumentId),
        ],
        updates: {_db.positions},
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

  /// Records a dividend on [qtyHeld] shares and pays it (section 7, step 4).
  /// Returns the amount, or null if this dividend is already recorded.
  /// [cashKurus] is the balance before it.
  ///
  /// Throws [TradeOverflow], before anything is written, if the amount or the
  /// new balance does not fit in int64.
  Future<int?> writeDividend({
    required String companyId,
    required int exMs,
    required int qtyHeld,
    required int perShareKurus,
    required int cashKurus,
  }) async {
    final amount = dividendKurus(qtyHeld, perShareKurus);
    final balance = checkedSum(cashKurus, amount);
    final payout = await _db.into(_db.dividendPayouts).insertReturningOrNull(
          DividendPayoutsCompanion.insert(
            companyId: companyId,
            exMs: exMs,
            status: amount > 0 ? 'paid' : 'skipped',
            qtyHeld: qtyHeld,
            amountPerShareKurus: perShareKurus,
            amountKurus: amount,
          ),
          onConflict: DoNothing(
              target: [_db.dividendPayouts.companyId, _db.dividendPayouts.exMs]),
        );
    if (payout == null) return null;
    if (amount > 0) {
      await _db.into(_db.cashLedger).insert(CashLedgerCompanion.insert(
            timeMs: exMs,
            kind: 'dividend',
            amountKurus: amount,
            balanceAfterKurus: balance,
            dividendId: Value(payout.id),
          ));
    }
    return amount;
  }

  // --------------------------------------------------------------- progress

  /// When and with how much the ledger was opened.
  Future<({int createdMs, int startingCashKurus})> readOpening() async {
    final meta = await _db.select(_db.meta).getSingle();
    return (
      createdMs: meta.createdMs,
      startingCashKurus: meta.startingCashKurus,
    );
  }

  /// All trades in the order in which they were written.
  Future<List<TradeRecord>> readTrades() async {
    final query = _db.select(_db.trades)
      ..orderBy([(t) => OrderingTerm.asc(t.id)]);
    return [for (final row in await query.get()) _tradeRecord(row)];
  }

  /// All cash rows as (time, balance after it), in the order in which they were
  /// written.
  Future<List<(int, int)>> readBalances() async {
    final rows = await _db
        .customSelect('SELECT time_ms, balance_after_kurus FROM cash_ledger '
            'ORDER BY id')
        .get();
    return [
      for (final QueryRow(:data) in rows)
        (data['time_ms'] as int, data['balance_after_kurus'] as int),
    ];
  }

  Future<int> readLevel() async =>
      (await _db.select(_db.progress).getSingle()).level;

  /// When [level] was reached; null for level 1 and those not reached.
  Future<int?> readAttainedMs(int level) async {
    final query = _db.select(_db.levelEvents)
      ..where((e) => e.level.equals(level));
    return (await query.getSingleOrNull())?.attainedMs;
  }

  /// Raises the level by one to [level]: first the title, then the level, as
  /// the triggers want it.
  Future<void> writeLevel(int level, int attainedMs) async {
    await _db.into(_db.levelEvents).insert(LevelEventsCompanion.insert(
        level: Value(level), attainedMs: attainedMs));
    await _db.customUpdate(
      'UPDATE progress SET level = ?',
      variables: [Variable.withInt(level)],
      updates: {_db.progress},
    );
  }

  Future<Map<String, int>> readLessonsDone() async => {
        for (final row in await _db.select(_db.lessonProgress).get())
          row.lessonId: row.completedMs,
      };

  Future<void> writeLessonDone(String id, int timeMs) =>
      _db.into(_db.lessonProgress).insert(
          LessonProgressCompanion.insert(lessonId: id, completedMs: timeMs),
          onConflict: DoNothing());

  Future<Set<String>> readPopupsSeen() async => {
        for (final row in await _db.select(_db.lessonPopups).get())
          row.lessonId,
      };

  Future<void> writePopupSeen(String id, int timeMs) =>
      _db.into(_db.lessonPopups).insert(
          LessonPopupsCompanion.insert(lessonId: id, seenMs: timeMs),
          onConflict: DoNothing());

  Future<Map<String, String>> readSettings() async => {
        for (final row in await _db.select(_db.settings).get())
          row.key: row.value,
      };

  Future<bool> hasTrade() async =>
      (await (_db.select(_db.trades)..limit(1)).get()).isNotEmpty;

  /// Whether the player bought or sold shares in that time; what a stop-loss
  /// or a fund order did does not count.
  Future<bool> hasOwnTrade({required int afterMs, required int untilMs}) async =>
      (await (_db.select(_db.trades)
                ..where((t) =>
                    t.source.equals(TradeSource.user.dbName) &
                    t.instrumentKind.equals(InstrumentKind.stock.dbName) &
                    t.timeMs.isBiggerThanValue(afterMs) &
                    t.timeMs.isSmallerOrEqualValue(untilMs))
                ..limit(1))
              .get())
          .isNotEmpty;

  /// The settings that are whole numbers.
  Future<Map<String, int>> readIntSettings() async => {
        for (final row in await _db.select(_db.settings).get())
          row.key: ?int.tryParse(row.value),
      };

  /// Stores [value] unless the setting already has one that is not lower.
  Future<void> raiseSetting(String key, int value) => _db.customUpdate(
        'INSERT INTO settings ("key", value) VALUES (?, ?) '
        'ON CONFLICT ("key") DO UPDATE SET value = excluded.value '
        'WHERE CAST(value AS INTEGER) < CAST(excluded.value AS INTEGER)',
        variables: [Variable.withString(key), Variable.withString('$value')],
        updates: {_db.settings},
      );

  /// Stores [value] whatever was there; null removes the setting.
  Future<void> writeSetting(String key, Object? value) async {
    if (value == null) {
      await (_db.delete(_db.settings)..where((s) => s.key.equals(key))).go();
    } else {
      await _db.into(_db.settings).insertOnConflictUpdate(
          SettingsCompanion.insert(key: key, value: '$value'));
    }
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

Movement _tradeMovement(TradeRecord t) {
  final isBuy = t.side == TradeSide.buy;
  return Movement(
    kind: switch (t.kind) {
      InstrumentKind.fund =>
        isBuy ? MovementKind.fundBuy : MovementKind.fundSale,
      InstrumentKind.stock when isBuy => MovementKind.stockBuy,
      InstrumentKind.stock => t.source == TradeSource.stopLoss
          ? MovementKind.stopSale
          : MovementKind.stockSale,
    },
    timeMs: t.timeMs,
    instrumentId: t.instrumentId,
    qty: t.qty,
    price: (t.priceKurus ?? t.navE4)!,
    cashKurus: (isBuy ? -t.grossKurus : t.grossKurus) - t.commissionKurus,
  );
}

Movement _dividendMovement(DividendPayoutRow row) => Movement(
      kind: MovementKind.dividend,
      timeMs: row.exMs,
      instrumentId: row.companyId,
      qty: row.qtyHeld,
      price: row.amountPerShareKurus,
      cashKurus: row.amountKurus,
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
