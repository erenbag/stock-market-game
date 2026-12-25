/// Which market a ledger belongs to (docs/veri-modeli.md, "settings
/// anahtarları (Faz 7)").
///
/// The engine never trims or changes the daily candles, so the first ones are
/// the same for as long as a market lives, and those of a market that was
/// started anew are not.
library;

import '../data/market_snapshot.dart';

enum MarketMatch {
  same,
  other,

  /// A company of the marker is missing and nothing else differs.
  unknown,
}

/// The first daily candle of the three alphabetically smallest company ids:
/// `<id>:<time>:<open>:<high>:<low>:<close>`, joined by `|`. Null when there
/// are fewer companies or one has no daily candle.
String? marketMarker(MarketSnapshot s) {
  final ids = [for (final company in s.universe.companies) company.id]..sort();
  if (ids.length < 3) return null;
  final parts = [for (final id in ids.take(3)) ?_firstCandle(s, id)];
  return parts.length < 3 ? null : parts.join('|');
}

/// Looks only at the companies in [stored], a [marketMarker], so that later
/// days and new companies do not matter.
MarketMatch matchMarket(String stored, MarketSnapshot s) {
  var missing = false;
  for (final part in stored.split('|')) {
    final found = _firstCandle(s, part.split(':').first);
    if (found == null) {
      missing = true;
    } else if (found != part) {
      return MarketMatch.other;
    }
  }
  return missing ? MarketMatch.unknown : MarketMatch.same;
}

String? _firstCandle(MarketSnapshot s, String id) {
  final first = s.candles1d.byCompany[id]?.firstOrNull;
  return first == null
      ? null
      : [id, first.tMs, first.o, first.h, first.l, first.c].join(':');
}
