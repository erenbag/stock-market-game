/// What the market did to the account since the last visit, in time order
/// (docs/veri-modeli.md section 7): dividends, fund orders filled at a NAV and
/// triggered stop-losses.
///
/// Only published values are looked up; nothing after `untilMs` is returned,
/// although the files hold future data.
///
/// The caller's loop, in one transaction:
/// ```
/// after = EventKey.afterCursor(state.cursorMs)
/// while ((e = nextEvent(s, state, after: after, untilMs: target)) != null)
///   apply e, update state (not its cursorMs), after = e.key
/// new cursor = coveredUntilMs(s, state, untilMs: target)
/// ```
/// If target <= state.cursorMs there is nothing to do: do not start the loop.
/// A new cursor below the target means that prices are missing: events pending.
library;

import 'dart:math';

import '../data/market_snapshot.dart';
import '../data/schema.dart';
import 'account.dart';
import 'market_playback.dart';

/// The declaration order is the order of events at the same time.
enum MarketEventKind { dividend, fundFill, stop, end }

/// Total order of events: time, kind, then [companyId] (dividend) or [orderId].
class EventKey implements Comparable<EventKey> {
  const EventKey(this.timeMs, this.kind,
      {this.companyId = '', this.orderId = 0});

  /// Sorts after everything at [cursorMs]: "everything after the cursor".
  const EventKey.afterCursor(int cursorMs)
      : this(cursorMs, MarketEventKind.end);

  final int timeMs;
  final MarketEventKind kind;
  final String companyId;
  final int orderId;

  @override
  int compareTo(EventKey other) {
    var c = timeMs.compareTo(other.timeMs);
    if (c == 0) c = kind.index.compareTo(other.kind.index);
    if (c == 0) c = companyId.compareTo(other.companyId);
    if (c == 0) c = orderId.compareTo(other.orderId);
    return c;
  }
}

sealed class MarketEvent {
  const MarketEvent(this.timeMs);
  final int timeMs;
  EventKey get key;
}

/// [companyId] pays the shares held just before [timeMs]. The amount may be 0.
final class DividendDue extends MarketEvent {
  const DividendDue(super.timeMs,
      {required this.companyId, required this.amountPerShareKurus});
  final String companyId;
  final int amountPerShareKurus;

  @override
  EventKey get key =>
      EventKey(timeMs, MarketEventKind.dividend, companyId: companyId);
}

final class FundFillDue extends MarketEvent {
  const FundFillDue(super.timeMs, {required this.orderId, required this.navE4});
  final int orderId;
  final int navE4;

  @override
  EventKey get key =>
      EventKey(timeMs, MarketEventKind.fundFill, orderId: orderId);
}

final class StopHit extends MarketEvent {
  const StopHit(super.timeMs, {required this.orderId, required this.priceKurus});
  final int orderId;

  /// Never above the trigger price.
  final int priceKurus;

  @override
  EventKey get key => EventKey(timeMs, MarketEventKind.stop, orderId: orderId);
}

/// Smallest event with key > [after] and time <= [untilMs]; null if there is
/// none. Events behind a price gap ([coveredUntilMs]) are not returned.
///
/// [state] must contain the effect of every event up to [after], but still the
/// stored cursor: the candle rules depend on `state.cursorMs`.
MarketEvent? nextEvent(MarketSnapshot s, AccountState state,
    {required EventKey after, required int untilMs}) {
  MarketEvent? best;
  void offer(MarketEvent e) {
    if (e.timeMs > untilMs || e.key.compareTo(after) <= 0) return;
    if (best == null || e.key.compareTo(best!.key) < 0) best = e;
  }

  final held = {
    for (final p in state.positions)
      if (p.kind == InstrumentKind.stock && p.qty > 0) p.instrumentId,
  };
  for (final d in s.corporate.dividends) {
    if (held.contains(d.companyId)) {
      offer(DividendDue(d.exMs,
          companyId: d.companyId, amountPerShareKurus: d.amountPerShareKurus));
    }
  }

  for (final order in state.pendingFundOrders) {
    // Behind the cursor nothing can be written any more, so a NAV that was
    // published too late is passed over and the order takes the next one.
    final from = max(order.createdMs, state.cursorMs);
    final navs = s.funds.byFund[order.fundId] ?? const <(int, int)>[];
    for (final (navMs, navE4) in navs) {
      if (navMs > from) {
        offer(FundFillDue(navMs, orderId: order.id, navE4: navE4));
        break;
      }
    }
  }

  final history = _PriceHistory(s);
  var gap = false;
  for (final order in state.activeStops) {
    // Nothing later than the best event is needed, but a gap anywhere in its
    // market day can still hold it back: see [coveredUntilMs].
    final e = best;
    final needed = e == null
        ? untilMs
        : min(untilMs, MarketPlayback.marketDayStart(e.timeMs) + dayMs - 1);
    final found = history.scan(order,
        cursorMs: state.cursorMs,
        after: after,
        untilMs: untilMs,
        neededMs: needed);
    if (found.hit != null) offer(found.hit!);
    gap |= found.gap;
  }
  if (gap && best != null) {
    final limit = coveredUntilMs(s, state, untilMs: untilMs);
    // The smallest event is behind the limit, so all of them are.
    if (best!.timeMs > limit) return null;
  }
  return best;
}

