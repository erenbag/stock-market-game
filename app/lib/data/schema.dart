/// Schema v1 models of the published market files.
///
/// Pure Dart. Parsing is strict about types and invariants and ignores unknown
/// extra fields (forward compatible). Prices are integer kurus; any non-int
/// value is rejected.
library;

/// A published file does not have the expected shape.
class SchemaException implements Exception {
  SchemaException(this.message);
  final String message;
  @override
  String toString() => 'SchemaException: $message';
}

const int supportedSchemaVersion = 1;

final RegExp _sha256Hex = RegExp(r'^[0-9a-f]{64}$');

Map<String, dynamic> _map(Object? v, String what) {
  if (v is Map<String, dynamic>) return v;
  if (v is Map) {
    if (!v.keys.every((k) => k is String)) {
      throw SchemaException('$what has non-string keys');
    }
    return v.cast<String, dynamic>();
  }
  throw SchemaException('$what must be an object');
}

List<dynamic> _list(Object? v, String what) {
  if (v is List) return v;
  throw SchemaException('$what must be an array');
}

int _int(Object? v, String what) {
  if (v is int) return v;
  throw SchemaException('$what must be an integer');
}

int _nonNegInt(Object? v, String what) {
  final i = _int(v, what);
  if (i < 0) throw SchemaException('$what must not be negative');
  return i;
}

int _posInt(Object? v, String what) {
  final i = _int(v, what);
  if (i <= 0) throw SchemaException('$what must be positive');
  return i;
}

/// The end of what a [DateTime] can hold, less a day for the time zone.
const int _maxTimeMs = 8640000000000000 - 86400000;

/// A time that will be shown as a date.
int _timeMs(Object? v, String what) {
  final t = _nonNegInt(v, what);
  if (t > _maxTimeMs) throw SchemaException('$what is out of range');
  return t;
}

String _str(Object? v, String what) {
  if (v is String) return v;
  throw SchemaException('$what must be a string');
}

String? _strOrNull(Object? v, String what) => v == null ? null : _str(v, what);

class TickWindowRef {
  const TickWindowRef({
    required this.startMs,
    required this.endMs,
    required this.path,
  });

  final int startMs;
  final int endMs;
  final String path;

  factory TickWindowRef.fromJson(Object? json) {
    final m = _map(json, 'window');
    final start = _int(m['start_ms'], 'window.start_ms');
    final end = _int(m['end_ms'], 'window.end_ms');
    if (end <= start) throw SchemaException('window end must follow start');
    return TickWindowRef(
      startMs: start,
      endMs: end,
      path: _str(m['path'], 'window.path'),
    );
  }
}

class Manifest {
  const Manifest({
    required this.schemaVersion,
    required this.generatedAtMs,
    required this.tickSeconds,
    required this.windows,
    required this.files,
  });

  final int schemaVersion;
  final int generatedAtMs;
  final int tickSeconds;
  final List<TickWindowRef> windows;

  /// Relative path -> lowercase SHA-256 hex.
  final Map<String, String> files;

  factory Manifest.fromJson(Object? json) {
    final m = _map(json, 'manifest');
    final version = _int(m['schema_version'], 'schema_version');
    if (version != supportedSchemaVersion) {
      throw SchemaException('unsupported schema_version $version');
    }
    final tickSeconds = _int(m['tick_seconds'], 'tick_seconds');
    if (tickSeconds <= 0) throw SchemaException('tick_seconds must be positive');
    final files = <String, String>{};
    _map(m['files'], 'files').forEach((k, v) {
      final digest = _str(v, 'files.$k');
      if (!_sha256Hex.hasMatch(digest)) {
        throw SchemaException('files.$k is not a sha256 hex digest');
      }
      files[k] = digest;
    });
    return Manifest(
      schemaVersion: version,
      generatedAtMs: _nonNegInt(m['generated_at_ms'], 'generated_at_ms'),
      tickSeconds: tickSeconds,
      windows: [
        for (final w in _list(m['windows'], 'windows')) TickWindowRef.fromJson(w),
      ],
      files: Map.unmodifiable(files),
    );
  }
}

class Sector {
  const Sector({required this.id, required this.nameKey, required this.risk});
  final String id;
  final String nameKey;
  final int risk;
}

class Company {
  const Company({
    required this.id,
    required this.name,
    required this.sectorId,
    required this.sharesOutstanding,
  });
  final String id;
  final String name;
  final String sectorId;
  final int sharesOutstanding;
}

class Fund {
  const Fund({
    required this.id,
    required this.name,
    required this.kind,
    required this.risk,
    this.sectorId,
  });
  final String id;
  final String name;
  final String kind;
  final int risk;
  final String? sectorId;
}

