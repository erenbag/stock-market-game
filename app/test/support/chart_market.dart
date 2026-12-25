import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/data/schema.dart';

import 'hand_snapshot.dart';
import 'trading_app.dart';
import 'trading_desk.dart' show noon, ticksFrom;

const _hour = 3600000;
const _day = 86400000;

List<Candle> _candles(List<int> closes, int startMs, int stepMs) => [
      for (final (i, close) in closes.indexed)
        Candle(
          tMs: startMs + i * stepMs,
          o: i == 0 ? close : closes[i - 1],
          h: i == 0 || close > closes[i - 1] ? close : closes[i - 1],
          l: i == 0 || close < closes[i - 1] ? close : closes[i - 1],
          c: close,
        ),
    ];

/// C1 with [hours] full hours before [noon], which close at 40.60, 42.60, 41.10
/// and then at 42.10, and with 29 full days that close at 41.00. At [noon] it is
/// at 42.10.
///
/// At [noon] the current hour is one more close. With 19 hours the average of
/// the 20 is 42.00, and with any number from 14 the RSI is 300 / 450: rises of
/// 2.00 and 1.00, a fall of 1.50. By day the average is (19 x 41.00 + 42.10) /
/// 20 = 41.055.
MarketSnapshot chartMarket({int hours = 19}) => _withHours([
      for (final (i, close) in [4060, 4260, 4110].indexed)
        if (i < hours) close,
      for (var i = 3; i < hours; i++) 4210,
    ]);

/// C1 has risen by 0.10 an hour from 38.90 to 48.90, the 101st close, and then
/// fallen by 0.10 an hour to the 42.10 of [noon], the 169th.
MarketSnapshot peakMarket() => _withHours([
      for (var i = 0; i <= 100; i++) 3890 + 10 * i,
      for (var i = 101; i < 168; i++) 5890 - 10 * i,
    ]);

MarketSnapshot _withHours(List<int> closes) {
  final base = tradingMarket(hours: 1);
  return MarketSnapshot(
    manifest: base.manifest,
    universe: base.universe,
    windows: base.windows,
    candles1m: base.candles1m,
    candles1h: Candles({
      'C1': _candles(closes, noon - closes.length * _hour, _hour),
    }),
    candles1d: Candles({
      'C1': _candles(
          List.filled(29, 4100), noon - 15 * _hour - 29 * _day, _day),
    }),
    news: base.news,
    funds: base.funds,
    corporate: base.corporate,
  );
}

/// Four companies at [noon]. Fındıkvadi: 40.00 x 1000000 / (4 x 60000.00 x 13)
/// = 12.82 and 40.00 / 24.00 = 1.67. Çaybahçe has only 3 reports, Derinsu has
/// no price. The tick after [noon] Fındıkvadi is at [nextFndk].
MarketSnapshot valuationMarket({
  int nextFndk = 4000,
  List<EarningsRecord> nextReports = const [],
}) {
  Company company(String id, String name) => Company(
      id: id, name: name, sectorId: 'food', sharesOutstanding: 1000000);
  List<EarningsRecord> reports(String id, int count,
          {required int net, required int book}) =>
      [
        for (var i = 1; i <= count; i++)
          EarningsRecord(
              companyId: id,
              timeMs: noon - i * 7 * _day,
              netIncomeKurus: net,
              bookValuePerShareKurus: book),
      ];
  return handSnapshot(
    universe: Universe(
      sectors: const [Sector(id: 'food', nameKey: 'sector_food', risk: 4)],
      companies: [
        company('FNDK', 'Fındıkvadi Gıda'),
        company('DRSU', 'Derinsu Petrol'),
        company('CYBH', 'Çaybahçe İçecek'),
        company('AKMH', 'Akımhane Enerji'),
      ],
      funds: const [],
    ),
    windows: [
      ticksFrom(noon, {
        'FNDK': [4000, ...List.filled(359, nextFndk)],
        'CYBH': List.filled(360, 3020),
        'AKMH': List.filled(360, 1145),
      }),
    ],
    earnings: [
      ...reports('FNDK', 4, net: 6000000, book: 2400),
      ...reports('DRSU', 4, net: 6000000, book: 2400),
      ...reports('CYBH', 3, net: 6000000, book: 2288),
      ...reports('AKMH', 4, net: 2403846, book: 1218),
      ...nextReports,
    ],
  );
}
