import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/data/schema.dart';

import 'trading_app.dart';
import 'trading_desk.dart' show noon, ticksFrom;

/// 2027-01-03 20:59:50 UTC, the third close after [noon].
const close3 = 1799009990000;

/// The lessons of level 1; `fon-ve-risk` is the last.
const levelOneLessons = [
  'al-sat', 'emir-turleri', 'komisyon', 'parayi-bolmek', 'fon-ve-risk', //
];

/// C1 is at 42.10 for an hour from [noon] and closes three days at 45.00; from
/// the tick after that it is at [later]. C2 is at 50.00.
MarketSnapshot levelMarket({
  int later = 4500,
  List<DividendRecord> dividends = const [],
}) {
  final base = tradingMarket(hours: 1, dividends: dividends);
  return MarketSnapshot(
    manifest: base.manifest,
    universe: base.universe,
    windows: [
      ...base.windows,
      ticksFrom(close3, {
        'C1': [4500, for (var i = 0; i < 60; i++) later],
        'C2': List.filled(61, 5000),
      }),
    ],
    candles1m: base.candles1m,
    candles1h: base.candles1h,
    candles1d: const Candles({
      'C1': [
        Candle(tMs: 1798750800000, o: 4210, h: 4500, l: 4210, c: 4500),
        Candle(tMs: 1798837200000, o: 4500, h: 4500, l: 4500, c: 4500),
        Candle(tMs: 1798923600000, o: 4500, h: 4500, l: 4500, c: 4500),
      ],
    }),
    news: base.news,
    funds: base.funds,
    corporate: base.corporate,
  );
}

/// Buys 1000 C1 and does the lessons of level 1 but the last, then goes to the
/// minute after the third close: only `fon-ve-risk` is missing for level 2.
Future<void> almostLevelTwo(TradingApp app) async {
  await app.buy(1000);
  for (final id in levelOneLessons.take(4)) {
    expect(await app.account.completeLesson(id), isTrue);
  }
  await app.jumpTo(close3 + 60000);
  expect(app.account.progress!.level, 1);
}
