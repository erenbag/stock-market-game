import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/data/schema.dart';

import 'hand_snapshot.dart';
import 'trading_desk.dart' show noon, ticksFrom;

/// The first daily candle of these markets, 2026-12-29 21:00 UTC.
const firstDay = 1798578000000;

/// 2027-01-03 20:59:50 UTC, the last tick of the third market day after [noon].
const close3 = 1799009990000;

/// C1 at [c1Price], C2 and C3 at 50.00 for [hours] from [start]. Two of these
/// markets are the same one unless a first daily candle differs: that of C1
/// closes at [c1Close]. With [threeCloses] C1 ends the three market days from
/// [noon] at that price, and there are ticks until five minutes after them.
MarketSnapshot resetMarket({
  int c1Close = 4050,
  int c1Price = 4210,
  int start = noon,
  int hours = 4,
  Map<int, int> c1 = const {},
  List<String> without = const [],
  List<String> more = const [],
  int days = 1,
  int? threeCloses,
}) {
  final ids = [
    // Not in alphabetical order, as nothing says that the file is.
    for (final id in ['C3', 'C1', 'C2', ...more])
      if (!without.contains(id)) id,
  ];
  final prices = List.filled(hours * 360, c1Price);
  c1.forEach((tick, price) => prices[tick] = price);
  return handSnapshot(
    universe: Universe(
      sectors: const [Sector(id: 'tech', nameKey: 'sector_tech', risk: 6)],
      companies: [
        for (final id in ids)
          Company(
              id: id,
              name: 'Şirket $id',
              sectorId: 'tech',
              sharesOutstanding: 1000000),
      ],
      funds: const [],
    ),
    windows: [
      ticksFrom(start, {
        for (final id in ids)
          id: id == 'C1' ? prices : List.filled(hours * 360, 5000),
      }),
      if (threeCloses != null)
        ticksFrom(close3, {
          for (final id in ids)
            id: List.filled(31, id == 'C1' ? threeCloses : 5000),
        }),
    ],
    c1d: {
      for (final id in ids)
        id: [
          id == 'C1'
              ? Candle(tMs: firstDay, o: 4000, h: 4100, l: 3950, c: c1Close)
              : const Candle(tMs: firstDay, o: 5000, h: 5100, l: 4900, c: 5050),
          for (var day = 1; day < days; day++)
            Candle(
                tMs: firstDay + day * 86400000,
                o: 4200,
                h: 4300,
                l: 4100,
                c: 4210),
          if (id == 'C1' && threeCloses != null)
            for (var day = 0; day < 3; day++)
              Candle(
                  tMs: 1798750800000 + day * 86400000,
                  o: threeCloses,
                  h: threeCloses,
                  l: threeCloses,
                  c: threeCloses),
        ],
    },
    navs: const {
      'F1': [(noon - 54000000, 30000)],
    },
  );
}

/// The marker of [resetMarket] without arguments.
const resetMarker = 'C1:1798578000000:4000:4100:3950:4050|'
    'C2:1798578000000:5000:5100:4900:5050|'
    'C3:1798578000000:5000:5100:4900:5050';
