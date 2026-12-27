import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';

import 'data/market_repository.dart';
import 'data/market_snapshot.dart';
import 'data/market_source.dart';
import 'domain/market_playback.dart';

enum MarketStatus { loading, live, stale, empty }

/// Owns the current market snapshot and keeps it fresh: loads the cache on
/// start, refreshes right after, when the app returns to the foreground and
/// every [refreshEvery] while it stays there.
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

  /// Done when the cache has been read. No refresh may run before that.
  final _loaded = Completer<void>();
  bool _paused = false;

  /// The running refresh started before or during the last pause.
  bool _inFlightIsOld = false;

  /// The time of a pause, until a refresh from after the resume has ended.
  int? _heldNowMs;
  bool _clockChecked = false;

  /// Whether a refresh that counts has ended since the start, well or not.
  bool _clockTried = false;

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

  /// See [ServerClock.mark] and [ServerClock.timeOf].
  int clockMark() => _source.clock.mark();
  int timeOfMark(int mark) => _source.clock.timeOf(mark);

  /// [nowMs] for what must not show the future even for a moment: the device
  /// clock may have been changed while the app was closed or paused. So until
  /// the first refresh has ended it is at most the time the data was made, and
  /// from a pause until the first refresh after the resume has ended it stands
  /// still. A failed refresh ends both too, and then this is as wrong as
  /// [nowMs] (decided, issue #84).
  int checkedNowMs() {
    final now = _heldNowMs ?? nowMs();
    final snapshot = _snapshot;
    return _clockTried || snapshot == null
        ? now
        : min(now, snapshot.manifest.generatedAtMs);
  }

  /// Whether the server has been reached since the start and the last pause.
  /// If not, [nowMs] may be wrong by as much as the device clock was changed.
  bool get clockChecked => _clockChecked;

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
    WidgetsBinding.instance.addObserver(this);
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
    _loaded.complete();
    _restartTimer();
    await refreshNow();
  }

  /// Starts the period anew. No timer runs in the background: the resume
  /// refreshes anyway.
  void _restartTimer() {
    _timer?.cancel();
    _timer = _paused || _disposed || !_loaded.isCompleted
        ? null
        : Timer.periodic(refreshEvery, (_) => unawaited(refreshNow()));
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
    _inFlightIsOld = _paused;
    if (!_disposed) notifyListeners();
    return run;
  }

  /// Completes when a refresh that started after the last resume has ended, well
  /// or not, so that the clock has had its chance to be corrected. The device
  /// clock may have been changed while the app was paused; a refresh from
  /// before that has read the old one, so it is waited for and followed by
  /// another. Calls share one refresh.
  Future<void> refreshAfterResume() async {
    _paused = false;
    _restartTimer();
    if (!_loaded.isCompleted) await _loaded.future;
    if (_inFlight case final running? when _inFlightIsOld) await running;
    if (!_disposed) await refreshNow();
  }

  Future<void> _refresh() async {
    var latest = _snapshot;
    var reached = false;
    try {
      final result = await _source.refresh();
      if (_disposed) return;
      reached = result.status != RefreshStatus.failed;
      // Without a snapshot, unchanged data is news too: the first load may have
      // failed for a reason that is gone.
      if (result.status == RefreshStatus.updated ||
          result.status == RefreshStatus.unchanged && _snapshot == null) {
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
    if (!_inFlightIsOld) {
      _clockTried = true;
      _heldNowMs = null;
      _clockChecked |= reached;
    }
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
    if (state == AppLifecycleState.paused) {
      _paused = true;
      _heldNowMs ??= nowMs();
      _clockChecked = false;
      _inFlightIsOld = true;
      _restartTimer();
    } else if (state == AppLifecycleState.resumed) {
      unawaited(refreshAfterResume());
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
