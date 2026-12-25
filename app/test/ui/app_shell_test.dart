import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:stockgame/data/market_repository.dart';
import 'package:stockgame/main.dart';
import 'package:stockgame/market_controller.dart';
import 'package:stockgame/ui/monitor/monitor_screen.dart';
import 'package:stockgame/ui/news/news_tab.dart';

import '../support/fake_market_source.dart';
import '../support/fixture_snapshot.dart';
import '../support/trading_app.dart';
import '../support/hand_snapshot.dart';

Future<MarketController> pumpApp(
  WidgetTester tester, {
  Locale locale = const Locale('tr'),
  FakeSource? source,
}) async {
  await tester.binding.setSurfaceSize(const Size(360, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final controller = MarketController(source: source ?? FakeSource());
  addTearDown(controller.dispose);
  await tester.pumpWidget(StockGameApp(
      controller: controller,
      account: idleAccount(controller),
      locale: locale));
  await tester.pumpAndSettle();
  return controller;
}

Future<void> openMonitor(WidgetTester tester,
    {String label = 'Monitör'}) async {
  await tester.tap(find.bySemanticsLabel(label));
  // Fixed pumps: the loading spinner (no data yet) never settles.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  group('shell', () {
    testWidgets('opens on the office with bottom tabs and level chip',
        (tester) async {
      await pumpApp(tester);
      expect(find.text('Seviye —'), findsOneWidget);
      expect(find.text('Ofis'), findsOneWidget);
      expect(find.text('Eğitim'), findsOneWidget);
      expect(find.text('Profil'), findsOneWidget);
      expect(find.text('Piyasa'), findsNothing);
    });

    testWidgets('bottom tabs switch to the lessons and the profile',
        (tester) async {
      await pumpApp(tester);
      await tester.tap(find.text('Eğitim'));
      await tester.pumpAndSettle();
      expect(find.text('Al-sat'), findsOneWidget);
      await tester.tap(find.text('Profil'));
      await tester.pumpAndSettle();
      expect(find.text('Al-sat'), findsNothing);
    });

    testWidgets('every icon of the bottom bar stands out from its background',
        (tester) async {
      await pumpApp(tester);
      double contrast(Color a, Color b) {
        final (x, y) = (a.computeLuminance(), b.computeLuminance());
        return (max(x, y) + 0.05) / (min(x, y) + 0.05);
      }

      final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      for (final (tab, icon) in [
        ('Ofis', Icons.home_outlined),
        ('Eğitim', Icons.school_outlined),
        ('Profil', Icons.person_outline),
      ]) {
        // Each has an icon for both states, one of them invisible.
        final icons = find.byIcon(icon, skipOffstage: false).evaluate();
        expect(icons, isNotEmpty);
        for (final element in icons) {
          final color = IconTheme.of(element).color!;
          expect(contrast(color, bar.indicatorColor!), greaterThanOrEqualTo(3),
              reason: '$tab, selected');
          expect(contrast(color, bar.backgroundColor!), greaterThanOrEqualTo(3),
              reason: tab);
        }
      }
    });

    testWidgets('tapping the monitor opens it; "← Ofis" returns',
        (tester) async {
      await pumpApp(tester);
      await openMonitor(tester);
      expect(find.text('Piyasa'), findsOneWidget);
      expect(find.text('Haber'), findsOneWidget);
      expect(find.text('Portföy'), findsOneWidget);
      expect(find.text('Portföy — · Nakit'), findsOneWidget);
      expect(find.text('—'), findsOneWidget); // no account yet

      await tester.tap(find.text('← Ofis'));
      await tester.pumpAndSettle();
      expect(find.text('Seviye —'), findsOneWidget);
      expect(find.text('Haber'), findsNothing);
    });

    testWidgets('Android back returns from the monitor to the office',
        (tester) async {
      await pumpApp(tester);
      await openMonitor(tester);
      expect(find.text('Haber'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Seviye —'), findsOneWidget);
    });

    testWidgets('monitor tabs show their bodies', (tester) async {
      await pumpApp(tester);
      await openMonitor(tester);
      // No market data yet: a spinner, which never settles.
      await tester.tap(find.text('Haber'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(NewsTab), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.text('Portföy'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(NewsTab), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Toplam değer'), findsNothing);
    });

    test('monitor transition is at most 250 ms', () {
      expect(kMonitorTransition.inMilliseconds, lessThanOrEqualTo(250));
    });

    testWidgets('English locale uses English strings', (tester) async {
      await pumpApp(tester, locale: const Locale('en'));
      expect(find.text('Office'), findsOneWidget);
      expect(find.text('Learn'), findsOneWidget);
      expect(find.text('Profile'), findsOneWidget);
      await openMonitor(tester, label: 'Monitor');
      expect(find.text('Market'), findsOneWidget);
      expect(find.text('News'), findsOneWidget);
      expect(find.text('Portfolio'), findsOneWidget);
      expect(find.text('Portfolio — · Cash'), findsOneWidget);
    });
  });

  group('MarketController', () {
    test('is loading, then empty when nothing is cached and refresh fails',
        () async {
      final c = MarketController(
        source: FakeSource(results: [const RefreshResult.failed('offline')]),
      );
      addTearDown(c.dispose);
      expect(c.status, MarketStatus.loading);
      await c.start();
      expect(c.status, MarketStatus.empty);
      expect(c.snapshot, isNull);
      expect(c.lastRefresh, isNull);
    });

    test('cached snapshot gives live status and survives a failed refresh',
        () async {
      final source = FakeSource(
        cached: handSnapshot(),
        results: [const RefreshResult.failed('offline')],
      );
      final c = MarketController(source: source);
      addTearDown(c.dispose);
      await c.start();
      expect(c.status, MarketStatus.live);
      expect(c.playback, isNotNull);
      expect(c.lastRefresh, isNull);
    });

    test('updated refresh reloads the snapshot and sets lastRefresh',
        () async {
      final source = FakeSource(results: [RefreshResult.updated]);
      final c = MarketController(source: source);
      addTearDown(c.dispose);
      var notified = 0;
      c.addListener(() => notified++);
      source.cached = null;
      await c.start();
      expect(c.status, MarketStatus.empty);
      source.cached = handSnapshot();
      await c.refreshNow();
      expect(c.snapshot, isNotNull);
      expect(c.status, MarketStatus.live);
      expect(c.lastRefresh, 1000);
      expect(notified, greaterThan(0));
    });

    List<FlutterErrorDetails> captureErrors() {
      final reported = <FlutterErrorDetails>[];
      final previous = FlutterError.onError;
      FlutterError.onError = reported.add;
      addTearDown(() => FlutterError.onError = previous);
      return reported;
    }

    test('a throwing source still settles to empty and reports the errors',
        () async {
      final reported = captureErrors();
      final source = FakeSource()
        ..loadError = StateError('disk')
        ..refreshError = StateError('net');
      final c = MarketController(source: source);
      addTearDown(c.dispose);
      var notified = 0;
      c.addListener(() => notified++);
      await c.start();
      expect(c.status, MarketStatus.empty);
      expect(notified, greaterThan(0));
      expect(reported.map((d) => d.exception.toString()),
          containsAll(['Bad state: disk', 'Bad state: net']));
      expect(reported.every((d) => d.library == 'market controller'), isTrue);
    });

    test('a throwing refresh keeps the cached snapshot', () async {
      final reported = captureErrors();
      final source = FakeSource(cached: handSnapshot())
        ..refreshError = StateError('net');
      final c = MarketController(source: source);
      addTearDown(c.dispose);
      await c.start();
      expect(c.snapshot, isNotNull);
      expect(c.status, MarketStatus.live);
      expect(reported, hasLength(1));
    });

    test('start is idempotent', () async {
      final source = FakeSource(cached: fixtureSnapshot());
      final c = MarketController(source: source);
      addTearDown(c.dispose);
      await c.start();
      await c.start();
      expect(source.refreshCalls, 1);
      expect(source.loadCalls, 1);
    });

    test('start after dispose does nothing', () async {
      final source = FakeSource();
      final c = MarketController(source: source);
      c.dispose();
      await c.start();
      expect(source.refreshCalls, 0);
      expect(source.loadCalls, 0);
    });

    test('a refresh finishing after dispose neither notifies nor throws',
        () async {
      final gate = Completer<RefreshResult>();
      final source = FakeSource()..refreshGate = gate;
      final c = MarketController(source: source);
      var notified = 0;
      c.addListener(() => notified++);
      final started = c.start();
      await Future<void>.delayed(Duration.zero);
      final before = notified;
      c.dispose();
      gate.complete(RefreshResult.updated);
      await started;
      expect(notified, before);
    });

    testWidgets('resumed lifecycle and the periodic timer refresh',
        (tester) async {
      final source = FakeSource();
      final c = MarketController(
        source: source,
        refreshEvery: const Duration(minutes: 30),
      );
      addTearDown(c.dispose);
      await c.start();
      final base = source.refreshCalls;
      c.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pump();
      expect(source.refreshCalls, base + 1);
      await tester.pump(const Duration(minutes: 30));
      expect(source.refreshCalls, base + 2);
    });
  });
}
