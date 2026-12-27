import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/data/schema.dart';

import 'trading_app.dart';
import 'trading_desk.dart' show noon, ticksFrom;

const awayHour = 3600000;
const awayDay = 24 * awayHour;

/// [tradingMarket] for 12 hours, in which C1 falls from 42.10 to 39.50 at
/// [fallMs] and stays there, and two news items about it and one of its sector.
MarketSnapshot fallingMarket({
  int fallMs = noon + awayHour,
  List<DividendRecord> dividends = const [],
}) =>
    _with(
      tradingMarket(
        hours: 12,
        c1: {for (var i = (fallMs - noon) ~/ 10000; i < 4320; i++) i: 3950},
        dividends: dividends,
      ),
      news: [
        _news('sector', noon + 3 * awayHour, 'sector', 'sector_rule',
            company: null),
        _news('rumor', noon + 90 * 60000, 'rumor', 'rumor_lost_client'),
        _news('win', noon + 60 * 60000, 'fundamental', 'contract_win'),
      ],
    );

/// The same without the hours between the first 12 and the last one, 31 days
/// after [noon]. C1 pays 0.85 on each of 6 days.
MarketSnapshot monthMarket() {
  final base = fallingMarket(dividends: [
    for (var i = 1; i <= 6; i++)
      DividendRecord(
          companyId: 'C1',
          announceMs: noon,
          exMs: noon + 2 * awayHour + i * 60000,
          amountPerShareKurus: 85),
  ]);
  return _with(base, windows: [
    ...base.windows,
    ticksFrom(noon + 31 * awayDay, {
      'C1': List.filled(360, 4500),
      'C2': List.filled(360, 5000),
    }),
  ], news: [
    _news('late', noon + 28 * awayDay, 'rumor', 'rumor_ceo_leaving'),
  ]);
}

NewsItem _news(String id, int timeMs, String kind, String template,
        {String? company = 'C1'}) =>
    NewsItem(
        id: id,
        timeMs: timeMs,
        kind: kind,
        templateId: template,
        companyId: company,
        sectorId: company == null ? 'tech' : null,
        params: const {},
        followUpOf: null);

MarketSnapshot _with(MarketSnapshot s,
        {List<TickWindow>? windows, List<NewsItem>? news}) =>
    MarketSnapshot(
      manifest: s.manifest,
      universe: s.universe,
      windows: windows ?? s.windows,
      candles1m: s.candles1m,
      candles1h: s.candles1h,
      candles1d: s.candles1d,
      news: news ?? s.news,
      funds: s.funds,
      corporate: s.corporate,
    );
