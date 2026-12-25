/// Downloads, verifies and caches the signed market files.
///
/// Unverified data never reaches the cache: files are staged in a temporary
/// directory, verified and parsed, and only then swapped in with renames.
///
/// Reading, verifying and parsing the files takes too long for the UI isolate,
/// so it runs in a [BackgroundRunner]: the raw bytes stay there, only the
/// parsed snapshot comes back.
library;

// Named parameters cannot be private, so fields are assigned in the initializer list.
// ignore_for_file: prefer_initializing_formals

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../config/game_config.g.dart';
import 'market_snapshot.dart';
import 'market_source.dart';
import 'schema.dart';
import 'server_clock.dart';
import 'site_verifier.dart';

enum RefreshStatus { updated, unchanged, failed }

/// Outcome of [MarketRepository.refresh]; never thrown.
class RefreshResult {
  const RefreshResult._(this.status, this.reason);

  static const RefreshResult updated = RefreshResult._(RefreshStatus.updated, null);
  static const RefreshResult unchanged =
      RefreshResult._(RefreshStatus.unchanged, null);
  const RefreshResult.failed(String reason)
      : this._(RefreshStatus.failed, reason);

  final RefreshStatus status;

  /// Set only for [RefreshStatus.failed].
  final String? reason;

  @override
  String toString() => 'RefreshResult($status${reason == null ? '' : ', $reason'})';
}

class _FetchException implements Exception {
  _FetchException(this.message);
  final String message;
  @override
  String toString() => message;
}

const String _manifestName = 'manifest.json';
const String _sigName = 'manifest.sig';

/// Runs [work] away from the UI isolate; [Isolate.run] in the app. What [work]
/// captures and returns must be plain data. Tests of widgets run it in place,
/// because fake time does not wait for isolates.
typedef BackgroundRunner = Future<R> Function<R>(FutureOr<R> Function() work);

class MarketRepository implements MarketSource {
  MarketRepository({
    required http.Client client,
    required Directory cacheDir,
    required SiteVerifier verifier,
    required ServerClock clock,
    Uri? baseUrl,
    String userAgent = 'stockgame/dev',
    Duration timeout = const Duration(seconds: 20),
    int Function()? deviceNowMs,
    BackgroundRunner background = Isolate.run,
  })  : _client = client,
        _root = Directory('${cacheDir.path}${Platform.pathSeparator}market'),
        _verifier = verifier,
        clock = clock,
        _background = background,
        _userAgent = userAgent,
        _timeout = timeout,
        _deviceNowMs = deviceNowMs ?? (() => clock.nowMs() - clock.offsetMs),
        _baseUrl = _normalize(baseUrl ?? Uri.parse(GameConfig.dataBaseUrl));

  static Uri _normalize(Uri u) {
    if (u.scheme != 'https') {
      throw ArgumentError.value(u, 'baseUrl', 'must use https');
    }
    return u.path.endsWith('/') ? u : u.replace(path: '${u.path}/');
  }

  final http.Client _client;
  final Directory _root;
  final SiteVerifier _verifier;
  @override
  final ServerClock clock;
  final String _userAgent;
  final Duration _timeout;
  final int Function() _deviceNowMs;
  final Uri _baseUrl;
  final BackgroundRunner _background;
  final Random _random = Random.secure();

  /// The copy this process has verified and handed out, or is about to. The
  /// disk is not read again for it: damage there is found by the next process.
  _Loaded? _held;

  /// End of the last queued work on the cache directory.
  Future<void> _tail = Future.value();

  /// Bytes received over HTTP so far, including manifest and signature
  /// (NFR-04 counter).
  int bytesDownloaded = 0;

  String _p(String name) => '${_root.path}${Platform.pathSeparator}$name';
  Directory get _current => Directory(_p('current'));
  Directory get _previous => Directory(_p('previous'));
  File get _clockFile => File(_p('clock.json'));

  // ---------------------------------------------------------------- loading

  /// The verified cached snapshot, or null when there is none or it is
  /// damaged. Never throws. Waits for a running refresh, unless a copy is
  /// already loaded.
  @override
  Future<MarketSnapshot?> loadCached() async {
    if (_held case final held?) return held.snapshot;
    return _exclusive(() async {
      if (_held case final held?) return held.snapshot;
      try {
        _restoreClock();
        _recoverPrevious();
        if (!_current.existsSync()) return null;
        final loaded = await _loadInBackground(
            _background, _current.path, _verifier);
        _held = loaded;
        return loaded.snapshot;
      } on Object {
        return null;
      }
    });
  }

