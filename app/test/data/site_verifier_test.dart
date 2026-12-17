import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/data/site_verifier.dart';

import '../support/fixture_site.dart';

void main() {
  final files = FixtureSite.load();
  final verifier = SiteVerifier(FixtureSite.publicKey);

  Uint8List flip(Uint8List b, [int i = 0]) {
    final c = Uint8List.fromList(b);
    c[i] ^= 1;
    return c;
  }

  Future<Manifest> ok() =>
      verifier.verifyManifest(files['manifest.json']!, files['manifest.sig']!);

  test('small-order constant matches the fixture list', () {
    expect(kSmallOrderKeys.toSet(), FixtureSite.smallOrderKeys.toSet());
    expect(kSmallOrderKeys.length, 14);
  });

  test('fixture verifies end to end', () async {
    final m = await ok();
    for (final e in m.files.entries) {
      verifier.verifyFile(m, e.key, files[e.key]!);
    }
    verifier.verifyComplete(m, files.keys.toSet()..remove('manifest.json')..remove('manifest.sig'));
  });

  test('sig may carry surrounding whitespace', () async {
    final sig = Uint8List.fromList(
        utf8.encode('${utf8.decode(files['manifest.sig']!)}\n'));
    await verifier.verifyManifest(files['manifest.json']!, sig);
  });

  test('internal whitespace in the signature is rejected', () async {
    final t = utf8.decode(files['manifest.sig']!);
    final bad = Uint8List.fromList(utf8.encode('${t.substring(0, 10)} ${t.substring(10)}'));
    await expectLater(verifier.verifyManifest(files['manifest.json']!, bad),
        throwsA(isA<IntegrityException>()));
  });

  test('one flipped manifest byte fails', () async {
    await expectLater(
        verifier.verifyManifest(flip(files['manifest.json']!, 5), files['manifest.sig']!),
        throwsA(isA<IntegrityException>()));
  });

  test('flipped signature fails', () async {
    final sig = base64.decode(utf8.decode(files['manifest.sig']!));
    final bad = Uint8List.fromList(utf8.encode(base64.encode(flip(Uint8List.fromList(sig)))));
    await expectLater(verifier.verifyManifest(files['manifest.json']!, bad),
        throwsA(isA<IntegrityException>()));
  });

  test('malformed base64 signature fails', () async {
    await expectLater(
        verifier.verifyManifest(files['manifest.json']!, Uint8List.fromList(utf8.encode('!!notbase64!!'))),
        throwsA(isA<IntegrityException>()));
  });

  test('wrong-length signature fails', () async {
    await expectLater(
        verifier.verifyManifest(files['manifest.json']!, Uint8List.fromList(utf8.encode(base64.encode([1, 2, 3])))),
        throwsA(isA<IntegrityException>()));
  });

  test('every small-order key is refused', () {
    for (final k in FixtureSite.smallOrderKeys) {
      expect(() => SiteVerifier(k), throwsA(isA<IntegrityException>()), reason: k);
    }
  });

  test('malformed keys are refused', () {
    for (final k in ['', '!!!', base64.encode([1, 2, 3])]) {
      expect(() => SiteVerifier(k), throwsA(isA<IntegrityException>()));
    }
  });

  test('a different valid key rejects the signature', () async {
    final other = SiteVerifier(base64.encode(List.filled(32, 7)));
    await expectLater(other.verifyManifest(files['manifest.json']!, files['manifest.sig']!),
        throwsA(isA<IntegrityException>()));
  });

  group('verifyFile', () {
    late Manifest m;
    setUp(() async => m = await ok());

    test('flipped byte', () {
      expect(() => verifier.verifyFile(m, 'universe.json', flip(files['universe.json']!)),
          throwsA(isA<IntegrityException>()));
    });
    test('path not in manifest', () {
      expect(() => verifier.verifyFile(m, 'ticks/99.json.gz', Uint8List(1)),
          throwsA(isA<IntegrityException>()));
    });
    test('disallowed paths', () {
      for (final p in ['../x', 'ticks/a.json.gz', 'index.html', 'manifest.json', 'ticks/1.json.gz/', 'ticks/1.json.gz/../x', 'universe.json ', 'universe.json\n', 'Universe.json', 'candles\\1m.json.gz', './universe.json', 'ticks/\u0661.json.gz']) {
        expect(() => verifier.verifyFile(m, p, Uint8List(1)),
            throwsA(isA<IntegrityException>()), reason: p);
      }
    });
  });

  group('verifyComplete', () {
    late Manifest m;
    setUp(() async => m = await ok());

    Manifest withFiles(Map<String, String> f) => Manifest(
        schemaVersion: 1,
        generatedAtMs: m.generatedAtMs,
        tickSeconds: m.tickSeconds,
        windows: m.windows,
        files: f);

    test('missing fixed file', () {
      final f = Map<String, String>.from(m.files)..remove('news.json');
      expect(() => verifier.verifyComplete(withFiles(f), {}),
          throwsA(isA<IntegrityException>()));
    });
    test('missing window file', () {
      final f = Map<String, String>.from(m.files)..remove(m.windows.first.path);
      expect(() => verifier.verifyComplete(withFiles(f), {}),
          throwsA(isA<IntegrityException>()));
    });
    test('unlisted present file', () {
      expect(() => verifier.verifyComplete(m, {'extra.json'}),
          throwsA(isA<IntegrityException>()));
    });
    test('manifest listing a bad path', () {
      final f = Map<String, String>.from(m.files)..['../x'] = 'a' * 64;
      expect(() => verifier.verifyComplete(withFiles(f), {}),
          throwsA(isA<IntegrityException>()));
    });
  });
}
