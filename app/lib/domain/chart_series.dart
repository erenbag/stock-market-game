/// Candle series for the chart, as of a given "now".
///
/// Completed candles come from the published files; the candle that contains
/// "now" is rebuilt from ticks so the future is never shown (ADR-0006).
library;

import 'dart:math';

import '../data/market_snapshot.dart';
import '../data/schema.dart';
import 'market_playback.dart';

enum ChartPeriod {
  /// 1-minute candles over the last 24 hours.
  day,

  /// 1-hour candles over the last 7 days.
  week,

  /// 1-hour candles over the last 30 days.
  month,

  /// 1-day candles (market days), all of them.
  all;

  /// Length of one candle.
  int get candleMs => switch (this) {
        day => _minuteMs,
        week || month => hourMs,
        all => dayMs,
      };

  /// How far back it reaches; null for everything.
  int? get spanMs => switch (this) {
        day => dayMs,
        week => 7 * dayMs,
        month => 30 * dayMs,
        all => null,
      };
}

const int _minuteMs = 60000;

/// How many of [count] candles of [period] share a column if at most
/// [maxColumns] fit next to each other.
///
/// Right after a new candle has begun the series has one more than usual. That
/// one does not count, or the columns would change for a moment.
int candlesPerColumn(int count, int maxColumns, ChartPeriod period) {
  final spanMs = period.spanMs;
  final usual = spanMs == null ? count : min(count, spanMs ~/ period.candleMs);
  return max(1, (usual / maxColumns).ceil());
}

/// Index of the last candle of every column of [perColumn] candles.
///
/// The columns begin at fixed times, so a candle stays in its column while the
/// chart moves on. The first and the last one may therefore hold fewer.
List<int> columnEnds(List<Candle> candles, int perColumn, ChartPeriod period) {
  final columnMs = perColumn * period.candleMs;
  return [
    for (var i = 0; i < candles.length; i++)
      if (i == candles.length - 1 ||
          candles[i].tMs ~/ columnMs != candles[i + 1].tMs ~/ columnMs)
        i,
  ];
}

/// One candle for each column: the first open, the highest high, the lowest low
/// and the last close.
List<Candle> mergeCandles(
    List<Candle> candles, int perColumn, ChartPeriod period) {
  final out = <Candle>[];
  var start = 0;
  for (final end in columnEnds(candles, perColumn, period)) {
    var h = candles[start].h;
    var l = candles[start].l;
    for (var i = start + 1; i <= end; i++) {
      h = max(h, candles[i].h);
      l = min(l, candles[i].l);
    }
    out.add(Candle(
        tMs: candles[start].tMs,
        o: candles[start].o,
        h: h,
        l: l,
        c: candles[end].c));
    start = end + 1;
  }
  return out;
}

class ChartSeries {
  ChartSeries._();

  static List<Candle> build(
    MarketSnapshot s,
    String companyId,
    ChartPeriod period,
    int nowMs,
  ) {
    final playback = MarketPlayback(s);
    final spanMs = period.spanMs;
    if (spanMs == null) return _all(s, playback, companyId, nowMs);
    return _fine(s, playback,
        period == ChartPeriod.day ? s.candles1m : s.candles1h, companyId, nowMs,
        bucketMs: period.candleMs, spanMs: spanMs);
  }

  /// The published NAVs of a fund in [period], oldest first, none after
  /// [nowMs]. There is one a day.
  static List<int> fundNavs(
      MarketSnapshot s, String fundId, ChartPeriod period, int nowMs) {
    final spanMs = period.spanMs;
    return [
      for (final (navMs, navE4) in MarketPlayback(s).navsUntil(fundId, nowMs))
        if (spanMs == null || navMs > nowMs - spanMs) navE4,
    ];
  }

  static List<Candle> _completed(
    Candles source,
    String id,
    int nowMs,
    int bucketMs, {
    int fromMs = 0,
  }) {
    final rows = source.byCompany[id];
    if (rows == null) return [];
    return [
      for (final c in rows)
        if (c.tMs >= fromMs && c.tMs + bucketMs <= nowMs) c,
    ];
  }

  static List<Candle> _fine(
    MarketSnapshot s,
    MarketPlayback playback,
    Candles source,
    String id,
    int nowMs, {
    required int bucketMs,
    required int spanMs,
  }) {
    final out = _completed(source, id, nowMs, bucketMs, fromMs: nowMs - spanMs);
    final partial = _partial(playback, id, nowMs, bucketMs);
    if (partial != null) out.add(partial);
    return out;
  }

  static List<Candle> _all(
    MarketSnapshot s,
    MarketPlayback playback,
    String id,
    int nowMs,
  ) {
    final out = _completed(s.candles1d, id, nowMs, dayMs);
    final dayStart = playback.marketDayStartMs(nowMs);
    final hours = _completed(s.candles1h, id, nowMs, hourMs, fromMs: dayStart);
    final current = _partial(playback, id, nowMs, hourMs);
    if (current == null) return out; // stale: no ticks cover now
    final parts = [...hours, current];
    var h = parts.first.h;
    var l = parts.first.l;
    for (final c in parts) {
      if (c.h > h) h = c.h;
      if (c.l < l) l = c.l;
    }
    out.add(Candle(
      tMs: dayStart,
      o: parts.first.o,
      h: h,
      l: l,
      c: parts.last.c,
    ));
    return out;
  }

  /// The candle of the bucket containing [nowMs], built from ticks up to and
  /// including the tick current at [nowMs]. Null when no tick covers now.
  static Candle? _partial(
    MarketPlayback playback,
    String id,
    int nowMs,
    int bucketMs,
  ) {
    if (playback.status(nowMs) == PlaybackStatus.stale) return null;
    final start = nowMs - nowMs % bucketMs;
    final samples = <int>[];
    final carried = playback.priceAt(id, start);
    if (carried != null) samples.add(carried);
    samples.addAll(playback.ticksAfter(id, start, nowMs));
    if (samples.isEmpty) return null;
    var h = samples.first;
    var l = samples.first;
    for (final p in samples) {
      if (p > h) h = p;
      if (p < l) l = p;
    }
    return Candle(tMs: start, o: samples.first, h: h, l: l, c: samples.last);
  }
}