  /// Runs [action] when the work queued before it has ended: the files are read
  /// on another isolate, so a swap could otherwise happen in the middle.
  /// [action] must not throw.
  Future<T> _exclusive<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result;
    return result;
  }

  /// If the process died between the two renames of a swap, `current` is
  /// missing but `previous` still holds the last good set.
  void _recoverPrevious() {
    if (!_current.existsSync() && _previous.existsSync()) {
      _previous.renameSync(_current.path);
    }
  }

  void _restoreClock() {
    try {
      if (!_clockFile.existsSync()) return;
      final j = jsonDecode(_clockFile.readAsStringSync());
      if (j is! Map<String, Object?>) return;
      final restored = ServerClock.fromJson(j);
      clock.offsetMs = restored.offsetMs;
      clock.synced = restored.synced;
    } on Object {
      // A bad clock file means an unsynced clock, nothing more.
    }
  }

  Future<void> _persistClock() async {
    try {
      _root.createSync(recursive: true);
      final tmp = File(_p('clock.json.tmp'));
      await tmp.writeAsString(jsonEncode(clock.toJson()), flush: true);
      await tmp.rename(_clockFile.path);
    } on Object {
      // Losing the clock file only costs one re-sync.
    }
  }

  // ---------------------------------------------------------------- refresh

  /// Fetches the manifest and updates the cache. Never throws.
  ///
  /// Overlapping calls share one run (single flight).
  @override
  Future<RefreshResult> refresh() {
    final running = _inFlight;
    if (running != null) return running;
    final run = _exclusive(_refresh).whenComplete(() {
      _inFlight = null;
      // NFR-04 measurement: one line in debug builds only, no personal data.
      assert(() {
        // ignore: avoid_print
        print('market refresh done: bytesDownloaded=$bytesDownloaded');
        return true;
      }());
    });
    _inFlight = run;
    return run;
  }

  Future<RefreshResult>? _inFlight;

  Future<RefreshResult> _refresh() async {
    Directory? staging;
    try {
      _root.createSync(recursive: true);
      _recoverPrevious();
      _cleanStaging();

      final manifestRes = await _get(_manifestName);
      final sigRes = await _get(_sigName);
      final manifestBytes = manifestRes.bytes;
      final sigBytes = sigRes.bytes;

      final held = _held;
      if (held != null && held.isCopyOf(manifestBytes, sigBytes)) {
        // Byte for byte what was already verified, so only the time is new.
        _updateClock(manifestRes);
        await _persistClock();
        return RefreshResult.unchanged;
      }

      final remote = await _checkInBackground(
        _background,
        verifier: _verifier,
        manifestBytes: manifestBytes,
        sigBytes: sigBytes,
        // Without a loaded copy the one on disk has its say.
        currentDir: held == null ? _current.path : null,
      );
      final manifest = remote.manifest;
      _updateClock(manifestRes);

      // A CDN edge may serve a validly signed but older manifest for a while:
      // never roll a healthy copy back to it.
      final mine = held ?? remote.current;
      if (mine != null &&
          (manifest.generatedAtMs < mine.snapshot.manifest.generatedAtMs ||
              mine.isCopyOf(manifestBytes, sigBytes))) {
        _held = mine;
        await _persistClock();
        return RefreshResult.unchanged;
      }

      _verifier.verifyComplete(manifest, manifest.files.keys.toSet());
      staging = Directory(_p('staging-${_randomName()}'))..createSync();
      final missing = await _stageInBackground(
        _background,
        verifier: _verifier,
        manifest: manifest,
        manifestBytes: manifestBytes,
        sigBytes: sigBytes,
        currentDir: _current.path,
        stagingDir: staging.path,
      );
      for (final path in missing) {
        await _storeInBackground(
          _background,
          verifier: _verifier,
          manifest: manifest,
          path: path,
          bytes: (await _get(path)).bytes,
          stagingDir: staging.path,
        );
      }
      // Never trust what was in memory for what gets swapped in: verify what is
      // actually on disk (signature, set, hashes, schema).
      final loaded =
          await _loadInBackground(_background, staging.path, _verifier);

      _swap(staging);
      staging = null;
      _held = loaded;
      await _persistClock();
      return RefreshResult.updated;
    } on Object catch (e) {
      return RefreshResult.failed(e is Exception ? e.toString() : 'unexpected error: $e');
    } finally {
      try {
        if (staging != null && staging.existsSync()) {
          staging.deleteSync(recursive: true);
        }
      } on Object {
        // The next refresh removes it.
      }
    }
  }

  void _updateClock(_Fetched manifest) => clock.updateFromDateHeader(
      manifest.headers['date'], manifest.receivedAtMs);

  void _swap(Directory staging) {
    if (_previous.existsSync()) _previous.deleteSync(recursive: true);
    if (_current.existsSync()) _current.renameSync(_previous.path);
    try {
      staging.renameSync(_current.path);
    } on Object {
      // Roll back so the last good set stays in place.
      if (!_current.existsSync() && _previous.existsSync()) {
        _previous.renameSync(_current.path);
      }
      rethrow;
    }
    if (_previous.existsSync()) {
      try {
        _previous.deleteSync(recursive: true);
      } on Object {
        // Stale previous is removed at the next swap.
      }
    }
  }

  void _cleanStaging() {
    for (final e in _root.listSync(followLinks: false)) {
      final name = e.path.replaceAll('\\', '/').split('/').last;
      if (e is Directory && name.startsWith('staging-')) {
        e.deleteSync(recursive: true);
      }
    }
  }

  String _randomName() => List.generate(
        8,
        (_) => _random.nextInt(16).toRadixString(16),
      ).join();

  // ------------------------------------------------------------------- http

  /// One deadline for the whole request (headers and body).
  Future<_Fetched> _get(String path) {
    final deadline = Stopwatch()..start();
    return _getWithin(path, deadline).timeout(_timeout);
  }

  Future<_Fetched> _getWithin(String path, Stopwatch deadline) async {
    final url = _baseUrl.resolve(path);
    if (url.scheme != 'https' ||
        url.host != _baseUrl.host ||
        !url.path.startsWith(_baseUrl.path)) {
      throw _FetchException('refusing to fetch outside the base URL: $path');
    }
    final request = http.Request('GET', url)
      ..followRedirects = false
      ..headers['User-Agent'] = _userAgent;
    final response = await _client.send(request);
    final status = response.statusCode;
    if (status != 200) {
      // Drain so the connection can be released; ignore the body.
      unawaited(response.stream.drain<void>().catchError((_) {}));
      throw _FetchException(
        status >= 300 && status < 400
            ? 'redirect refused ($status) for $path'
            : 'HTTP $status for $path',
      );
    }
    final length = response.contentLength;
    if (length != null && length > maxFileBytes) {
      throw _FetchException('response too large for $path');
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response.stream) {
      if (deadline.elapsed > _timeout) {
        throw TimeoutException('request exceeded its deadline', _timeout);
      }
      bytesDownloaded += chunk.length;
      if (builder.length + chunk.length > maxFileBytes) {
        throw _FetchException('response too large for $path');
      }
      builder.add(chunk);
    }
    return _Fetched(builder.takeBytes(), response.headers, _deviceNowMs());
  }
}

