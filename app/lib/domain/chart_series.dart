/// Candle series for the chart, as of a given "now".
///
/// Completed candles come from the published files; the candle that contains
/// "now" is rebuilt from ticks so the future is never shown (ADR-0006).
library;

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
  all,
}

const int _minuteMs = 60000;

class ChartSeries {
  ChartSeries._();

  static List<Candle> build(
    MarketSnapshot s,
    String companyId,
    ChartPeriod period,
    int nowMs,
  ) {
    final playback = MarketPlayback(s);
    switch (period) {
      case ChartPeriod.day:
        return _fine(s, playback, s.candles1m, companyId, nowMs,
            bucketMs: _minuteMs, spanMs: dayMs);
      case ChartPeriod.week:
        return _fine(s, playback, s.candles1h, companyId, nowMs,
            bucketMs: hourMs, spanMs: 7 * dayMs);
      case ChartPeriod.month:
        return _fine(s, playback, s.candles1h, companyId, nowMs,
            bucketMs: hourMs, spanMs: 30 * dayMs);
      case ChartPeriod.all:
        return _all(s, playback, companyId, nowMs);
    }
  }

  /// The published NAVs of a fund in [period], oldest first, none after
  /// [nowMs]. There is one a day.
  static List<int> fundNavs(
      MarketSnapshot s, String fundId, ChartPeriod period, int nowMs) {
    final fromMs = switch (period) {
      ChartPeriod.day => nowMs - dayMs,
      ChartPeriod.week => nowMs - 7 * dayMs,
      ChartPeriod.month => nowMs - 30 * dayMs,
      ChartPeriod.all => null,
    };
    return [
      for (final (navMs, navE4) in MarketPlayback(s).navsUntil(fundId, nowMs))
        if (fromMs == null || navMs > fromMs) navE4,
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
