import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/data/schema.dart';

import 'hand_snapshot.dart';
import 'trading_desk.dart' show noon, ticksFrom;

const newsUniverse = Universe(
  sectors: [
    Sector(id: 'tech', nameKey: 'sector_tech', risk: 6),
    Sector(id: 'food', nameKey: 'sector_food', risk: 4),
    Sector(id: 'health', nameKey: 'sector_health', risk: 4),
  ],
  companies: [
    Company(
        id: 'BLKS',
        name: 'Bulutkuşu Yazılım',
        sectorId: 'tech',
        sharesOutstanding: 120000000),
    Company(
        id: 'SFBT',
        name: 'Şifalı Bitki İlaç',
        sectorId: 'health',
        sharesOutstanding: 200000000),
  ],
  funds: [],
);

/// A row of `news.json`, [seconds] after [noon]. About BLKS unless it has a
/// [sector].
NewsItem newsAt(
  int seconds,
  String kind,
  String templateId, {
  String? company = 'BLKS',
  String? sector,
  String? id,
  String? followUpOf,
}) =>
    NewsItem(
      id: id ?? '$templateId@$seconds',
      timeMs: noon + seconds * 1000,
      kind: kind,
      templateId: templateId,
      companyId: sector == null ? company : null,
      sectorId: sector,
      params: const {},
      followUpOf: followUpOf,
    );

/// BLKS and SFBT at constant prices for [hours] from [noon].
MarketSnapshot newsMarket(
  List<NewsItem> news, {
  int hours = 4,
  List<EarningsRecord> earnings = const [],
  List<DividendRecord> dividends = const [],
  int generatedAtMs = 0,
}) =>
    handSnapshot(
      generatedAtMs: generatedAtMs,
      universe: newsUniverse,
      windows: [
        ticksFrom(noon, {
          'BLKS': List.filled(hours * 360, 4210),
          'SFBT': List.filled(hours * 360, 3345),
        })
      ],
      news: news,
      earnings: earnings,
      dividends: dividends,
    );

/// A rumour about SFBT from yesterday 21:15 in Turkey and its denial, 20 s
/// after [noon].
final deniedRumor = [
  newsAt(-63900, 'rumor', 'rumor_debt_trouble', company: 'SFBT', id: 'r1'),
  newsAt(20, 'rumor_denied', 'rumor_denied_company',
      company: 'SFBT', id: 'd1', followUpOf: 'r1'),
];

/// Rows of every shape; the newest is out 10 s after [noon].
final longNews = [
  newsAt(10, 'fundamental', 'recall', company: 'SFBT'),
  newsAt(-63900, 'rumor', 'rumor_debt_trouble', company: 'SFBT', id: 'r1'),
  newsAt(-30, 'rumor_denied', 'rumor_denied_source',
      company: 'SFBT', id: 'd1', followUpOf: 'r1'),
  newsAt(-40, 'major', 'breakthrough'),
  newsAt(-172800, 'sector', 'sector_rule', sector: 'health'),
  newsAt(-1039200, 'long_term', 'new_factory', company: 'SFBT'),
];
