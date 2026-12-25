import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/data/schema.dart';

/// Builds a small hand-made snapshot for exact-value tests.
MarketSnapshot handSnapshot({
  List<TickWindow> windows = const [],
  Map<String, List<Candle>> c1m = const {},
  Map<String, List<Candle>> c1h = const {},
  Map<String, List<Candle>> c1d = const {},
  Map<String, List<(int, int)>> navs = const {},
  List<DividendRecord> dividends = const [],
  List<EarningsRecord> earnings = const [],
  List<NewsItem> news = const [],
  Universe universe = const Universe(sectors: [], companies: [], funds: []),
  int generatedAtMs = 0,
}) {
  return MarketSnapshot(
    manifest: Manifest(
      schemaVersion: 1,
      generatedAtMs: generatedAtMs,
      tickSeconds: 10,
      windows: const [],
      files: const {},
    ),
    universe: universe,
    windows: windows,
    candles1m: Candles(c1m),
    candles1h: Candles(c1h),
    candles1d: Candles(c1d),
    news: news,
    funds: FundNav(navs),
    corporate: Corporate(earnings: earnings, dividends: dividends),
  );
}
