/// What the portfolio was worth at the close of each market day.
///
/// The ledger does not store it: it is rebuilt from the trades, the balances
/// and the published daily candles and NAVs. A close is final once the cursor is
/// past it; at the close itself it is not, because a trade in the same tick
/// still joins that day. So one look after a long absence sees the same final
/// closes as one every day.
library;

import 'dart:math';

import '../data/market_snapshot.dart';
import 'account.dart';
import 'market_playback.dart';
import 'portfolio_view.dart';

/// The portfolio at one market day close.
class DayClose {
  const DayClose({
    required this.closeMs,
    required this.totalKurus,
    required this.topStockKurus,
  });

  /// The last tick of the market day.
  final int closeMs;
  final int totalKurus;

  /// Value of the largest holding in one stock, 0 without stocks. A fund is
  /// not a single stock.
  final int topStockKurus;
}

/// Completed market days whose close is in ([afterMs], [cursorMs]], oldest
/// first. A day without the price of something held then is left out, and so
/// are days that closed before the first row of [cash] and days whose close
/// lies past the published ticks.
///
/// [trades] and [cash], as (time, balance after it), are all rows in ledger
/// order, in which time never goes back. Trades at the close itself belong to
/// that day. The caller has applied the market events up to [cursorMs].
List<DayClose> dayCloses({
  required MarketSnapshot snapshot,
  required List<TradeRecord> trades,
  required List<(int, int)> cash,
  required int afterMs,
  required int cursorMs,
}) {
  if (cash.isEmpty) return const [];
  final playback = MarketPlayback(snapshot);
  final tickMs = snapshot.manifest.tickSeconds * 1000;
  // The daily candle of a day that is only partly published has a close that
  // still moves. That matters when these files are older than the cursor.
  final untilMs = min(cursorMs, (playback.dataEndMs ?? cursorMs + 1) - 1);

  final closesByCompany = <String, Map<int, int>>{};
  int? closeOf(String companyId, int dayStart) =>
      (closesByCompany[companyId] ??= {
        for (final c in snapshot.candles1d.byCompany[companyId] ?? const [])
          c.tMs: c.c,
      })[dayStart];

  final out = <DayClose>[];
  final held = <String, (InstrumentKind, int)>{};
  var nextTrade = 0;
  var nextCash = 0;
  var dayStart = MarketPlayback.marketDayStart(max(afterMs, cash.first.$1));
  for (;; dayStart += dayMs) {
    final closeMs = dayStart + dayMs - tickMs;
    if (closeMs > untilMs) return out;
    for (;
        nextTrade < trades.length && trades[nextTrade].timeMs <= closeMs;
        nextTrade++) {
      final TradeRecord(:instrumentId, :kind, :side, :qty) = trades[nextTrade];
      final before = held[instrumentId]?.$2 ?? 0;
      final after = side == TradeSide.buy ? before + qty : before - qty;
      if (after == 0) {
        held.remove(instrumentId);
      } else {
        held[instrumentId] = (kind, after);
      }
    }
    while (nextCash < cash.length && cash[nextCash].$1 <= closeMs) {
      nextCash++;
    }
    if (closeMs <= afterMs || nextCash == 0) continue;

    final prices = <String, int>{};
    final navs = <String, int>{};
    for (final MapEntry(key: id, value: (kind, _)) in held.entries) {
      switch (kind) {
        case InstrumentKind.stock:
          if (closeOf(id, dayStart) case final close?) prices[id] = close;
        case InstrumentKind.fund:
          if (playback.navAt(id, closeMs) case final nav?) navs[id] = nav;
      }
    }
    final view = PortfolioView.build(
        _accountAt(closeMs, cash[nextCash - 1].$2, held), prices, navs);
    final total = view.totalKurus;
    if (total == null) continue;
    out.add(DayClose(
      closeMs: closeMs,
      totalKurus: total,
      topStockKurus: [
        for (final line in view.lines)
          if (line.position.kind == InstrumentKind.stock) line.valueKurus ?? 0,
      ].fold(0, max),
    ));
  }
}

/// Just enough of the account to value it: what the holdings cost and which
/// orders were open changes neither the total nor the value of a holding.
AccountState _accountAt(
        int nowMs, int cashKurus, Map<String, (InstrumentKind, int)> held) =>
    AccountState(
      cashKurus: cashKurus,
      positions: [
        for (final MapEntry(key: id, value: (kind, qty)) in held.entries)
          Position(instrumentId: id, kind: kind, qty: qty, costBasisKurus: 0),
      ],
      activeStops: const [],
      pendingFundOrders: const [],
      cursorMs: nowMs,
      startingCashKurus: 0,
    );