class Universe {
  const Universe({
    required this.sectors,
    required this.companies,
    required this.funds,
  });
  final List<Sector> sectors;
  final List<Company> companies;
  final List<Fund> funds;

  factory Universe.fromJson(Object? json) {
    final m = _map(json, 'universe');
    return Universe(
      sectors: [
        for (final s in _list(m['sectors'], 'sectors'))
          Sector(
            id: _str(_map(s, 'sector')['id'], 'sector.id'),
            nameKey: _str(_map(s, 'sector')['name_key'], 'sector.name_key'),
            risk: _int(_map(s, 'sector')['risk'], 'sector.risk'),
          ),
      ],
      companies: [
        for (final c in _list(m['companies'], 'companies'))
          Company(
            id: _str(_map(c, 'company')['id'], 'company.id'),
            name: _str(_map(c, 'company')['name'], 'company.name'),
            sectorId: _str(_map(c, 'company')['sector_id'], 'company.sector_id'),
            sharesOutstanding: _posInt(
                _map(c, 'company')['shares_outstanding'],
                'company.shares_outstanding'),
          ),
      ],
      funds: [
        for (final f in _list(m['funds'], 'funds'))
          Fund(
            id: _str(_map(f, 'fund')['id'], 'fund.id'),
            name: _str(_map(f, 'fund')['name'], 'fund.name'),
            kind: _str(_map(f, 'fund')['kind'], 'fund.kind'),
            risk: _int(_map(f, 'fund')['risk'], 'fund.risk'),
            sectorId: _strOrNull(_map(f, 'fund')['sector_id'], 'fund.sector_id'),
          ),
      ],
    );
  }
}

class TickWindow {
  const TickWindow({
    required this.startMs,
    required this.stepMs,
    required this.prices,
  });
  final int startMs;
  final int stepMs;

  /// Company id -> price (kurus) per step.
  final Map<String, List<int>> prices;

  /// [ref] is the manifest's entry for this file; it fixes the window span.
  factory TickWindow.fromJson(
    Object? json,
    TickWindowRef ref, {
    required int tickSeconds,
  }) {
    final m = _map(json, 'tick window');
    final start = _int(m['start_ms'], 'start_ms');
    final step = _int(m['step_ms'], 'step_ms');
    if (step != tickSeconds * 1000) {
      throw SchemaException('tick step does not match the manifest tick_seconds');
    }
    if (start != ref.startMs) {
      throw SchemaException('tick window start does not match the manifest');
    }
    final span = ref.endMs - ref.startMs;
    if (step <= 0 || span % step != 0) {
      throw SchemaException('tick step does not divide the window');
    }
    final expected = span ~/ step;
    final companies = [
      for (final c in _list(m['companies'], 'companies')) _str(c, 'companies[]'),
    ];
    final raw = _map(m['prices'], 'prices');
    if (raw.length != companies.length || !companies.every(raw.containsKey)) {
      throw SchemaException('prices do not match the company list');
    }
    final prices = <String, List<int>>{};
    for (final id in companies) {
      final series = _list(raw[id], 'prices.$id');
      if (series.length != expected) {
        throw SchemaException('prices.$id has ${series.length} ticks, expected $expected');
      }
      prices[id] = List<int>.unmodifiable([
        for (final p in series) _nonNegInt(p, 'prices.$id[]'),
      ]);
    }
    return TickWindow(startMs: start, stepMs: step, prices: Map.unmodifiable(prices));
  }
}

class Candle {
  const Candle({
    required this.tMs,
    required this.o,
    required this.h,
    required this.l,
    required this.c,
  });
  final int tMs;
  final int o;
  final int h;
  final int l;
  final int c;
}

class Candles {
  const Candles(this.byCompany);
  final Map<String, List<Candle>> byCompany;

  factory Candles.fromJson(Object? json) {
    final out = <String, List<Candle>>{};
    _map(json, 'candles').forEach((id, rows) {
      out[id] = List<Candle>.unmodifiable([
        for (final r in _list(rows, 'candles.$id')) _candle(r, id),
      ]);
    });
    return Candles(Map.unmodifiable(out));
  }

  static Candle _candle(Object? row, String id) {
    final r = _list(row, 'candle of $id');
    if (r.length != 5) throw SchemaException('candle of $id must have 5 values');
    final t = _int(r[0], 'candle time');
    final o = _nonNegInt(r[1], 'candle open');
    final h = _nonNegInt(r[2], 'candle high');
    final l = _nonNegInt(r[3], 'candle low');
    final c = _nonNegInt(r[4], 'candle close');
    final hi = o > c ? o : c;
    final lo = o < c ? o : c;
    if (h < hi || l > lo || l > h) {
      throw SchemaException('candle of $id violates OHLC bounds');
    }
    return Candle(tMs: t, o: o, h: h, l: l, c: c);
  }
}

