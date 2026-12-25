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

  test('the checked time stands still from a pause until the next refresh ends',
      () async {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    var now = 1000;
    final source = FakeSource(
        cached: fixtureSnapshot(),
        results: [
          const RefreshResult.failed('offline'),
          RefreshResult.unchanged,
          const RefreshResult.failed('offline'),
        ],
        deviceNowMs: () => now);
    final c = MarketController(source: source);
    addTearDown(c.dispose);
    await c.start();
    expect((c.checkedNowMs(), c.clockChecked), (1000, false));
    await c.refreshNow();
    expect((c.checkedNowMs(), c.clockChecked), (1000, true));

    void state(AppLifecycleState s) =>
        binding.handleAppLifecycleStateChanged(s);
    state(AppLifecycleState.paused);
    now = 9000;
    final old = source.refreshGate = Completer<RefreshResult>();
    unawaited(c.refreshNow()); // while paused: read the clock too early
    state(AppLifecycleState.resumed);
    final after = source.refreshGate = Completer<RefreshResult>();
    old.complete(RefreshResult.unchanged);
    await pumpEventQueue();
    expect((c.checkedNowMs(), c.clockChecked), (1000, false));
    // Paused again before the clock was checked.
    state(AppLifecycleState.paused);
    state(AppLifecycleState.resumed);
    expect(c.checkedNowMs(), 1000);
    source.refreshGate = null;
    after.complete(RefreshResult.unchanged);
    await pumpEventQueue();
    expect((c.checkedNowMs(), c.clockChecked), (9000, false)); // failed
  });

  group('at a cold start the checked time is that of the data', () {
    late int now;
    late FakeSource source;
    late MarketController c;
    late Completer<RefreshResult> first;

    /// Runs until the first refresh, with the device clock 2 h ahead.
    Future<void> start() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      now = noon + 7200000;
      source = FakeSource(
          cached: handSnapshot(generatedAtMs: noon), deviceNowMs: () => now);
      first = source.refreshGate = Completer();
      c = MarketController(source: source);
      addTearDown(c.dispose);
      unawaited(c.start());
      await pumpEventQueue();
      expect(source.refreshCalls, 1);
    }

    void state(AppLifecycleState s) =>
        TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(s);

    test('until the first refresh has ended', () async {
      await start();
      expect((c.checkedNowMs(), c.clockChecked), (noon, false));
      now = noon - 5000; // the data is from a later time than the clock
      expect(c.checkedNowMs(), noon - 5000);
      now = noon + 7200000;
      first.complete(RefreshResult.unchanged);
      await pumpEventQueue();
      expect((c.checkedNowMs(), c.clockChecked), (noon + 7200000, true));
    });

    test('and no longer when that has failed', () async {
      await start();
      first.complete(const RefreshResult.failed('offline'));
      await pumpEventQueue();
      expect((c.checkedNowMs(), c.clockChecked), (noon + 7200000, false));
    });

    test('new data and the time to show it come together', () async {
      await start();
      final told = <(int?, int)>[];
      c.addListener(() =>
          told.add((c.snapshot?.manifest.generatedAtMs, c.checkedNowMs())));
      source.cached = handSnapshot(generatedAtMs: noon + 3600000);
      first.complete(RefreshResult.updated);
      await pumpEventQueue();
      expect(told.toSet(), {(noon + 3600000, noon + 7200000)});
    });

    test('also after a pause during the first refresh', () async {
      await start();
      state(AppLifecycleState.paused);
      expect(c.checkedNowMs(), noon);
      state(AppLifecycleState.resumed);
      final second = source.refreshGate = Completer<RefreshResult>();
      first.complete(RefreshResult.unchanged);
      await pumpEventQueue();
      expect(source.refreshCalls, 2);
      expect((c.checkedNowMs(), c.clockChecked), (noon, false));
      second.complete(RefreshResult.unchanged);
      await pumpEventQueue();
      expect((c.checkedNowMs(), c.clockChecked), (noon + 7200000, true));
    });

    test('also after a pause before the data was read', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      source = FakeSource(
          cached: handSnapshot(generatedAtMs: noon),
          deviceNowMs: () => noon + 7200000)
        ..loadGate = Completer<void>()
        ..refreshGate = Completer<RefreshResult>();
      c = MarketController(source: source);
      addTearDown(c.dispose);
      unawaited(c.start());
      state(AppLifecycleState.paused);
      state(AppLifecycleState.resumed);
      source.loadGate!.complete();
      await pumpEventQueue();
      expect(c.snapshot, isNotNull);
      expect(c.checkedNowMs(), noon);
    });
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

  group('the periodic refresh', () {
    late FakeSource source;
    late MarketController c;

    void state(WidgetTester tester, AppLifecycleState s) =>
        tester.binding.handleAppLifecycleStateChanged(s);

    void create() {
      source = FakeSource(cached: fixtureSnapshot());
      c = MarketController(source: source);
      addTearDown(c.dispose);
    }

    testWidgets('stops in the background and starts again on the resume',
        (tester) async {
      create();
      await c.start();
      await tester.pump(const Duration(minutes: 20));
      state(tester, AppLifecycleState.paused);
      await tester.pump(const Duration(hours: 2));
      expect(source.refreshCalls, 1);

      state(tester, AppLifecycleState.resumed);
      await tester.pump();
      expect(source.refreshCalls, 2);
      await tester.pump(const Duration(minutes: 29));
      expect(source.refreshCalls, 2);
      await tester.pump(const Duration(minutes: 1));
      expect(source.refreshCalls, 3);
    });

    testWidgets('counts from the last resume, with one timer only',
        (tester) async {
      create();
      await c.start();
      await tester.pump(const Duration(minutes: 20));
      state(tester, AppLifecycleState.inactive);
      state(tester, AppLifecycleState.resumed);
      await tester.pump();
      expect(source.refreshCalls, 2);
      await tester.pump(const Duration(minutes: 29));
      expect(source.refreshCalls, 2);
      await tester.pump(const Duration(minutes: 1));
      expect(source.refreshCalls, 3);
      await tester.pump(const Duration(minutes: 30));
      expect(source.refreshCalls, 4);
    });

    testWidgets('does not start while paused during the first load',
        (tester) async {
      create();
      source.loadGate = Completer<void>();
      final started = c.start();
      await tester.pump();
      state(tester, AppLifecycleState.paused);
      source.loadGate!.complete();
      await started;
      expect(source.refreshCalls, 1);
      await tester.pump(const Duration(hours: 2));
      expect(source.refreshCalls, 1);

      state(tester, AppLifecycleState.resumed);
      await tester.pump(const Duration(minutes: 30));
      expect(source.refreshCalls, 3);
    });
  });

  test('unchanged data that could not be loaded at first is picked up',
      () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final source = FakeSource();
    final c = MarketController(source: source);
    addTearDown(c.dispose);
    await c.start();
    expect(c.status, MarketStatus.empty);
    source.cached = fixtureSnapshot();
    await c.refreshNow();
    expect(c.snapshot, same(source.cached));
    expect(c.playback, isNotNull);
  });
}
