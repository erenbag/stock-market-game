import 'dart:async';

import 'package:flutter/widgets.dart';

import 'data/market_repository.dart';
import 'data/market_snapshot.dart';
import 'data/market_source.dart';
import 'domain/market_playback.dart';

enum MarketStatus { loading, live, stale, empty }

/// Owns the current market snapshot and keeps it fresh: loads the cache on
/// start, refreshes right after, when the app returns to the foreground and
/// every [refreshEvery].
class MarketController extends ChangeNotifier with WidgetsBindingObserver {
  MarketController({
    required MarketSource source,
    this.refreshEvery = const Duration(minutes: 30),
  }) : _source = source; // ignore: prefer_initializing_formals

  final MarketSource _source;
  final Duration refreshEvery;

  MarketSnapshot? _snapshot;
  MarketPlayback? _playback;
  int? _lastRefresh;
  bool _settled = false;
  bool _started = false;
  bool _disposed = false;
  Timer? _timer;
  Future<void>? _inFlight;

  /// True while a refresh is running (the retry button disables itself).
  bool get refreshing => _inFlight != null;

  MarketSnapshot? get snapshot => _snapshot;
  MarketPlayback? get playback => _playback;

  /// Server time (ms) of the last successful refresh; null before the first.
  int? get lastRefresh => _lastRefresh;

  /// True once the first refresh attempt has finished and there is market data:
  /// the refresh worked, or it failed and the cache is used. It stays true.
  ///
  /// The attempt is what matters, because it corrects the clock: until then
  /// [nowMs] rests on the offset saved by an earlier run. After a failed one
  /// (offline start) it still does. A device clock that was moved ahead since
  /// then makes [nowMs] too late; the ledger's cursor then goes forward too
  /// far, but never past the last published tick, and trading is closed as
  /// `clockBehind` from the moment the clock is corrected until the real time
  /// reaches the cursor.
  bool get settled => _settled && _snapshot != null;

  /// Whether a server time was seen, now or in an earlier run.
  bool get clockSynced => _source.clock.synced;

  /// Server-estimated "now" in epoch ms.
  int nowMs() => _source.clock.nowMs();

  MarketStatus get status {
    final playback = _playback;
    if (playback == null) {
      return _settled ? MarketStatus.empty : MarketStatus.loading;
    }
    return playback.status(nowMs()) == PlaybackStatus.stale
        ? MarketStatus.stale
        : MarketStatus.live;
  }

  Future<void> start() async {
    if (_started || _disposed) return;
    _started = true;
    MarketSnapshot? cached;
    try {
      cached = await _source.loadCached();
    } on Object catch (e, st) {
      // An unreadable cache is the same as no cache.
      _report(e, st);
    }
    if (_disposed) return;
    _setSnapshot(cached);
    // Only now: a resume or timer refresh must not race the initial load.
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(refreshEvery, (_) => unawaited(refreshNow()));
    await refreshNow();
  }

  /// Single-flight: a call during a running refresh joins it.
  Future<void> refreshNow() {
    final running = _inFlight;
    if (running != null) return running;
    final run = _refresh().whenComplete(() {
      _inFlight = null;
      if (!_disposed) notifyListeners();
    });
    _inFlight = run;
    if (!_disposed) notifyListeners();
    return run;
  }

  Future<void> _refresh() async {
    var latest = _snapshot;
    try {
      final result = await _source.refresh();
      if (_disposed) return;
      if (result.status == RefreshStatus.updated) {
        final fresh = await _source.loadCached();
        if (_disposed) return;
        if (fresh != null) latest = fresh;
        _lastRefresh = nowMs();
      } else if (result.status == RefreshStatus.unchanged) {
        _lastRefresh = nowMs();
      }
    } on Object catch (e, st) {
      // The source should not throw; if it does, keep what we have.
      _report(e, st);
    }
    if (_disposed) return;
    _settled = true;
    _setSnapshot(latest);
  }

  void _report(Object error, StackTrace stack) {
    FlutterError.reportError(FlutterErrorDetails(
      exception: error,
      stack: stack,
      library: 'market controller',
    ));
  }

  /// The only place that sets [snapshot] and [playback], which belong together.
  void _setSnapshot(MarketSnapshot? snapshot) {
    if (_disposed) return;
    if (!identical(snapshot, _snapshot) || _playback == null) {
      _snapshot = snapshot;
      _playback = snapshot == null ? null : MarketPlayback(snapshot);
    }
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(refreshNow());
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
