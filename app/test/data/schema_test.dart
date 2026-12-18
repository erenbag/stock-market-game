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
