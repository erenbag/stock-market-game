import 'dart:convert';

import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/data/site_verifier.dart';

import 'fixture_site.dart';

/// Parses the committed fixture site into a [MarketSnapshot] without any
/// network or signature work (the repository tests cover verification).
MarketSnapshot fixtureSnapshot() {
  final files = FixtureSite.load();
  Object? json(String p) => jsonDecode(utf8.decode(files[p]!));
  Object? gz(String p) => gunzipJson(files[p]!);
  final manifest = Manifest.fromJson(json('manifest.json'));
  final windows = <TickWindow>[
    for (final ref in manifest.windows)
      TickWindow.fromJson(gz(ref.path), ref, tickSeconds: manifest.tickSeconds),
  ]..sort((a, b) => a.startMs.compareTo(b.startMs));
  return MarketSnapshot(
    manifest: manifest,
    universe: Universe.fromJson(json('universe.json')),
    windows: windows,
    candles1m: Candles.fromJson(gz('candles/1m.json.gz')),
    candles1h: Candles.fromJson(gz('candles/1h.json.gz')),
    candles1d: Candles.fromJson(gz('candles/1d.json.gz')),
    news: NewsItem.listFromJson(json('news.json')),
    funds: FundNav.fromJson(json('funds.json')),
    corporate: Corporate.fromJson(json('corporate.json')),
  );
}