class NewsItem {
  const NewsItem({
    required this.id,
    required this.timeMs,
    required this.kind,
    required this.templateId,
    required this.companyId,
    required this.sectorId,
    required this.params,
    this.followUpOf,
  });
  final String id;
  final int timeMs;
  final String kind;
  final String templateId;
  final String? companyId;
  final String? sectorId;
  final Map<String, dynamic> params;

  /// Id of the rumour this item confirms or denies. The first published model
  /// had no follow-ups.
  final String? followUpOf;

  factory NewsItem.fromJson(Object? json) {
    final m = _map(json, 'news item');
    return NewsItem(
      id: _str(m['id'], 'news.id'),
      timeMs: _timeMs(m['time_ms'], 'news.time_ms'),
      kind: _str(m['kind'], 'news.kind'),
      templateId: _str(m['template_id'], 'news.template_id'),
      companyId: _strOrNull(m['company_id'], 'news.company_id'),
      sectorId: _strOrNull(m['sector_id'], 'news.sector_id'),
      params: Map.unmodifiable(_map(m['params'], 'news.params')),
      followUpOf: _strOrNull(m['follow_up_of'], 'news.follow_up_of'),
    );
  }

  static List<NewsItem> listFromJson(Object? json) => [
        for (final j in _list(json, 'news')) NewsItem.fromJson(j),
      ];
}

class FundNav {
  const FundNav(this.byFund);

  /// Fund id -> (day start ms, NAV in 1e-4 TL units).
  final Map<String, List<(int dayMs, int navE4)>> byFund;

  factory FundNav.fromJson(Object? json) {
    final out = <String, List<(int, int)>>{};
    _map(json, 'funds').forEach((id, rows) {
      out[id] = List.unmodifiable([
        for (final r in _list(rows, 'funds.$id'))
          (
            _int(_pair(r, id)[0], 'fund day'),
            _nonNegInt(_pair(r, id)[1], 'fund nav'),
          ),
      ]);
    });
    return FundNav(Map.unmodifiable(out));
  }

  static List<dynamic> _pair(Object? r, String id) {
    final l = _list(r, 'fund row of $id');
    if (l.length != 2) throw SchemaException('fund row of $id must have 2 values');
    return l;
  }
}

/// One weekly report of `corporate.json`.
class EarningsRecord {
  const EarningsRecord({
    required this.companyId,
    required this.timeMs,
    required this.netIncomeKurus,
    required this.bookValuePerShareKurus,
  });
  final String companyId;
  final int timeMs;

  /// Of the week; negative for a loss.
  final int netIncomeKurus;
  final int bookValuePerShareKurus;
}

/// One dividend of `corporate.json`.
class DividendRecord {
  const DividendRecord({
    required this.companyId,
    required this.announceMs,
    required this.exMs,
    required this.amountPerShareKurus,
  });
  final String companyId;

  /// Before this time the dividend is not public.
  final int announceMs;

  /// Shares held before this time are entitled.
  final int exMs;
  final int amountPerShareKurus;
}

/// The part of `corporate.json` the app uses.
class Corporate {
  const Corporate({required this.earnings, required this.dividends});
  final List<EarningsRecord> earnings;
  final List<DividendRecord> dividends;

  factory Corporate.fromJson(Object? json) {
    final m = _map(json, 'corporate');
    return Corporate(
      earnings: List.unmodifiable([
        for (final e in _list(m['earnings'], 'earnings'))
          _report(_map(e, 'earnings report')),
      ]),
      dividends: List.unmodifiable([
        for (final d in _list(m['dividends'], 'dividends'))
          _dividend(_map(d, 'dividend')),
      ]),
    );
  }

  static EarningsRecord _report(Map<String, dynamic> e) => EarningsRecord(
        companyId: _str(e['company_id'], 'earnings.company_id'),
        timeMs: _timeMs(e['time_ms'], 'earnings.time_ms'),
        netIncomeKurus: _int(e['net_income_kurus'], 'earnings.net_income_kurus'),
        bookValuePerShareKurus: _nonNegInt(e['book_value_per_share_kurus'],
            'earnings.book_value_per_share_kurus'),
      );

  static DividendRecord _dividend(Map<String, dynamic> d) => DividendRecord(
        companyId: _str(d['company_id'], 'dividend.company_id'),
        announceMs: _timeMs(d['announce_ms'], 'dividend.announce_ms'),
        exMs: _timeMs(d['ex_ms'], 'dividend.ex_ms'),
        amountPerShareKurus: _nonNegInt(
            d['amount_per_share_kurus'], 'dividend.amount_per_share_kurus'),
      );
}