/// How far events can be applied, never below the cursor: [untilMs], or, if an
/// active stop has no price somewhere in (cursor, untilMs], the last tick
/// before that gap. A candle that ends after [untilMs] is no price either: its
/// low may lie in the future.
///
/// Call it when [nextEvent] has returned null: a stop that has fired by then
/// no longer needs prices.
int coveredUntilMs(MarketSnapshot s, AccountState state,
    {required int untilMs}) {
  if (untilMs <= state.cursorMs) return state.cursorMs;
  final history = _PriceHistory(s);
  var limit = untilMs;
  while (true) {
    var next = limit;
    for (final order in state.activeStops) {
      next = min(next, history.coveredMs(order, state.cursorMs, limit));
    }
    next = max(next, state.cursorMs);
    // A lower limit can cut a candle of another stock, which then has to wait
    // as a whole; otherwise its low would be lost.
    if (next == limit) return limit;
    limit = next;
  }
}

/// Last published tick at or before [nowMs]: catch-up goes up to it. Null
/// without data.
int? catchUpTarget(MarketSnapshot s, int nowMs) =>
    MarketPlayback(s).lastTickMs(nowMs);

/// A stretch of one stock's history read from a single source.
class _Piece {
  const _Piece.ticks(this.lastMs, this.ticks) : candle = null;
  const _Piece.candle(this.lastMs, Candle this.candle) : ticks = null;

  /// Prices inside an entered day that only its daily candle has.
  const _Piece.unknown(this.lastMs)
      : ticks = null,
        candle = null;

  /// Time of its last tick.
  final int lastMs;
  final ({List<int> prices, int index, int stepMs})? ticks;
  final Candle? candle;

  /// Whether it can be used up to [untilMs]. Ticks can be cut there; anything
  /// else has to end by then.
  bool fits(int untilMs) => ticks != null || lastMs <= untilMs;
}

/// Reads each moment from the finest source that has it: ticks, hourly
/// candles, daily candles. Pieces follow each other without gap or overlap and
/// never cross the start of a market day (a tick window is cut there).
///
/// A candle at `tMs` holds the ticks tMs, tMs + tick, ..., tMs + size - tick;
/// the last one is the "last tick of the bucket". For 10 s ticks that is
/// tMs + 3 590 000 (1 h) and tMs + 86 390 000 (1 day). Tick windows consist of
/// whole hours. Candle lists are in time order, as published.
class _PriceHistory {
  _PriceHistory(this._s) : _playback = MarketPlayback(_s);

  final MarketSnapshot _s;
  final MarketPlayback _playback;
  late final int _tickMs = _s.manifest.tickSeconds * 1000;

  /// First tick after [t].
  int _nextTick(int t) => (t ~/ _tickMs + 1) * _tickMs;

