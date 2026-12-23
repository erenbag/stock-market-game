import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/domain/market_playback.dart';

import '../support/fixture_site.dart';
import '../support/fixture_snapshot.dart';
import '../support/hand_snapshot.dart';

const int day = 86400000;

void main() {
  test('navAt is the last NAV up to now', () {
    final playback = MarketPlayback(handSnapshot(navs: {
      'F': [(1000, 10250), (2000, 10260)],
    }));
    expect(playback.navAt('F', 999), isNull);
    expect(playback.navAt('F', 1000), 10250);
    expect(playback.navAt('F', 1999), 10250);
    expect(playback.navAt('F', 2000), 10260);
    expect(playback.navAt('F', 9000), 10260);
    expect(playback.navAt('G', 9000), isNull);
  });

  test('a NAV after now is not among the known ones', () {
    final playback = MarketPlayback(handSnapshot(navs: {
      'F': [(1000, 10250), (2000, 10260)],
    }));
    expect(playback.navsUntil('F', 999), isEmpty);
    expect(playback.navsUntil('F', 1999), [(1000, 10250)]);
    expect(playback.navsUntil('F', 2000), [(1000, 10250), (2000, 10260)]);
    expect(playback.navsUntil('G', 2000), isEmpty);
  });

  test('navChangeBp compares the last two known NAVs', () {
    final playback = MarketPlayback(handSnapshot(navs: {
      'F': [(1000, 10000), (2000, 10022), (3000, 9771), (4000, 9771)],
      'Z': [(1000, 0), (2000, 10000)],
    }));
    expect(playback.navChangeBp('F', 999), isNull);
    expect(playback.navChangeBp('F', 1000), isNull);
    expect(playback.navChangeBp('F', 1999), isNull);
    expect(playback.navChangeBp('F', 2000), 22);
    expect(playback.navChangeBp('F', 3000), -250); // -250.4
    expect(playback.navChangeBp('F', 4000), 0);
    expect(playback.navChangeBp('Z', 2000), isNull);
  });

  test('nextNavMs is the first 21:00 UTC after the time', () {
    const nav1 = 1798837200000; // 2027-01-01T21:00Z
    expect(MarketPlayback.nextNavMs(1798804800000), nav1);
    expect(MarketPlayback.nextNavMs(nav1 - 1), nav1);
    expect(MarketPlayback.nextNavMs(nav1), 1798923600000);
    expect(MarketPlayback.nextNavMs(nav1 + 1), 1798923600000);
  });

  group('priceAt and status (hand-made windows)', () {
    // Two windows with a one-step gap-free join: [S, S+30s) and [S+30s, S+60s).
    const s = 1798761600000;
    final playback = MarketPlayback(handSnapshot(windows: [
      const TickWindow(startMs: s, stepMs: 10000, prices: {
        'A': [10, 20, 30],
      }),
      const TickWindow(startMs: s + 30000, stepMs: 10000, prices: {
        'A': [40, 50, 60],
      }),
    ]));

    test('window start, mid-step and last ms of a step', () {
      expect(playback.priceAt('A', s), 10);
      expect(playback.priceAt('A', s + 9999), 10);
      expect(playback.priceAt('A', s + 10000), 20);
      expect(playback.priceAt('A', s + 29999), 30);
    });

    test('ms after the end of a window is index 0 of the next window', () {
      expect(playback.priceAt('A', s + 30000), 40);
      expect(playback.priceAt('A', s + 59999), 60);
    });

    test('before the first window is null and not stale', () {
      expect(playback.priceAt('A', s - 1), isNull);
      expect(playback.status(s - 1), PlaybackStatus.live);
    });

    test('after the last window holds the last price and is stale', () {
      expect(playback.status(s + 59999), PlaybackStatus.live);
      expect(playback.status(s + 60000), PlaybackStatus.stale);
      expect(playback.priceAt('A', s + 60000), 60);
      expect(playback.priceAt('A', s + 10 * day), 60);
    });

    test('unknown company is null without throwing', () {
      expect(playback.priceAt('ZZZ', s + 5000), isNull);
      expect(playback.changeTodayBp('ZZZ', s + 5000), isNull);
    });

    test('the covering tick exists only inside a window', () {
      expect(playback.coveringTickMs(s - 1), isNull);
      expect(playback.coveringTickMs(s), s);
      expect(playback.coveringTickMs(s + 9999), s);
      expect(playback.coveringTickMs(s + 10000), s + 10000);
      expect(playback.coveringTickMs(s + 30000), s + 30000);
      expect(playback.coveringTickMs(s + 59999), s + 50000);
      expect(playback.coveringTickMs(s + 60000), isNull);
      expect(MarketPlayback(handSnapshot()).coveringTickMs(s), isNull);
      const gap = [
        TickWindow(startMs: s, stepMs: 10000, prices: {'A': [10]}),
        TickWindow(startMs: s + 30000, stepMs: 10000, prices: {'A': [40]}),
      ];
      final holed = MarketPlayback(handSnapshot(windows: gap));
      expect(holed.coveringTickMs(s + 10000), isNull);
      expect(holed.coveringTickMs(s + 30000), s + 30000);
    });

    test('no windows at all: null price, live status', () {
      final empty = MarketPlayback(handSnapshot());
      expect(empty.priceAt('A', s), isNull);
      expect(empty.status(s), PlaybackStatus.live);
    });
  });

  group('priceAt on the fixture', () {
    final snap = fixtureSnapshot();
    final playback = MarketPlayback(snap);
    final id = snap.universe.companies.first.id;

    test('matches the tick at now', () {
      final now = FixtureSite.nowMs;
      final w = snap.windows.firstWhere(
        (w) => w.startMs <= now && now < w.startMs + w.prices[id]!.length * w.stepMs,
      );
      final i = (now - w.startMs) ~/ w.stepMs;
      expect(playback.priceAt(id, now), w.prices[id]![i]);
      expect(playback.status(now), PlaybackStatus.live);
    });

    test('every window boundary joins to the next window index 0', () {
      for (var k = 0; k + 1 < snap.windows.length; k++) {
        final a = snap.windows[k];
        final b = snap.windows[k + 1];
        final end = a.startMs + a.prices[id]!.length * a.stepMs;
        expect(end, b.startMs);
        expect(playback.priceAt(id, end - 1), a.prices[id]!.last);
        expect(playback.priceAt(id, end), b.prices[id]!.first);
      }
    });

    test('stale after the last window', () {
      final last = snap.windows.last;
      final end = last.startMs + last.prices[id]!.length * last.stepMs;
      expect(playback.status(end - 1), PlaybackStatus.live);
      expect(playback.status(end), PlaybackStatus.stale);
      expect(playback.priceAt(id, end + day), last.prices[id]!.last);
    });
  });

  group('marketDayStartMs', () {
    final snap = fixtureSnapshot();
    final playback = MarketPlayback(snap);

    test('agrees with the engine day candles of the fixture', () {
      final id = snap.universe.companies.first.id;
      final candles = snap.candles1d.byCompany[id]!;
      expect(candles, isNotEmpty);
      for (final c in candles) {
        expect(playback.marketDayStartMs(c.tMs), c.tMs);
        expect(playback.marketDayStartMs(c.tMs + day - 1), c.tMs);
        expect(playback.marketDayStartMs(c.tMs - 1), c.tMs - day);
      }
    });

    test('boundary is 21:00 UTC', () {
      // 2027-01-01T20:59:59Z and 21:00:00Z.
      const d = 1798837200000; // 2027-01-01T21:00:00Z
      expect(playback.marketDayStartMs(d - 1000), d - day);
      expect(playback.marketDayStartMs(d), d);
    });
  });

  group('changeTodayBp', () {
    // Day starts D0 < D1 < D2 (21:00 UTC).
    const d0 = 1798491600000;
    const d1 = d0 + day;
    const d2 = d1 + day;
    Candle dayCandle(int t, int c) => Candle(tMs: t, o: c, h: c, l: c, c: c);

    MarketPlayback make(Map<String, List<Candle>> c1d, List<int> prices) {
      return MarketPlayback(handSnapshot(
        windows: [
          TickWindow(startMs: d2 - 20000, stepMs: 10000, prices: {'A': prices}),
        ],
        c1d: c1d,
      ));
    }

    final playback = make({
      'A': [dayCandle(d0, 1000), dayCandle(d1, 1100)],
    }, [1100, 1200, 1300, 1400]);

    test('20:59:59 uses the old day reference, 21:00:00 the new one', () {
      // now = d2 - 1000: day start d1, ref = candle before d1 -> 1000.
      expect(playback.changeTodayBp('A', d2 - 1000), 2000);
      // now = d2: day start d2, ref = candle d1 -> 1100; 1300 -> 200/1100.
      expect(playback.changeTodayBp('A', d2), 1818);
    });

    test('rounds half away from zero', () {
      final up = make({
        'A': [dayCandle(d0, 20000), dayCandle(d1, 20000)],
      }, [20000, 20001, 19999, 20000]);
      // 1 / 20000 = 0.5 bp -> 1; -1 / 20000 -> -1.
      expect(up.changeTodayBp('A', d2 - 10000), 1);
      expect(up.changeTodayBp('A', d2), -1);
    });

    test('null without a price, without a reference, or with ref 0', () {
      expect(playback.changeTodayBp('A', d2 - 30000), isNull); // no price yet
      final noRef = make({
        'A': [dayCandle(d1, 1100)],
      }, [1100, 1200, 1300, 1400]);
      // now = d2 - 1000: day start d1; the only candle is d1, not < d1.
      expect(noRef.changeTodayBp('A', d2 - 1000), isNull);
      final zero = make({
        'A': [dayCandle(d0, 0)],
      }, [1100, 1200, 1300, 1400]);
      expect(zero.changeTodayBp('A', d2 - 1000), isNull);
    });

    test('literal value on the fixture', () {
      final snap = fixtureSnapshot();
      final pb = MarketPlayback(snap);
      final id = snap.universe.companies.first.id;
      expect(id, 'BLKS');
      // Read once from the fixture: price at now = 9183 kuruş; market day
      // starts 1798750800000, so the reference is the 1798664400000 close,
      // 9475. (9183 - 9475) * 10000 / 9475 = -308.18 -> -308 bp.
      expect(pb.changeTodayBp(id, FixtureSite.nowMs), -308);
    });
  });
}
