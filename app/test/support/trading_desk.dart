import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/data/ledger/ledger_database.dart';
import 'package:stockgame/data/ledger/ledger_store.dart';
import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/domain/catch_up_result.dart';

import 'ledger_harness.dart';

/// 2027-01-01 12:00:00 UTC, a tick; ledgers of these tests start here.
const noon = 1798804800000;

/// 2027-01-01 21:00:00 UTC, the first NAV after [noon].
const nav1 = 1798837200000;

/// 2027-01-02 21:00:00 UTC, the NAV after [nav1].
const nav2 = 1798923600000;

/// 10-second ticks from [start].
TickWindow ticksFrom(int start, Map<String, List<int>> prices) =>
    TickWindow(startMs: start, stepMs: 10000, prices: prices);

/// Announced two days before [exMs], like the published ones.
DividendRecord dividend(int exMs, int amount, {String company = 'C1'}) =>
    DividendRecord(
        companyId: company,
        announceMs: exMs - 172800000,
        exMs: exMs,
        amountPerShareKurus: amount);

Matcher rejectedWith(TradeError error) =>
    isA<OrderRejected>().having((r) => r.error, 'error', error);

/// Sends orders to a [LedgerStore]; [market] is what the app has downloaded.
/// The player is at level 3, where nothing is locked, unless told otherwise.
class TradingDesk {
  TradingDesk(this.db, this.market) : store = LedgerStore(db);

  static Future<TradingDesk> inMemory(MarketSnapshot market,
          {int level = 3}) async =>
      TradingDesk(await openMemoryLedger(marketMs: noon, level: level), market);

  /// On a background isolate, like the app's database.
  static Future<TradingDesk> onFile(TempLedger temp, MarketSnapshot market,
      {int startMs = noon}) async {
    final db = await temp.open();
    await db.ensureInitialized(marketMs: startMs);
    await raiseLevel(db, 3);
    return TradingDesk(db, market);
  }

  final LedgerDatabase db;
  final LedgerStore store;
  MarketSnapshot market;
  var _orders = 0;

  String _id(String? id) => id ?? 'order-${++_orders}';

  Future<OrderResult> buy(int qty,
          {String company = 'C1', int at = noon, String? id}) =>
      _trade(TradeSide.buy, qty, company, at, id);

  Future<OrderResult> sell(int qty,
          {String company = 'C1', int at = noon, String? id}) =>
      _trade(TradeSide.sell, qty, company, at, id);

  Future<OrderResult> _trade(
          TradeSide side, int qty, String company, int at, String? id) =>
      store.tradeStock(
          clientOrderId: _id(id),
          companyId: company,
          side: side,
          qty: qty,
          snapshot: market,
          nowMs: at);

  Future<OrderResult> stop(int qty, int trigger,
          {String company = 'C1', int at = noon, String? id}) =>
      store.placeStop(
          clientOrderId: _id(id),
          companyId: company,
          qty: qty,
          triggerKurus: trigger,
          snapshot: market,
          nowMs: at);

  Future<OrderResult> buyFund(int amount,
          {String fund = 'F1', int at = noon, String? id}) =>
      store.placeFundOrder(
          clientOrderId: _id(id),
          fundId: fund,
          side: TradeSide.buy,
          amountKurus: amount,
          snapshot: market,
          nowMs: at);

  Future<OrderResult> sellFund(int units,
          {String fund = 'F1', int at = noon, String? id}) =>
      store.placeFundOrder(
          clientOrderId: _id(id),
          fundId: fund,
          side: TradeSide.sell,
          units: units,
          snapshot: market,
          nowMs: at);

  Future<OrderResult> cancelStop(int id, {int at = noon}) =>
      store.cancelStop(id: id, snapshot: market, nowMs: at);

  Future<OrderResult> cancelFund(int id, {int at = noon}) =>
      store.cancelFundOrder(id: id, snapshot: market, nowMs: at);

  Future<CatchUpResult> catchUp(int nowMs) => store.catchUp(market, nowMs);

  Future<int> cash() async => (await store.load()).cashKurus;
  Future<int> cursor() async => (await store.load()).cursorMs;

  /// (status, closed_ms) of every row of `stop_orders` or `fund_orders`.
  Future<List<(Object?, Object?)>> orders(String table) async => [
        for (final row
            in await db.rows('SELECT status, closed_ms FROM $table ORDER BY id'))
          (row['status'], row['closed_ms']),
      ];

  /// Every row the store writes.
  Future<List<Object?>> everything() async => [
        for (final table in [
          'trades', 'cash_ledger', 'positions', 'market_cursor', //
          'stop_orders', 'fund_orders', 'dividend_payouts',
        ])
          await db.rows('SELECT * FROM $table ORDER BY 1'),
      ];
}

/// An event as text, for lists of expected events: time after [noon] in
/// seconds, then what happened.
String describeApplied(AppliedEvent e) {
  final at = (e.timeMs - noon) ~/ 1000;
  return switch (e) {
    DividendApplied() =>
      '$at ${e.companyId} pays ${e.qtyHeld} x ${e.amountPerShareKurus} = '
          '${e.amountKurus}',
    FundOrderFilled(:final order, :final trade) =>
      '$at fund ${order.id} ${order.status.name}: ${trade.side.name} '
          '${trade.qty} for ${trade.grossKurus}',
    FundOrderVoided(:final order) => '$at fund ${order.id} ${order.status.name}',
    StopSold(:final order, :final trade) =>
      '$at stop ${order.id} ${order.status.name}: ${trade.qty} at '
          '${trade.priceKurus}',
    StopVoided(:final order) => '$at stop ${order.id} ${order.status.name}',
  };
}