  static Candle? _candleAt(List<Candle>? candles, int tMs) {
    if (candles == null) return null;
    var lo = 0;
    var hi = candles.length - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      final t = candles[mid].tMs;
      if (t == tMs) return candles[mid];
      if (t < tMs) {
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return null;
  }

  _Piece? _ticks(String id, int t) {
    final run = _playback.ticksFrom(id, t);
    if (run == null) return null;
    final windowLast = t + (run.prices.length - 1 - run.index) * run.stepMs;
    final dayLast = MarketPlayback.marketDayStart(t) + dayMs - _tickMs;
    return _Piece.ticks(min(windowLast, dayLast), run);
  }

  _Piece? _hour(String id, int t) {
    final c = _candleAt(_s.candles1h.byCompany[id], t - t % hourMs);
    return c == null ? null : _Piece.candle(c.tMs + hourMs - _tickMs, c);
  }

  _Piece? _day(String id, int t) {
    final c = _candleAt(
        _s.candles1d.byCompany[id], MarketPlayback.marketDayStart(t));
    return c == null ? null : _Piece.candle(c.tMs + dayMs - _tickMs, c);
  }

  /// Whether ticks and hourly candles have the whole market day, as far as
  /// data is published.
  bool _dayIsFine(String id, int dayStart) {
    final end = min(dayStart + dayMs, _playback.dataEndMs ?? dayStart + dayMs);
    var t = dayStart;
    while (t < end) {
      final piece = _ticks(id, t) ?? _hour(id, t);
      if (piece == null) return false;
      t = piece.lastMs + _tickMs;
    }
    return true;
  }

  /// The piece that starts at tick [t], null in a gap. A day entered at its
  /// start is read from its daily candle unless the finer sources have all of
  /// it; this does not depend on "now", so that two visits see the same pieces
  /// as one.
  _Piece? _pieceAt(String id, int t) {
    if (t == MarketPlayback.marketDayStart(t)) {
      final day = _day(id, t);
      if (day != null && !_dayIsFine(id, t)) return day;
    }
    final fine = _ticks(id, t) ?? _hour(id, t);
    if (fine != null) return fine;
    final day = _day(id, t);
    if (day == null) return null;
    // Entered in the middle, the daily candle only tells its close. Finer
    // prices later that day say more, so the stretch before them is given up.
    for (var h = t - t % hourMs + hourMs; h <= day.lastMs; h += hourMs) {
      if (_ticks(id, h) != null || _hour(id, h) != null) {
        return _Piece.unknown(h - _tickMs);
      }
    }
    return day;
  }

  /// Last tick up to [untilMs] such that [order] has every price until then.
  int coveredMs(StopOrder order, int cursorMs, int untilMs) {
    var t = _nextTick(max(cursorMs, order.createdMs));
    while (t <= untilMs) {
      final piece = _pieceAt(order.instrumentId, t);
      if (piece == null || !piece.fits(untilMs)) {
        return t - _tickMs;
      }
      t = piece.lastMs + _tickMs;
    }
    return untilMs;
  }

  /// First hit of [order] with key > [after], looking no further than the
  /// piece that contains [neededMs]. `gap`: a price is missing before that.
  ({StopHit? hit, bool gap}) scan(
    StopOrder order, {
    required int cursorMs,
    required EventKey after,
    required int untilMs,
    required int neededMs,
  }) {
    final id = order.instrumentId;
    var t = _nextTick(max(cursorMs, order.createdMs));
    // Days that are done can be skipped.
    t = max(t, MarketPlayback.marketDayStart(after.timeMs));
    while (t <= neededMs) {
      final piece = _pieceAt(id, t);
      if (piece == null || !piece.fits(untilMs)) {
        return (hit: null, gap: true);
      }
      final _Piece(:ticks, :candle, :lastMs) = piece;
      final hit = ticks != null
          ? _tickHit(order, ticks, t, min(lastMs, untilMs), after)
          : candle != null
              ? _candleHit(order, candle, lastMs, whole: t == candle.tMs)
              : null;
      if (hit != null && hit.key.compareTo(after) > 0) {
        return (hit: hit, gap: false);
      }
      t = piece.lastMs + _tickMs;
    }
    return (hit: null, gap: false);
  }

  static StopHit? _tickHit(
      StopOrder order,
      ({List<int> prices, int index, int stepMs}) run,
      int startMs,
      int lastMs,
      EventKey after) {
    final (:prices, :index, :stepMs) = run;
    final done = max(0, (after.timeMs - startMs) ~/ stepMs);
    for (var i = index + done; i < prices.length; i++) {
      final t = startMs + (i - index) * stepMs;
      if (t > lastMs) break;
      if (prices[i] <= order.triggerPriceKurus) {
        final hit = StopHit(t, orderId: order.id, priceKurus: prices[i]);
        if (hit.key.compareTo(after) > 0) return hit;
      }
    }
    return null;
  }

  /// [whole]: every tick of the candle is after the cursor and the order. If
  /// not, the low may be older than they are and only the close is certain.
  ///
  /// A whole candle does not tell the price of the tick that fired. The close
  /// counts too: a jump inside the candle would otherwise sell at the trigger,
  /// better than ticks do, and staying away would pay on average.
  static StopHit? _candleHit(StopOrder order, Candle c, int lastMs,
      {required bool whole}) {
    final trigger = order.triggerPriceKurus;
    final int price;
    if (!whole) {
      if (c.c > trigger) return null;
      price = c.c;
    } else {
      if (c.l > trigger) return null;
      price = min(min(c.o, trigger), c.c);
    }
    return StopHit(lastMs, orderId: order.id, priceKurus: price);
  }
}
