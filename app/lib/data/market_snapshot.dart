import 'schema.dart';

/// A fully verified and parsed set of published market files.
class MarketSnapshot {
  const MarketSnapshot({
    required this.manifest,
    required this.universe,
    required this.windows,
    required this.candles1m,
    required this.candles1h,
    required this.candles1d,
    required this.news,
    required this.funds,
    required this.corporate,
  });

  final Manifest manifest;
  final Universe universe;

  /// Tick windows sorted by [TickWindow.startMs].
  final List<TickWindow> windows;
  final Candles candles1m;
  final Candles candles1h;
  final Candles candles1d;
  final List<NewsItem> news;
  final FundNav funds;
  final Corporate corporate;
}
