import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:stockgame/data/market_repository.dart';
import 'package:stockgame/data/server_clock.dart';
import 'package:stockgame/data/site_verifier.dart';

import '../support/fixture_site.dart';

const String dateHeader = 'Fri, 01 Jan 2027 06:30:00 GMT';

/// Runs the work in place and counts it.
class CountingRunner {
  int calls = 0;
  Object? error;

  Future<R> call<R>(FutureOr<R> Function() work) async {
    calls++;
    if (error case final error?) throw error;
    return work();
  }
}

/// Records the files this isolate names; overrides do not reach other isolates.
base class OpenedFiles extends IOOverrides {
  final List<String> paths = [];

  @override
  File createFile(String path) {
    paths.add(path.replaceAll('\\', '/'));
    return super.createFile(path);
  }
}

void main() {
  late Directory tmp;
  late Map<String, Uint8List> site;
  late List<Uri> requested;
  late List<http.BaseRequest> requests;
  late MockClient client;
  late ServerClock clock;
  late MarketRepository repo;
  // Per-path override: return a response instead of the fixture bytes.
  late Map<String, FutureOr<http.Response> Function()> overrides;
  var device = 0;

  Uri base = Uri.parse('https://example.test/data/');

  // A new repository on the same directory stands for a new process.
  MarketRepository makeRepo({
    Duration? timeout,
    BackgroundRunner background = Isolate.run,
  }) =>
      MarketRepository(
        background: background,
        client: client,
        cacheDir: tmp,
        verifier: SiteVerifier(FixtureSite.publicKey),
        clock: clock,
        baseUrl: base,
        timeout: timeout ?? const Duration(seconds: 20),
      );

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('market_repo_test');
    site = Map.of(FixtureSite.load());
    requested = [];
    requests = [];
    overrides = {};
    device = 1000000;
    clock = ServerClock(deviceNowMs: () => device);
    client = MockClient((req) async {
      requested.add(req.url);
      requests.add(req);
      final rel = req.url.path.substring('/data/'.length);
      final o = overrides[rel];
      if (o != null) return o();
      final bytes = site[rel];
      if (bytes == null) return http.Response('nope', 404);
      return http.Response.bytes(
        bytes,
        200,
        headers: rel == 'manifest.json' ? {'date': dateHeader} : {},
      );
    });
    repo = makeRepo();
  });

  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  Directory current() => Directory('${tmp.path}/market/current');
  Directory market() => Directory('${tmp.path}/market');

  Map<String, Uint8List> readTree(Directory d) {
    final out = <String, Uint8List>{};
    if (!d.existsSync()) return out;
    final root = d.absolute.path.replaceAll('\\', '/');
    for (final e in d.listSync(recursive: true)) {
      if (e is! File) continue;
      out[e.absolute.path.replaceAll('\\', '/').substring(root.length + 1)] =
          e.readAsBytesSync();
    }
    return out;
  }

  void expectSameTree(Map<String, Uint8List> a, Map<String, Uint8List> b) {
    expect(a.keys.toSet(), b.keys.toSet());
    for (final k in a.keys) {
      expect(a[k], orderedEquals(b[k]!), reason: k);
    }
  }

  /// Serves [manifest] signed with the fixture's TEST-ONLY key.
  Future<void> publish(List<int> manifest) async {
    final seed = (await Sha256().hash(
            utf8.encode('TEST-ONLY stockgame app fixture signing key')))
        .bytes;
    final sig = await Ed25519()
        .sign(manifest, keyPair: await Ed25519().newKeyPairFromSeed(seed));
    site['manifest.json'] = Uint8List.fromList(manifest);
    site['manifest.sig'] =
        Uint8List.fromList(utf8.encode(base64.encode(sig.bytes)));
  }

  List<int> manifestAt(String generatedAtMs) =>
      utf8.encode(utf8.decode(site['manifest.json']!).replaceFirst(
          '"generated_at_ms":1798785000000', '"generated_at_ms":$generatedAtMs'));

  String oneTickFile() => site.keys.firstWhere((k) => k.startsWith('ticks/'));

  int totalSize() => site.values.fold(0, (s, b) => s + b.length);

  test('empty cache: refresh updates, loadCached matches, bytes counted',
      () async {
    expect(await repo.loadCached(), isNull);
    final r = await repo.refresh();
    expect(r.status, RefreshStatus.updated, reason: r.reason);
    final snap = await repo.loadCached();
    expect(snap, isNotNull);
    expect(snap!.manifest.files.keys.toSet(), site.keys
        .where((k) => k != 'manifest.json' && k != 'manifest.sig').toSet());
    expect(snap.windows, hasLength(snap.manifest.windows.length));
    for (var i = 1; i < snap.windows.length; i++) {
      expect(snap.windows[i].startMs, greaterThan(snap.windows[i - 1].startMs));
    }
    expect(snap.universe.companies, isNotEmpty);
    expect(snap.candles1d.byCompany, isNotEmpty);
    expect(snap.news, isNotEmpty);
    expect(snap.funds.byFund, isNotEmpty);
    expect(repo.bytesDownloaded, totalSize());
    expectSameTree(readTree(current()), site);
    expect(Directory('${tmp.path}/market/previous').existsSync(), isFalse);
  });

  test('second refresh with the same manifest is unchanged, 2 requests',
      () async {
    await repo.refresh();
    final before = repo.bytesDownloaded;
    requested.clear();
    final r = await repo.refresh();
    expect(r.status, RefreshStatus.unchanged);
    expect(requested.map((u) => u.path).toList(),
        ['/data/manifest.json', '/data/manifest.sig']);
    expect(repo.bytesDownloaded - before,
        site['manifest.json']!.length + site['manifest.sig']!.length);
  });

  test('only changed or missing files are downloaded', () async {
    await repo.refresh();
    // Simulate an older cache: drop one window file, corrupt another and make
    // the cached manifest differ from the remote one.
    final ticks = site.keys.where((k) => k.startsWith('ticks/')).toList()
      ..sort();
    File('${current().path}/${ticks.first}').deleteSync();
    File('${current().path}/${ticks.last}').writeAsBytesSync([1, 2, 3]);
    File('${current().path}/manifest.json').writeAsBytesSync(
        [...site['manifest.json']!, 0x20]);
    repo = makeRepo();
    requested.clear();
    final r = await repo.refresh();
    expect(r.status, RefreshStatus.updated, reason: r.reason);
    expect(
      requested.map((u) => u.path.substring('/data/'.length)).toSet(),
      {'manifest.json', 'manifest.sig', ticks.first, ticks.last},
    );
    expectSameTree(readTree(current()), site);
  });

  group('failures keep current byte-identical', () {
    late Map<String, Uint8List> before;

    setUp(() async {
      await repo.refresh();
      before = readTree(current());
      // Force a full re-download path: make the cached manifest differ.
      File('${current().path}/manifest.json').writeAsBytesSync(
          [...site['manifest.json']!, 0x20]);
      before = readTree(current());
      repo = makeRepo();
    });

    Future<void> expectFailed() async {
      final r = await repo.refresh();
      expect(r.status, RefreshStatus.failed);
      expect(r.reason, isNotNull);
      expectSameTree(readTree(current()), before);
      // Staging is removed on failure or at the next refresh; current is
      // what matters here.
    }

    test('hash mismatch (stale CDN file)', () async {
      final k = site.keys.firstWhere((k) => k.startsWith('ticks/'));
      File('${current().path}/$k').deleteSync();
      before = readTree(current());
      overrides[k] = () => http.Response.bytes([9, 9, 9], 200);
      await expectFailed();
    });

    test('404', () async {
      final k = site.keys.firstWhere((k) => k.startsWith('ticks/'));
      File('${current().path}/$k').deleteSync();
      before = readTree(current());
      site.remove(k);
      await expectFailed();
    });

    test('500', () async {
      final k = site.keys.firstWhere((k) => k.startsWith('ticks/'));
      File('${current().path}/$k').deleteSync();
      before = readTree(current());
      overrides[k] = () => http.Response('boom', 500);
      await expectFailed();
    });

    test('redirect', () async {
      final k = site.keys.firstWhere((k) => k.startsWith('ticks/'));
      File('${current().path}/$k').deleteSync();
      before = readTree(current());
      overrides[k] = () =>
          http.Response('', 302, headers: {'location': 'https://evil.test/x'});
      await expectFailed();
    });

    test('redirect on the manifest', () async {
      overrides['manifest.json'] = () =>
          http.Response('', 301, headers: {'location': 'https://evil.test/x'});
      await expectFailed();
    });

    test('timeout exception', () async {
      final k = site.keys.firstWhere((k) => k.startsWith('ticks/'));
      File('${current().path}/$k').deleteSync();
      before = readTree(current());
      overrides[k] = () => throw TimeoutException('slow');
      await expectFailed();
    });

    test('real timeout on a hanging request', () async {
      repo = makeRepo(timeout: const Duration(milliseconds: 50));
      overrides['manifest.sig'] = () => Completer<http.Response>().future;
      await expectFailed();
    });

    test('bad signature', () async {
      final bad = Uint8List.fromList(site['manifest.sig']!);
      bad[10] = bad[10] == 0x41 ? 0x42 : 0x41;
      site['manifest.sig'] = bad;
      await expectFailed();
    });

    test('tampered manifest', () async {
      site['manifest.json'] = Uint8List.fromList(
          [...site['manifest.json']!.sublist(0, 5), 0x58,
            ...site['manifest.json']!.sublist(6)]);
      await expectFailed();
    });

    test('network exception', () async {
      overrides['manifest.json'] = () => throw const SocketException('down');
      await expectFailed();
    });

    test('body over the size cap is aborted', () async {
      final k = site.keys.firstWhere((k) => k.startsWith('ticks/'));
      File('${current().path}/$k').deleteSync();
      before = readTree(current());
      var chunks = 0;
      final big = MockClient.streaming((req, body) async {
        final rel = req.url.path.substring('/data/'.length);
        if (rel == k) {
          Stream<List<int>> gen() async* {
            while (true) {
              chunks++;
              yield Uint8List(8 * 1024 * 1024);
              if (chunks > 20) return;
            }
          }

          return http.StreamedResponse(gen(), 200);
        }
        final bytes = site[rel]!;
        return http.StreamedResponse(Stream.value(bytes), 200,
            headers: rel == 'manifest.json' ? {'date': dateHeader} : {});
      });
      client = big;
      repo = makeRepo();
      await expectFailed();
      expect(chunks, lessThan(10), reason: 'must abort at 50 MiB');
    });
  });

  test('mid-staging failure leaves current intact; stale staging is cleaned',
      () async {
    await repo.refresh();
    File('${current().path}/manifest.json').writeAsBytesSync(
        [...site['manifest.json']!, 0x20]);
    repo = makeRepo();
    final ticks = site.keys.where((k) => k.startsWith('ticks/')).toList()
      ..sort();
    // Two files must be fetched; the second fails after the first is staged.
    File('${current().path}/${ticks.first}').deleteSync();
    File('${current().path}/${ticks.last}').deleteSync();
    final before = readTree(current());
    overrides[ticks.last] = () => throw const SocketException('cut');
    final r = await repo.refresh();
    expect(r.status, RefreshStatus.failed);
    expectSameTree(readTree(current()), before);

    // A crashed run leaves a staging dir behind; the next refresh removes it.
    final leftover = Directory('${market().path}/staging-crashed')
      ..createSync(recursive: true);
    File('${leftover.path}/junk').writeAsStringSync('x');
    overrides.clear();
    final r2 = await repo.refresh();
    expect(r2.status, RefreshStatus.updated, reason: r2.reason);
    expect(leftover.existsSync(), isFalse);
    expect(
        market()
            .listSync()
            .whereType<Directory>()
            .where((d) => d.path.contains('staging-')),
        isEmpty);
    expectSameTree(readTree(current()), site);
  });

  test('loadCached recovers previous when current is missing', () async {
    await repo.refresh();
    current().renameSync('${market().path}/previous');
    final snap = await makeRepo().loadCached();
    expect(snap, isNotNull);
    expect(current().existsSync(), isTrue);
  });

  test('loadCached returns null on on-disk corruption, never throws',
      () async {
    await repo.refresh();
    final k = site.keys.firstWhere((k) => k.startsWith('ticks/'));
    File('${current().path}/$k').writeAsBytesSync([0, 1, 2]);
    expect(await makeRepo().loadCached(), isNull);
  });

  test('Date header updates the clock and clock.json survives a restart',
      () async {
    await repo.refresh();
    expect(clock.synced, isTrue);
    final serverMs = DateTime.utc(2027, 1, 1, 6, 30).millisecondsSinceEpoch;
    expect(clock.offsetMs, serverMs + 500 - device);
    final saved = File('${market().path}/clock.json');
    expect(saved.existsSync(), isTrue);

    final clock2 = ServerClock(deviceNowMs: () => device);
    final repo2 = MarketRepository(
      client: client,
      cacheDir: tmp,
      verifier: SiteVerifier(FixtureSite.publicKey),
      clock: clock2,
      baseUrl: base,
    );
    await repo2.loadCached();
    expect(clock2.synced, isTrue);
    expect(clock2.offsetMs, clock.offsetMs);
  });

  test('unchanged refresh also persists the clock', () async {
    await repo.refresh();
    File('${market().path}/clock.json').deleteSync();
    final r = await repo.refresh();
    expect(r.status, RefreshStatus.unchanged);
    expect(File('${market().path}/clock.json').existsSync(), isTrue);
  });

  test('User-Agent, URLs under baseUrl, no redirects followed', () async {
    final custom = MarketRepository(
      client: client,
      cacheDir: tmp,
      verifier: SiteVerifier(FixtureSite.publicKey),
      clock: clock,
      baseUrl: base,
      userAgent: 'stockgame/1.2.3',
    );
    await custom.refresh();
    expect(requests, isNotEmpty);
    for (final r in requests) {
      expect(r.headers['User-Agent'], startsWith('stockgame/'));
      expect(r.headers['User-Agent'], 'stockgame/1.2.3');
      expect(r.url.toString(), startsWith(base.toString()));
      expect(r.followRedirects, isFalse);
    }
  });

  test('default userAgent starts with stockgame/', () async {
    await repo.refresh();
    expect(requests.first.headers['User-Agent'], startsWith('stockgame/'));
  });

  test('a non-https baseUrl is rejected', () {
    expect(
      () => MarketRepository(
        client: client,
        cacheDir: tmp,
        verifier: SiteVerifier(FixtureSite.publicKey),
        clock: clock,
        baseUrl: Uri.parse('http://example.test/data/'),
      ),
      throwsArgumentError,
    );
  });

  test('concurrent refresh calls are single-flight and leave a valid cache',
      () async {
    final gate = Completer<void>();
    final k = (site.keys.where((k) => k.startsWith('ticks/')).toList()..sort())
        .last;
    final bytes = site[k]!;
    overrides[k] = () async {
      await gate.future;
      return http.Response.bytes(bytes, 200);
    };
    final f1 = repo.refresh();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final f2 = repo.refresh();
    gate.complete();
    final results = await Future.wait([f1, f2]);
    expect(results.map((r) => r.status),
        everyElement(isNot(RefreshStatus.failed)));
    expect(await repo.loadCached(), isNotNull);
    expectSameTree(readTree(current()), site);
  });

  test('an older but validly signed manifest never rolls the cache back',
      () async {
    await repo.refresh();
    final before = readTree(current());
    // Re-sign the fixture manifest with an earlier generated_at_ms, using the
    // fixture's TEST-ONLY key (sha256 of its documented source text).
    final seed = (await Sha256().hash(
            utf8.encode('TEST-ONLY stockgame app fixture signing key')))
        .bytes;
    final older = utf8
        .encode(utf8.decode(site['manifest.json']!).replaceFirst(
            '"generated_at_ms":1798785000000', '"generated_at_ms":1798784000000'));
    expect(older, isNot(orderedEquals(site['manifest.json']!)));
    final sig = await Ed25519()
        .sign(older, keyPair: await Ed25519().newKeyPairFromSeed(seed));
    site['manifest.json'] = Uint8List.fromList(older);
    site['manifest.sig'] =
        Uint8List.fromList(utf8.encode(base64.encode(sig.bytes)));
    final r = await repo.refresh();
    expect(r.status, RefreshStatus.unchanged, reason: r.reason);
    expectSameTree(readTree(current()), before);
  });

  test('a signed but malformed corporate.json keeps the last good set',
      () async {
    await repo.refresh();
    final before = readTree(current());
    final bad = Uint8List.fromList(utf8.encode('{"earnings":[]}'));
    final manifest = jsonDecode(utf8.decode(site['manifest.json']!)) as Map;
    (manifest['files'] as Map)['corporate.json'] =
        (await Sha256().hash(bad))
            .bytes
            .map((b) => b.toRadixString(16).padLeft(2, '0'))
            .join();
    final newer = utf8.encode(jsonEncode(manifest));
    final seed = (await Sha256().hash(
            utf8.encode('TEST-ONLY stockgame app fixture signing key')))
        .bytes;
    final sig = await Ed25519()
        .sign(newer, keyPair: await Ed25519().newKeyPairFromSeed(seed));
    site['corporate.json'] = bad;
    site['manifest.json'] = Uint8List.fromList(newer);
    site['manifest.sig'] =
        Uint8List.fromList(utf8.encode(base64.encode(sig.bytes)));

    final r = await repo.refresh();
    expect(r.status, RefreshStatus.failed);
    expect(r.reason, contains('dividends must be an array'));
    expectSameTree(readTree(current()), before);
    expect(await makeRepo().loadCached(), isNotNull);
  });

  test('unchanged does not mask a damaged cache', () async {
    await repo.refresh();
    final k = site.keys.firstWhere((k) => k.startsWith('ticks/'));
    File('${current().path}/$k').deleteSync();
    repo = makeRepo();
    expect(await repo.loadCached(), isNull);
    final r = await repo.refresh();
    expect(r.status, RefreshStatus.updated, reason: r.reason);
    expect(await repo.loadCached(), isNotNull);
  });

  test('timeout covers the whole request, not idle time between chunks',
      () async {
    final k = site.keys.firstWhere((k) => k.startsWith('ticks/'));
    await repo.refresh();
    File('${current().path}/$k').deleteSync();
    File('${current().path}/manifest.json')
        .writeAsBytesSync([...site['manifest.json']!, 0x20]);
    client = MockClient.streaming((req, body) async {
      final rel = req.url.path.substring('/data/'.length);
      if (rel == k) {
        Stream<List<int>> drip() async* {
          for (var i = 0; i < 1000; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 20));
            yield [0];
          }
        }

        return http.StreamedResponse(drip(), 200);
      }
      return http.StreamedResponse(Stream.value(site[rel]!), 200,
          headers: rel == 'manifest.json' ? {'date': dateHeader} : {});
    });
    repo = makeRepo(timeout: const Duration(milliseconds: 150));
    final r = await repo.refresh();
    expect(r.status, RefreshStatus.failed);
  });

  group('off the UI isolate', () {
    test('an unchanged refresh reads no data file but corrects the clock',
        () async {
      final runner = CountingRunner();
      repo = makeRepo(background: runner.call);
      await repo.refresh();
      // Damage that any read of the file would find.
      File('${current().path}/${oneTickFile()}').writeAsBytesSync([1]);
      runner.calls = 0;
      requested.clear();
      device = 5000000;
      final manifest = site['manifest.json']!;
      overrides['manifest.json'] = () => http.Response.bytes(manifest, 200,
          headers: {'date': 'Fri, 01 Jan 2027 08:00:00 GMT'});

      final r = await repo.refresh();
      expect(r.status, RefreshStatus.unchanged, reason: r.reason);
      expect(requested.map((u) => u.path).toList(),
          ['/data/manifest.json', '/data/manifest.sig']);
      expect(runner.calls, 0);
      // 2027-01-01T08:00:00Z plus half a second.
      expect(clock.nowMs(), 1798790400500);
      expect(File('${market().path}/clock.json').readAsStringSync(),
          '{"offset_ms":1798785400500,"synced":true}');
    });

    test('the copy loaded at the start counts as loaded', () async {
      await repo.refresh();
      final runner = CountingRunner();
      repo = makeRepo(background: runner.call);
      final snap = await repo.loadCached();
      expect(runner.calls, 1);
      expect((await repo.refresh()).status, RefreshStatus.unchanged);
      expect(runner.calls, 1);
      expect(await repo.loadCached(), same(snap));
    });

    test('new data is verified once, not again when it is picked up',
        () async {
      final runner = CountingRunner();
      repo = makeRepo(background: runner.call);
      await repo.refresh();
      runner.calls = 0;
      expect((await repo.loadCached())!.windows, hasLength(4));
      expect(runner.calls, 0);
    });

    test('a new process finds the damage and repairs it', () async {
      await repo.refresh();
      File('${current().path}/${oneTickFile()}').writeAsBytesSync([1]);
      repo = makeRepo();
      expect(await repo.loadCached(), isNull);
      requested.clear();
      expect((await repo.refresh()).status, RefreshStatus.updated);
      expect(requested.map((u) => u.path.substring('/data/'.length)).toList(),
          ['manifest.json', 'manifest.sig', oneTickFile()]);
      expectSameTree(readTree(current()), site);
    });

    test('a different signature text is not the loaded copy', () async {
      final runner = CountingRunner();
      repo = makeRepo(background: runner.call);
      await repo.refresh();
      runner.calls = 0;
      site['manifest.sig'] =
          Uint8List.fromList([...site['manifest.sig']!, 0x0a]);
      expect((await repo.refresh()).status, RefreshStatus.updated);
      expect(runner.calls, greaterThan(0));
    });

    test('the loaded manifest with a forged signature is refused', () async {
      await repo.refresh();
      final at = clock.offsetMs;
      device = 5000000;
      final forged = Uint8List.fromList(site['manifest.sig']!);
      forged[10] = forged[10] == 0x41 ? 0x42 : 0x41;
      site['manifest.sig'] = forged;
      final r = await repo.refresh();
      expect(r.status, RefreshStatus.failed);
      expect(r.reason, contains('signature does not match'));
      expect(clock.offsetMs, at);
    });

    test('damage on disk does not open the way for older data', () async {
      await repo.refresh();
      final snap = await repo.loadCached();
      File('${current().path}/${oneTickFile()}').deleteSync();
      await publish(manifestAt('1798784000000'));
      expect((await repo.refresh()).status, RefreshStatus.unchanged);
      expect(await repo.loadCached(), same(snap));
    });

    test('bad new data keeps the loaded copy', () async {
      await repo.refresh();
      final snap = await repo.loadCached();
      final before = readTree(current());
      final good = Map.of(site);
      final bad = Uint8List.fromList(utf8.encode('{"earnings":[]}'));
      final manifest = jsonDecode(utf8.decode(site['manifest.json']!)) as Map;
      (manifest['files'] as Map)['corporate.json'] = (await Sha256().hash(bad))
          .bytes
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      site['corporate.json'] = bad;
      await publish(utf8.encode(jsonEncode(manifest)));
      final r = await repo.refresh();
      expect(r.status, RefreshStatus.failed);
      expect(r.reason, contains('dividends must be an array'));
      expect(await repo.loadCached(), same(snap));
      expectSameTree(readTree(current()), before);
      site = good;
      expect((await repo.refresh()).status, RefreshStatus.unchanged);
    });

    test('a worker that dies fails the refresh and nothing else', () async {
      await repo.refresh();
      final before = readTree(current());
      final runner = CountingRunner()..error = RemoteError('killed', '');
      repo = makeRepo(background: runner.call);
      expect(await repo.loadCached(), isNull);
      expect((await repo.refresh()).status, RefreshStatus.failed);
      expectSameTree(readTree(current()), before);
      runner.error = null;
      expect((await repo.refresh()).status, RefreshStatus.unchanged);
      expect(await repo.loadCached(), isNotNull);
    });

    test('no data file is touched on the calling isolate', () async {
      final opened = OpenedFiles();
      await IOOverrides.runWithIOOverrides(() async {
        expect((await repo.refresh()).status, RefreshStatus.updated);
        await publish(manifestAt('1798785000001'));
        expect((await repo.refresh()).status, RefreshStatus.updated);
        expect(await makeRepo().loadCached(), isNotNull);
      }, opened);
      expect(opened.paths, isNotEmpty);
      expect(opened.paths.where((p) => !p.contains('/clock.json')), isEmpty);
    });

    test('a load during a refresh waits for it', () async {
      final gate = Completer<void>();
      final sig = site['manifest.sig']!;
      overrides['manifest.sig'] = () async {
        await gate.future;
        return http.Response.bytes(sig, 200);
      };
      final refresh = repo.refresh();
      final load = repo.loadCached();
      gate.complete();
      expect((await refresh).status, RefreshStatus.updated);
      expect(await load, isNotNull);
    });
  });
}
