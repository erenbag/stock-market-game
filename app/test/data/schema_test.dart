import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/data/site_verifier.dart';

import '../support/fixture_site.dart';

Object? _json(Uint8List b) => jsonDecode(utf8.decode(b));

void main() {
  final files = FixtureSite.load();
  final manifest = Manifest.fromJson(_json(files['manifest.json']!));

  test('fixture manifest parses', () {
    expect(manifest.schemaVersion, 1);
    expect(manifest.tickSeconds, 10);
    expect(manifest.windows, isNotEmpty);
    expect(manifest.files.containsKey('universe.json'), isTrue);
  });

  test('universe has 20 companies', () {
    final u = Universe.fromJson(_json(files['universe.json']!));
    expect(u.companies.length, 20);
    expect(u.sectors, isNotEmpty);
    expect(u.funds, isNotEmpty);
    expect(u.companies.first.id, 'BLKS');
    expect(u.companies.first.sharesOutstanding, 120000000);
  });

  group('shares_outstanding', () {
    Object? universe(Map<String, Object?> shares) => {
          'sectors': <Object?>[],
          'companies': [
            {'id': 'A', 'name': 'Alfa', 'sector_id': 'tech', ...shares},
          ],
          'funds': <Object?>[],
        };
    test('1 is allowed', () {
      final u = Universe.fromJson(universe({'shares_outstanding': 1}));
      expect(u.companies.single.sharesOutstanding, 1);
    });
    for (final (name, bad) in <(String, Map<String, Object?>)>[
      ('missing', {}),
      ('zero', {'shares_outstanding': 0}),
      ('negative', {'shares_outstanding': -1}),
      ('a double', {'shares_outstanding': 1.0}),
    ]) {
      test('rejected: $name', () {
        expect(() => Universe.fromJson(universe(bad)),
            throwsA(isA<SchemaException>()));
      });
    }
  });

  // A DateTime ends at 8.64e15 ms; the last day is left for the time zone.
  const latest = 8639999913600000;
  const tooLate = latest + 1;

  group('news time_ms', () {
    List<Object?> news(int timeMs) => [
          for (final t in [1798780730000, timeMs])
            {
              'id': 'n$t',
              'time_ms': t,
              'kind': 'fundamental',
              'template_id': 'recall',
              'company_id': 'A',
              'sector_id': null,
              'params': <String, dynamic>{},
            },
        ];
    test('up to the last day that a DateTime knows', () {
      expect(NewsItem.listFromJson(news(0)).last.timeMs, 0);
      expect(NewsItem.listFromJson(news(latest)).last.timeMs, 8639999913600000);
    });
    for (final bad in [-1, tooLate, 9000000000000000]) {
      test('one row with $bad: the file is refused', () {
        expect(() => NewsItem.listFromJson(news(bad)),
            throwsA(isA<SchemaException>()));
      });
    }
  });

  group('news follow_up_of', () {
    Map<String, dynamic> row() => {
          'id': '1798780730000-SFBT-rumor_confirmed_documents',
          'time_ms': 1798780730000,
          'kind': 'rumor_confirmed',
          'template_id': 'rumor_confirmed_documents',
          'company_id': 'SFBT',
          'sector_id': null,
          'params': {'company': 'SFBT'},
        };
    test('is read', () {
      final n = NewsItem.fromJson(row()
        ..['follow_up_of'] = '1798774910000-SFBT-rumor_new_invention');
      expect(n.followUpOf, '1798774910000-SFBT-rumor_new_invention');
      expect(n.kind, 'rumor_confirmed');
    });
    test('may be missing or null', () {
      expect(NewsItem.fromJson(row()).followUpOf, isNull);
      expect(
          NewsItem.fromJson(row()..['follow_up_of'] = null).followUpOf, isNull);
    });
    test('rejected: not a string', () {
      expect(() => NewsItem.fromJson(row()..['follow_up_of'] = 5),
          throwsA(isA<SchemaException>()));
    });
  });

  test('tick windows have the expected length for every company', () {
    final u = Universe.fromJson(_json(files['universe.json']!));
    for (final ref in manifest.windows) {
      final w = TickWindow.fromJson(gunzipJson(files[ref.path]!), ref,
          tickSeconds: manifest.tickSeconds);
      final n = (ref.endMs - ref.startMs) ~/ w.stepMs;
      for (final c in u.companies) {
        expect(w.prices[c.id]!.length, n, reason: '${c.id} ${ref.path}');
      }
    }
  });

  test('candles, news, funds parse', () {
    for (final n in ['1m', '1h', '1d']) {
      final c = Candles.fromJson(gunzipJson(files['candles/$n.json.gz']!));
      expect(c.byCompany, isNotEmpty);
    }
    final news = NewsItem.listFromJson(_json(files['news.json']!));
    expect(news.any((n) => n.companyId == null || n.sectorId == null), isTrue);
    final funds = FundNav.fromJson(_json(files['funds.json']!));
    expect(funds.byFund, isNotEmpty);
  });

  test('schema_version 2 is rejected', () {
    final j = Map<String, dynamic>.from(_json(files['manifest.json']!) as Map)
      ..['schema_version'] = 2;
    expect(() => Manifest.fromJson(j), throwsA(isA<SchemaException>()));
  });

  test('unknown extra fields are ignored', () {
    final j = Map<String, dynamic>.from(_json(files['manifest.json']!) as Map)
      ..['future'] = 1;
    expect(Manifest.fromJson(j).schemaVersion, 1);
  });

  group('tick validation', () {
    const ref = TickWindowRef(startMs: 0, endMs: 30000, path: 'ticks/0.json.gz');
    Map<String, dynamic> good() => {
          'start_ms': 0,
          'step_ms': 10000,
          'companies': ['A'],
          'prices': {
            'A': [100, 101, 102],
          },
        };

    test('good parses', () {
      expect(TickWindow.fromJson(good(), ref, tickSeconds: 10).prices['A'], [100, 101, 102]);
    });
    test('negative price', () {
      final j = good()..['prices'] = {'A': [100, -1, 102]};
      expect(() => TickWindow.fromJson(j, ref, tickSeconds: 10), throwsA(isA<SchemaException>()));
    });
    test('non-int price', () {
      final j = good()..['prices'] = {'A': [100, 1.5, 102]};
      expect(() => TickWindow.fromJson(j, ref, tickSeconds: 10), throwsA(isA<SchemaException>()));
    });
    test('wrong length', () {
      final j = good()..['prices'] = {'A': [100, 101]};
      expect(() => TickWindow.fromJson(j, ref, tickSeconds: 10), throwsA(isA<SchemaException>()));
    });
    test('step differs from manifest tick_seconds', () {
      expect(() => TickWindow.fromJson(good(), ref, tickSeconds: 5),
          throwsA(isA<SchemaException>()));
    });
    test('start mismatch', () {
      final j = good()..['start_ms'] = 10000;
      expect(() => TickWindow.fromJson(j, ref, tickSeconds: 10), throwsA(isA<SchemaException>()));
    });
  });

  group('candle validation', () {
    Object? one(List<int> c) => {
          'A': [
            [0, ...c],
          ],
        };
    test('good', () {
      expect(Candles.fromJson(one([10, 12, 9, 11])).byCompany['A']!.single.h, 12);
    });
    test('l above min(o,c)', () {
      expect(() => Candles.fromJson(one([10, 12, 10, 9])),
          throwsA(isA<SchemaException>()));
    });
    test('h below max(o,c)', () {
      expect(() => Candles.fromJson(one([10, 10, 9, 11])),
          throwsA(isA<SchemaException>()));
    });
    test('non-int', () {
      expect(
          () => Candles.fromJson({
                'A': [
                  [0, 10, 12, 9, 11.5],
                ],
              }),
          throwsA(isA<SchemaException>()));
    });
    test('wrong shape', () {
      expect(() => Candles.fromJson([1]), throwsA(isA<SchemaException>()));
    });
  });

  group('corporate', () {
    Map<String, dynamic> dividend() => {
          'company_id': 'A',
          'announce_ms': 1798524000000,
          'ex_ms': 1798696800000,
          'amount_per_share_kurus': 85,
        };
    Map<String, dynamic> file(Object? dividends) =>
        {'earnings': <Object?>[], 'dividends': dividends};
    Map<String, dynamic> report() => {
          'company_id': 'A',
          'time_ms': 1798524000000,
          'week_index': 2973,
          'net_income_kurus': 694683698,
          'eps_kurus': 8,
          'book_value_per_share_kurus': 2554,
        };
    Map<String, dynamic> reports(Object? earnings) =>
        {'earnings': earnings, 'dividends': <Object?>[]};

    test('earnings parse, a loss too', () {
      final c = Corporate.fromJson(reports([
        report(),
        report()..['net_income_kurus'] = -5,
      ]));
      expect(c.earnings, hasLength(2));
      expect(c.earnings.first.companyId, 'A');
      expect(c.earnings.first.timeMs, 1798524000000);
      expect(c.earnings.first.netIncomeKurus, 694683698);
      expect(c.earnings.first.bookValuePerShareKurus, 2554);
      expect(c.earnings.last.netIncomeKurus, -5);
    });

    test('dividends parse, unknown fields are ignored', () {
      final c = Corporate.fromJson(
          file([dividend()..['future'] = 'x'])..['future'] = 1);
      expect(c.dividends, hasLength(1));
      expect(c.dividends.single.companyId, 'A');
      expect(c.dividends.single.announceMs, 1798524000000);
      expect(c.dividends.single.exMs, 1798696800000);
      expect(c.dividends.single.amountPerShareKurus, 85);
    });
    test('a zero amount is allowed', () {
      final c = Corporate.fromJson(
          file([dividend()..['amount_per_share_kurus'] = 0]));
      expect(c.dividends.single.amountPerShareKurus, 0);
    });
    test('the published fixture parses', () {
      final c = Corporate.fromJson(_json(files['corporate.json']!));
      expect(c.dividends, isEmpty);
      expect(c.earnings, hasLength(12));
      expect(c.earnings.first.companyId, 'FNDK');
      expect(c.earnings.first.netIncomeKurus, 694683698);
    });
    for (final (name, bad) in <(String, Object?)>[
      ('not an object', <Object?>[]),
      ('no dividends', {'earnings': <Object?>[]}),
      ('dividends not a list', file(<String, Object?>{})),
      ('dividend not an object', file([1])),
      ('company_id not a string', file([dividend()..['company_id'] = 1])),
      ('announce_ms a double', file([dividend()..['announce_ms'] = 1.0])),
      ('announce_ms missing', file([dividend()..remove('announce_ms')])),
      ('announce_ms negative', file([dividend()..['announce_ms'] = -1])),
      ('announce_ms too late', file([dividend()..['announce_ms'] = tooLate])),
      ('ex_ms negative', file([dividend()..['ex_ms'] = -1])),
      ('ex_ms too late', file([dividend()..['ex_ms'] = tooLate])),
      ('report time_ms negative', reports([report()..['time_ms'] = -1])),
      ('report time_ms too late', reports([report()..['time_ms'] = tooLate])),
      ('no earnings', {'dividends': <Object?>[]}),
      ('earnings not a list', reports(<String, Object?>{})),
      ('report not an object', reports([1])),
      ('report company_id missing', reports([report()..remove('company_id')])),
      ('report time_ms a double', reports([report()..['time_ms'] = 1.0])),
      ('net income a double', reports([report()..['net_income_kurus'] = 1.5])),
      ('net income missing', reports([report()..remove('net_income_kurus')])),
      (
        'book value negative',
        reports([report()..['book_value_per_share_kurus'] = -1])
      ),
      ('ex_ms a double', file([dividend()..['ex_ms'] = 1.0])),
      ('ex_ms missing', file([dividend()..remove('ex_ms')])),
      ('amount a double', file([dividend()..['amount_per_share_kurus'] = 8.5])),
      ('amount negative', file([dividend()..['amount_per_share_kurus'] = -1])),
    ]) {
      test('rejected: $name', () {
        expect(() => Corporate.fromJson(bad), throwsA(isA<SchemaException>()));
      });
    }
  });

  Matcher capError(String part) => throwsA(isA<IntegrityException>()
      .having((e) => e.message, 'message', contains(part)));

  test('gunzipJson decompressed cap fires (default 50 MiB)', () {
    final big = gzip.encode(Uint8List(60 * 1024 * 1024));
    expect(() => gunzipJson(Uint8List.fromList(big)),
        capError('decompressed file exceeds the size limit'));
  });

  test('gunzipJson small cap fires on a high-ratio input', () {
    final z = Uint8List.fromList(gzip.encode(Uint8List(1024 * 1024)));
    expect(() => gunzipJson(z, maxBytes: 5000),
        capError('decompressed file exceeds the size limit'));
  });

  test('gunzipJson compressed-size cap fires', () {
    final z = Uint8List.fromList(gzip.encode(utf8.encode('[1,2,3]')));
    expect(() => gunzipJson(z, maxBytes: 5),
        capError('compressed file exceeds'));
  });

  test('gunzipJson rejects garbage', () {
    expect(() => gunzipJson(Uint8List.fromList([1, 2, 3])),
        throwsA(isA<IntegrityException>()));
  });
}
