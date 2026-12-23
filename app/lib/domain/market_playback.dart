/// Pure Dart view of a [MarketSnapshot] at a given "now".
///
/// "Now" always comes from the caller (the server clock); nothing here reads
/// the device clock. No price is computed: values are only looked up.
library;

import '../config/game_config.g.dart';
import '../data/market_snapshot.dart';
import '../data/schema.dart';

const int hourMs = 3600000;
const int dayMs = 86400000;

enum PlaybackStatus { live, stale }

class MarketPlayback {
  MarketPlayback(this.snapshot);

  final MarketSnapshot snapshot;

  /// Start of the market day containing [nowMs] (same rule as the engine's
  /// `market_day_start_ms`).
  int marketDayStartMs(int nowMs) => marketDayStart(nowMs);

  static int marketDayStart(int nowMs) {
    const offset = GameConfig.marketDayStartUtcHour * hourMs;
    return nowMs - (nowMs - offset) % dayMs;
  }

  /// End of [w] (exclusive); every company has the same number of ticks.
  static int _windowEnd(TickWindow w) {
    final n = w.prices.values.isEmpty ? 0 : w.prices.values.first.length;
    return w.startMs + n * w.stepMs;
  }

  /// Index of the last window starting at or before [t], or -1.
  int _windowIndex(int t) {
    final ws = snapshot.windows;
    var lo = 0;
    var hi = ws.length - 1;
    var found = -1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (ws[mid].startMs <= t) {
        found = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return found;
  }

  /// Index of the step of [w] that contains [t]; [t] is not before the window.
  static int _tickIndex(TickWindow w, int t) => (t - w.startMs) ~/ w.stepMs;

  /// The price (kurus) at [nowMs]: the tick that is current at that time.
  /// Before the first window it is null; after the last it stays at the last
  /// price. Unknown companies give null.
  int? priceAt(String companyId, int nowMs) {
    final k = _windowIndex(nowMs);
    if (k < 0) return null;
    final w = snapshot.windows[k];
    final series = w.prices[companyId];
    if (series == null || series.isEmpty) return null;
    final i = _tickIndex(w, nowMs);
    return i < series.length ? series[i] : series.last;
  }

  /// Time of the published tick that covers [nowMs], null outside the windows.
  /// Unlike [priceAt] it does not hold the last tick once the data has ended:
  /// trades need a tick that is really there. `priceAt` at the returned time is
  /// that tick's price.
  int? coveringTickMs(int nowMs) {
    final k = _windowIndex(nowMs);
    if (k < 0) return null;
    final w = snapshot.windows[k];
    if (nowMs >= _windowEnd(w)) return null;
    return w.startMs + _tickIndex(w, nowMs) * w.stepMs;
  }

  /// Time of the last published tick at or before [nowMs]; after the data has
  /// ended, or in a hole between windows, the last one before it. Null when
  /// there is none.
  int? lastTickMs(int nowMs) {
    for (var k = _windowIndex(nowMs); k >= 0; k--) {
      final w = snapshot.windows[k];
      final end = _windowEnd(w);
      if (end == w.startMs) continue; // no prices in it
      return nowMs < end
          ? w.startMs + _tickIndex(w, nowMs) * w.stepMs
          : end - w.stepMs;
    }
    return null;
  }

  /// The published prices of [companyId] from the tick that covers [atMs] to
  /// the end of its window: `prices[index]` is that tick, one tick lasts
  /// `stepMs`. Null when no tick of the company covers [atMs].
  ({List<int> prices, int index, int stepMs})? ticksFrom(
      String companyId, int atMs) {
    final k = _windowIndex(atMs);
    if (k < 0) return null;
    final w = snapshot.windows[k];
    final series = w.prices[companyId];
    final i = _tickIndex(w, atMs);
    if (series == null || i >= series.length) return null;
    return (prices: series, index: i, stepMs: w.stepMs);
  }

  /// The NAVs of [fundId] at or before [nowMs], oldest first, as (time, TL x
  /// 10^4). The file also has the next one, which must not be shown.
  List<(int, int)> navsUntil(String fundId, int nowMs) => [
        ...(snapshot.funds.byFund[fundId] ?? const <(int, int)>[])
            .takeWhile((nav) => nav.$1 <= nowMs),
      ];

  /// The last NAV (TL x 10^4) of [fundId] at or before [nowMs]; null if there
  /// is none yet.
  int? navAt(String fundId, int nowMs) =>
      navsUntil(fundId, nowMs).lastOrNull?.$2;

  /// Change of the NAV at [nowMs] since the one before it, in basis points like
  /// [changeTodayBp]. Null for the first NAV.
  int? navChangeBp(String fundId, int nowMs) {
    final navs = navsUntil(fundId, nowMs);
    if (navs.length < 2) return null;
    return _changeBp(navs.last.$2, navs[navs.length - 2].$2);
  }

  /// Time of the first NAV after [ms]: one is due at the start of every market
  /// day. At exactly that time it is the one of the next day.
  static int nextNavMs(int ms) => marketDayStart(ms) + dayMs;

  /// Every tick price of [companyId] whose time is in (fromMs, toMs], in
  /// order. Only ticks that exist in the windows are returned.
  List<int> ticksAfter(String companyId, int fromMs, int toMs) {
    final out = <int>[];
    for (final w in snapshot.windows) {
      final series = w.prices[companyId];
      if (series == null || series.isEmpty) continue;
      // First index with time > fromMs, last index with time <= toMs.
      final first = fromMs < w.startMs ? 0 : (fromMs - w.startMs) ~/ w.stepMs + 1;
      if (toMs < w.startMs) continue;
      var last = (toMs - w.startMs) ~/ w.stepMs;
      if (last >= series.length) last = series.length - 1;
      for (var i = first; i <= last; i++) {
        out.add(series[i]);
      }
    }
    return out;
  }

  /// End of the data the user can see (exclusive); null without windows.
  int? get dataEndMs {
    final ws = snapshot.windows;
    return ws.isEmpty ? null : _windowEnd(ws.last);
  }

  /// `live` while the last window still covers [nowMs]; `stale` once the data
  /// has run out. With no windows there is no data yet, which is not stale.
  PlaybackStatus status(int nowMs) {
    final ws = snapshot.windows;
    if (ws.isEmpty) return PlaybackStatus.live;
    return nowMs >= _windowEnd(ws.last)
        ? PlaybackStatus.stale
        : PlaybackStatus.live;
  }

  /// Change since the previous market day's close, in basis points (integer,
  /// rounded to nearest, half away from zero). Null without a price, without
  /// a reference close, or when the reference is 0.
  int? changeTodayBp(String companyId, int nowMs) {
    final price = priceAt(companyId, nowMs);
    if (price == null) return null;
    final dayStart = marketDayStart(nowMs);
    final candles = snapshot.candles1d.byCompany[companyId];
    if (candles == null) return null;
    int? ref;
    for (final c in candles) {
      if (c.tMs < dayStart) {
        ref = c.c;
      } else {
        break;
      }
    }
    return ref == null ? null : _changeBp(price, ref);
  }

  static int? _changeBp(int value, int ref) {
    if (ref == 0) return null;
    final num = (value - ref) * 10000;
    final q = (num.abs() * 2 + ref) ~/ (2 * ref);
    return num < 0 ? -q : q;
  }
}
