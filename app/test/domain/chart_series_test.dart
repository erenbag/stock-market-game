import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/domain/chart_series.dart';
import 'package:stockgame/domain/market_playback.dart';

import '../support/fixture_site.dart';
import '../support/fixture_snapshot.dart';
import '../support/hand_snapshot.dart';

const int minute = 60000;
const int hour = 3600000;
const int day = 86400000;

Candle c(int t, int o, int h, int l, int cl) =>
    Candle(tMs: t, o: o, h: h, l: l, c: cl);

void main() {
  group('partial current minute (hand-made)', () {
    const w = 1798761600000; // aligned to minute, hour and day
    final prices = List<int>.generate(60, (i) => 100 + i);
    // Ticks 12..15 are the current minute [w+120s, w+180s) up to now.
    // now = w + 143s -> tick 14.
    final p = List<int>.of(prices)
      ..[12] = 500
      ..[13] = 900
      ..[14] = 300
      ..[15] = 9999; // after now: must not appear
    final snap = handSnapshot(
      windows: [TickWindow(startMs: w, stepMs: 10000, prices: {'A': p})],
      c1m: {
        'A': [
          c(w, 1, 2, 1, 2),
          c(w + minute, 3, 4, 3, 4),
          c(w + 2 * minute, 777, 888, 666, 555), // file candle holding the future
          c(w + 3 * minute, 5, 6, 5, 6),
        ],
      },
    );

    test('o is the bucket-start tick, c the tick at now, h/l in between', () {
      final s = ChartSeries.build(snap, 'A', ChartPeriod.day, w + 143000);
      final last = s.last;
      expect(last.tMs, w + 2 * minute);
      expect(last.o, 500);
      expect(last.h, 900);
      expect(last.l, 300);
      expect(last.c, 300);
    });

    test('completed candles precede it; future candles are excluded', () {
      final s = ChartSeries.build(snap, 'A', ChartPeriod.day, w + 143000);
      expect(s.map((e) => e.tMs).toList(), [w, w + minute, w + 2 * minute]);
    });

    test('a tick exactly at now is included, the one after is not', () {
      final s = ChartSeries.build(snap, 'A', ChartPeriod.day, w + 150000);
      expect(s.last.c, 9999);
      expect(s.last.h, 9999);
    });

    test('unknown company gives an empty series', () {
      expect(ChartSeries.build(snap, 'ZZZ', ChartPeriod.day, w + 143000), isEmpty);
    });
  });

  group('all: partial market day (hand-made)', () {
    const d = 1798837200000; // market day start, 21:00 UTC
    final n = 3 * 360;
    final prices = List<int>.generate(n, (i) => 1000 + (i * 37) % 200);
    // now = d + 2h + 30m + 5s -> tick index 2*360 + 180 + 0 (5s floors to idx).
    const now = d + 2 * hour + 30 * minute + 5000;
    final nowIdx = (now - d) ~/ 10000;
    final hourStartIdx = 2 * 360;
    final snap = handSnapshot(
      windows: [TickWindow(startMs: d, stepMs: 10000, prices: {'A': prices})],
      c1h: {
        'A': [
          c(d, 1000, 1300, 900, 1100),
          c(d + hour, 1100, 1500, 1050, 1200),
          c(d + 2 * hour, 1, 2, 1, 2), // holds the future: must be replaced
        ],
      },
      c1d: {
        'A': [
          c(d - day, 800, 900, 700, 850),
          c(d, 1, 2, 1, 2), // holds the future: must be replaced
        ],
      },
    );

    test('day candle is built from completed hours and current-hour ticks', () {
      final s = ChartSeries.build(snap, 'A', ChartPeriod.all, now);
      expect(s.map((e) => e.tMs).toList(), [d - day, d]);
      final hourTicks = prices.sublist(hourStartIdx, nowIdx + 1);
      final hMax = hourTicks.reduce((a, b) => a > b ? a : b);
      final hMin = hourTicks.reduce((a, b) => a < b ? a : b);
      final cd = s.last;
      expect(cd.o, 1000);
      expect(cd.c, prices[nowIdx]);
      expect(cd.h, hMax > 1500 ? hMax : 1500);
      expect(cd.l, hMin < 900 ? hMin : 900);
    });

    test('at the day start the partial candle is a single tick', () {
      final s = ChartSeries.build(snap, 'A', ChartPeriod.all, d);
      expect(s.last, isA<Candle>());
      expect(s.last.tMs, d);
      expect(s.last.o, prices[0]);
      expect(s.last.c, prices[0]);
      expect(s.last.h, prices[0]);
      expect(s.last.l, prices[0]);
    });
  });

  group('stale data omits the partial bucket', () {
    const w = 1798761600000;
    final snap = handSnapshot(
      windows: [
        TickWindow(startMs: w, stepMs: 10000, prices: {
          'A': List<int>.filled(30, 100),
        }),
      ],
      c1m: {
        'A': [c(w, 1, 2, 1, 2), c(w + minute, 3, 4, 3, 4)],
      },
    );

    test('now past the last window', () {
      // Window ends w + 300s. now = w + 10 min.
      final s = ChartSeries.build(snap, 'A', ChartPeriod.day, w + 10 * minute);
      expect(s.map((e) => e.tMs).toList(), [w, w + minute]);
    });
  });

  group('fixture properties for every period', () {
    final snap = fixtureSnapshot();
    final id = snap.universe.companies.first.id;
    final ids = [for (final co in snap.universe.companies) co.id];
    final now0 = FixtureSite.nowMs;
    final nows = [now0, now0 + 3 * hour + 17000, now0 - 5 * hour - 3000];
    final playback = MarketPlayback(snap);

    for (final p in ChartPeriod.values) {
      test('$p', () {
        for (final now in nows) {
          for (final cid in ids) {
            final s = ChartSeries.build(snap, cid, p, now);
            expect(s, isNotEmpty, reason: '$cid $p $now');
            for (var i = 0; i < s.length; i++) {
              final k = s[i];
              expect(k.tMs <= now, isTrue);
              if (i > 0) expect(k.tMs > s[i - 1].tMs, isTrue);
              final hi = k.o > k.c ? k.o : k.c;
              final lo = k.o < k.c ? k.o : k.c;
              expect(k.h >= hi && k.l <= lo && k.l <= k.h, isTrue);
            }
            // The newest point ends at the price now.
            expect(s.last.c, playback.priceAt(cid, now), reason: '$cid $p');
          }
        }
      });
    }

    test('ranges', () {
      final now = now0;
      final day1 = ChartSeries.build(snap, id, ChartPeriod.day, now);
      expect(day1.every((k) => k.tMs >= now - day), isTrue);
      final week = ChartSeries.build(snap, id, ChartPeriod.week, now);
      expect(week.every((k) => k.tMs >= now - 7 * day), isTrue);
      final month = ChartSeries.build(snap, id, ChartPeriod.month, now);
      expect(month.every((k) => k.tMs >= now - 30 * day), isTrue);
      final all = ChartSeries.build(snap, id, ChartPeriod.all, now);
      final days = snap.candles1d.byCompany[id]!
          .where((k) => k.tMs + day <= now)
          .length;
      expect(all.length, days + 1);
      expect(all.last.tMs, playback.marketDayStartMs(now));
    });
  });

  test('fund chart: known NAVs of the last 7 or 30 days, or all', () {
    const day = 86400000;
    const now = 100 * day;
    final s = handSnapshot(navs: {
      'F': [for (var i = 1; i <= 102; i++) (i * day, i)],
    });
    List<int> build(ChartPeriod p) => ChartSeries.fundNavs(s, 'F', p, now);
    expect(build(ChartPeriod.week), [94, 95, 96, 97, 98, 99, 100]);
    expect(build(ChartPeriod.month), hasLength(30));
    expect(build(ChartPeriod.month).first, 71);
    expect(build(ChartPeriod.month).last, 100);
    expect(build(ChartPeriod.all), hasLength(100));
    expect(ChartSeries.fundNavs(s, 'G', ChartPeriod.all, now), isEmpty);
  });

  group('columns of candles', () {
    // Open 100, high 200 + i, low 50 - i % 7, close 101 + i.
    List<Candle> run(int count, int step, {int from = 0}) => [
          for (var i = 0; i < count; i++)
            c(from + i * step, 100 + i, 200 + i, 50 - i % 7, 101 + i),
        ];

    test('300 candles into 150 columns are pairs', () {
      final candles = [
        c(0, 100, 120, 90, 110),
        c(hour, 110, 150, 105, 108),
        c(2 * hour, 108, 109, 60, 70),
        c(3 * hour, 70, 80, 65, 75),
        for (var i = 4; i < 300; i++) c(i * hour, 75, 76, 74, 75),
      ];
      expect(candlesPerColumn(300, 150, ChartPeriod.month), 2);
      final merged = mergeCandles(candles, 2, ChartPeriod.month);
      expect(merged, hasLength(150));
      expect((merged[0].tMs, merged[0].o, merged[0].h, merged[0].l, merged[0].c),
          (0, 100, 150, 90, 108));
      expect((merged[1].o, merged[1].h, merged[1].l, merged[1].c),
          (108, 109, 60, 75));
    });

    test('30 days on a phone 360 dp wide: 41 columns fit, one is 18 hours', () {
      expect(candlesPerColumn(720, 41, ChartPeriod.month), 18);
      final merged = mergeCandles(run(720, hour), 18, ChartPeriod.month);
      expect(merged, hasLength(40));
      // Candles 0 to 17, and 702 to 719.
      expect((merged.first.o, merged.first.h, merged.first.l, merged.first.c),
          (100, 217, 44, 118));
      expect((merged.last.o, merged.last.h, merged.last.c), (802, 919, 820));
    });

    test('the other periods, and a screen 320 dp wide', () {
      expect(candlesPerColumn(1440, 41, ChartPeriod.day), 36);
      expect(candlesPerColumn(168, 41, ChartPeriod.week), 5);
      expect(candlesPerColumn(365, 41, ChartPeriod.all), 9);
      expect(candlesPerColumn(41, 41, ChartPeriod.all), 1);
      expect(candlesPerColumn(42, 41, ChartPeriod.all), 2);
      expect(candlesPerColumn(720, 36, ChartPeriod.month), 20);
    });

    test('the candle that has just begun does not change the columns', () {
      expect(candlesPerColumn(721, 36, ChartPeriod.month), 20);
      expect(candlesPerColumn(169, 42, ChartPeriod.week), 4);
      expect(candlesPerColumn(1441, 36, ChartPeriod.day), 40);
    });

    test('a candle stays in its column when the chart moves on', () {
      final before = mergeCandles(run(8, hour), 4, ChartPeriod.week);
      expect(before.map((k) => k.tMs), [0, 4 * hour]);
      // An hour later the first one has left and another has come.
      final all = run(9, hour);
      final after = mergeCandles(all.sublist(1), 4, ChartPeriod.week);
      expect(after.map((k) => k.tMs), [hour, 4 * hour, 8 * hour]);
      expect((after[1].o, after[1].h, after[1].l, after[1].c),
          (before[1].o, before[1].h, before[1].l, before[1].c));
    });

    test('a column ends at its last candle', () {
      expect(columnEnds(run(8, hour, from: 3 * hour), 4, ChartPeriod.week),
          [0, 4, 7]);
      expect(columnEnds(run(3, hour), 1, ChartPeriod.week), [0, 1, 2]);
      expect(columnEnds(const [], 4, ChartPeriod.week), isEmpty);
      expect(mergeCandles(const [], 4, ChartPeriod.week), isEmpty);
    });
  });
}
