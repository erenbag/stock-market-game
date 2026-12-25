import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/data/market_repository.dart';
import 'package:stockgame/market_controller.dart';

import '../support/fake_market_source.dart';
import '../support/fixture_snapshot.dart';
import '../support/hand_snapshot.dart';
import '../support/trading_desk.dart' show noon, ticksFrom;

void main() {
  test('a refresh from before a pause does not count after the resume',
      () async {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    final source = FakeSource(cached: fixtureSnapshot());
    final c = MarketController(source: source);
    addTearDown(c.dispose);
    await c.start();
    final before = source.refreshGate = Completer<RefreshResult>();
    unawaited(c.refreshNow());
    expect(source.refreshCalls, 2);

    binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    var done = false;
    unawaited(c.refreshAfterResume().then((_) => done = true));
    await pumpEventQueue();
    expect(source.refreshCalls, 2);

    final after = source.refreshGate = Completer<RefreshResult>();
    before.complete(RefreshResult.unchanged);
    await pumpEventQueue();
    expect(source.refreshCalls, 3);
    expect(done, isFalse);
    after.complete(RefreshResult.unchanged);
    await pumpEventQueue();
    expect(source.refreshCalls, 3);
    expect(done, isTrue);
  });

  test('new market data replaces the playback too', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final old = handSnapshot(windows: [
      ticksFrom(noon, {'C1': [4210]}),
    ]);
    final fresh = handSnapshot(windows: [
      ticksFrom(noon, {'C1': [4210, 4230]}),
    ]);
    final source = FakeSource(
        cached: old,
        results: [const RefreshResult.failed('offline'), RefreshResult.updated],
        deviceNowMs: () => noon + 10000);
    final c = MarketController(source: source);
    addTearDown(c.dispose);
    await c.start();
    expect(c.playback!.snapshot, same(old));
    expect(c.status, MarketStatus.stale);

    source.cached = fresh;
    await c.refreshNow();
    expect(c.snapshot, same(fresh));
    expect(c.playback!.snapshot, same(fresh));
    expect(c.status, MarketStatus.live);
  });

  testWidgets('a resume during the initial cache load does not start a refresh',
      (tester) async {
    final source = FakeSource(
      cached: fixtureSnapshot(),
      results: [RefreshResult.unchanged],
    )..loadGate = Completer<void>();
    final c = MarketController(source: source);
    addTearDown(c.dispose);

    final started = c.start();
    await tester.pump();
    expect(source.loadCalls, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(source.refreshCalls, 0);

    source.loadGate!.complete();
    await started;
    expect(source.refreshCalls, 1);
  });
}