class _Fetched {
  _Fetched(this.bytes, this.headers, this.receivedAtMs);
  final Uint8List bytes;
  final Map<String, String> headers;
  final int receivedAtMs;
}

/// A set of files that passed every check, with the exact bytes that vouch for
/// it.
class _Loaded {
  _Loaded(this.manifestBytes, this.sigBytes, this.snapshot);
  final Uint8List manifestBytes;
  final Uint8List sigBytes;
  final MarketSnapshot snapshot;

  bool isCopyOf(Uint8List manifest, Uint8List sig) =>
      _same(manifestBytes, manifest) && _same(sigBytes, sig);
}

bool _same(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

// ------------------------------------------------------------------- background
//
// The functions named ...InBackground are top level so that the closures they
// send capture their arguments and nothing else (not the repository, whose HTTP
// client cannot be sent).

Future<_Loaded> _loadInBackground(
  BackgroundRunner run,
  String dir,
  SiteVerifier verifier,
) =>
    run(() => _loadVerified(Directory(dir), verifier));

/// Verifies the downloaded manifest. With [currentDir] it also loads the copy
/// there; `current` is null when that is missing or damaged.
Future<({Manifest manifest, _Loaded? current})> _checkInBackground(
  BackgroundRunner run, {
  required SiteVerifier verifier,
  required Uint8List manifestBytes,
  required Uint8List sigBytes,
  required String? currentDir,
}) =>
    run(() async {
      final manifest = await verifier.verifyManifest(manifestBytes, sigBytes);
      _Loaded? current;
      if (currentDir != null) {
        try {
          current = await _loadVerified(Directory(currentDir), verifier);
        } on Object {
          // Missing or damaged: the refresh repairs it.
        }
      }
      return (manifest: manifest, current: current);
    });

/// Fills [stagingDir] with the manifest, its signature and every file of
/// [currentDir] that is still right. Returns the paths to download.
Future<List<String>> _stageInBackground(
  BackgroundRunner run, {
  required SiteVerifier verifier,
  required Manifest manifest,
  required Uint8List manifestBytes,
  required Uint8List sigBytes,
  required String currentDir,
  required String stagingDir,
}) =>
    run(() {
      final staging = Directory(stagingDir);
      _write(staging, _manifestName, manifestBytes);
      _write(staging, _sigName, sigBytes);
      final missing = <String>[];
      for (final path in manifest.files.keys) {
        final Uint8List bytes;
        try {
          bytes = File('$currentDir${Platform.pathSeparator}$path')
              .readAsBytesSync();
          verifier.verifyFile(manifest, path, bytes);
        } on Object {
          missing.add(path);
          continue;
        }
        _write(staging, path, bytes);
      }
      return missing;
    });

/// Writes a downloaded file to [stagingDir] if it is the one [manifest] lists.
Future<void> _storeInBackground(
  BackgroundRunner run, {
  required SiteVerifier verifier,
  required Manifest manifest,
  required String path,
  required Uint8List bytes,
  required String stagingDir,
}) =>
    run(() {
      verifier.verifyFile(manifest, path, bytes);
      _write(Directory(stagingDir), path, bytes);
    });

/// Reads [dir] from disk and verifies signature, file set, hashes and schema.
/// Throws on any problem.
Future<_Loaded> _loadVerified(Directory dir, SiteVerifier verifier) async {
  final data = _readTree(dir);
  final manifestBytes = data.remove(_manifestName);
  final sigBytes = data.remove(_sigName);
  if (manifestBytes == null || sigBytes == null) {
    throw IntegrityException('manifest or signature missing');
  }
  final manifest = await verifier.verifyManifest(manifestBytes, sigBytes);
  verifier.verifyComplete(manifest, data.keys.toSet());
  for (final path in manifest.files.keys) {
    final bytes = data[path];
    if (bytes == null) throw IntegrityException('missing file: $path');
    verifier.verifyFile(manifest, path, bytes);
  }
  return _Loaded(manifestBytes, sigBytes, _parse(manifest, data));
}

MarketSnapshot _parse(Manifest m, Map<String, Uint8List> data) {
  Object? json(String p) => jsonDecode(utf8.decode(data[p]!));
  Object? gz(String p) => gunzipJson(data[p]!);
  final windows = <TickWindow>[
    for (final ref in m.windows)
      TickWindow.fromJson(gz(ref.path), ref, tickSeconds: m.tickSeconds),
  ]..sort((a, b) => a.startMs.compareTo(b.startMs));
  return MarketSnapshot(
    manifest: m,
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

Map<String, Uint8List> _readTree(Directory dir) {
  final root = dir.absolute.path.replaceAll('\\', '/');
  final out = <String, Uint8List>{};
  for (final e in dir.listSync(recursive: true, followLinks: false)) {
    if (e is! File) continue;
    final rel = e.absolute.path.replaceAll('\\', '/').substring(root.length + 1);
    out[rel] = e.readAsBytesSync();
  }
  return out;
}

void _write(Directory dir, String rel, Uint8List bytes) {
  // The staging root is created once; if it vanished (a concurrent cleanup)
  // fail instead of silently recreating a partial directory.
  if (!dir.existsSync()) {
    throw _FetchException('staging directory disappeared');
  }
  final file = File('${dir.path}${Platform.pathSeparator}$rel');
  file.parent.createSync(recursive: true);
  file.writeAsBytesSync(bytes, flush: true);
}
