import 'dart:async';

import 'package:stockgame/data/market_repository.dart';
import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/data/market_source.dart';
import 'package:stockgame/data/server_clock.dart';

/// Scriptable [MarketSource] for UI and controller tests: no network, a
/// controllable clock, and optional failures or a held-open refresh.
class FakeSource implements MarketSource {
  FakeSource({
    this.cached,
    List<RefreshResult>? results,
    int Function()? deviceNowMs,
  })  : results = results ?? [RefreshResult.unchanged],
        clock = ServerClock(deviceNowMs: deviceNowMs ?? (() => 1000));

  MarketSnapshot? cached;
  final List<RefreshResult> results;
  int refreshCalls = 0;
  int loadCalls = 0;

  /// When set, [loadCached] throws it.
  Object? loadError;

  /// When set, [refresh] throws it.
  Object? refreshError;

  /// When set, [refresh] waits for it before answering.
  Completer<RefreshResult>? refreshGate;

  /// When set, [loadCached] waits for it before answering.
  Completer<void>? loadGate;

  @override
  final ServerClock clock;

  @override
  Future<MarketSnapshot?> loadCached() async {
    loadCalls++;
    await loadGate?.future;
    final error = loadError;
    if (error != null) throw error;
    return cached;
  }

  @override
  Future<RefreshResult> refresh() async {
    final i = refreshCalls < results.length ? refreshCalls : results.length - 1;
    refreshCalls++;
    final error = refreshError;
    if (error != null) throw error;
    final gate = refreshGate;
    if (gate != null) return gate.future;
    return results[i];
  }
}
