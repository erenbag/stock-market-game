import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'package:stockgame/data/market_repository.dart';
import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/data/server_clock.dart';
import 'package:stockgame/data/site_verifier.dart';
import 'package:stockgame/main.dart';
import 'package:stockgame/market_controller.dart';
import 'package:stockgame/ui/monitor/market_list.dart';
import 'package:stockgame/ui/theme.dart';
import 'package:stockgame/ui/widgets/empty_state.dart';
import 'package:stockgame/ui/widgets/stale_banner.dart';

import '../support/fake_market_source.dart';
import '../support/fixture_site.dart';
import '../support/fixture_snapshot.dart';
import '../support/trading_app.dart';

final MarketSnapshot _snap = fixtureSnapshot();
final int _end = _snap.manifest.windows.last.endMs; // 2027-01-02T00:00Z
final int _inside = FixtureSite.nowMs;
const String _bannerText = '⚠ Veri güncel değil · son güncelleme 03:00';

const _failed = RefreshResult.failed('offline');

Future<void> _openMonitor(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('Monitör'));
  await tester.pumpAndSettle();
}

Future<void> _pumpApp(WidgetTester tester, MarketController c) async {
  await tester.binding.setSurfaceSize(const Size(360, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(StockGameApp(controller: c, account: idleAccount(c)));
}

void main() {
  group('offline continuation', () {
    testWidgets('cache + failed refresh inside the window: list, no banner',
        (tester) async {
      final source =
          FakeSource(cached: _snap, results: [_failed], deviceNowMs: () => _inside);
      final c = MarketController(source: source);
      addTearDown(c.dispose);
      await _pumpApp(tester, c);
      await c.start();
      await tester.pumpAndSettle();
      await _openMonitor(tester);
      expect(source.refreshCalls, 1);
      expect(find.byType(StaleBanner), findsNothing);
      expect(find.byType(EmptyState), findsNothing);
      expect(find.byKey(ValueKey('row-${_snap.universe.companies.first.id}')),
          findsOneWidget);
    });

    testWidgets('clock past the last window: banner, last prices, no crash',
        (tester) async {
      final source = FakeSource(
          cached: _snap, results: [_failed], deviceNowMs: () => _end + 5000);
      final c = MarketController(source: source);
      addTearDown(c.dispose);
      await _pumpApp(tester, c);
      await c.start();
      await tester.pumpAndSettle();
      await _openMonitor(tester);
      expect(find.byType(StaleBanner), findsOneWidget);
      expect(find.text(_bannerText), findsOneWidget);
      final banner = tester.widget<Container>(find.descendant(
          of: find.byType(StaleBanner), matching: find.byType(Container)));
      expect((banner.decoration as BoxDecoration?)?.color ?? banner.color,
          AppColors.warning);
      final first = _snap.universe.companies.first;
      expect(find.byKey(ValueKey('row-${first.id}')), findsOneWidget);
      // Last prices are still shown (no dash), at 0.7 opacity.
      expect(find.descendant(of: find.byType(MarketList), matching: find.text('—')),
          findsNothing);
      final opacity = tester.widget<Opacity>(find.ancestor(
          of: find.byKey(ValueKey('row-${first.id}')),
          matching: find.byType(Opacity)));
      expect(opacity.opacity, 0.7);
    });

    testWidgets('banner appears when time crosses the window end, no refresh',
        (tester) async {
      var now = _end - 5000;
      final source =
          FakeSource(cached: _snap, results: [_failed], deviceNowMs: () => now);
      final c = MarketController(source: source);
      addTearDown(c.dispose);
      await _pumpApp(tester, c);
      await c.start();
      await tester.pumpAndSettle();
      await _openMonitor(tester);
      expect(find.byType(StaleBanner), findsNothing);
      now = _end + 5000;
      await tester.pump(const Duration(seconds: 10));
      expect(find.text(_bannerText), findsOneWidget);
      expect(source.refreshCalls, 1);
    });

    testWidgets('reconnect with fresh data removes the banner', (tester) async {
      var now = _end + 5000;
      final source = FakeSource(
          cached: _snap,
          results: [_failed, RefreshResult.updated],
          deviceNowMs: () => now);
      final c = MarketController(source: source);
      addTearDown(c.dispose);
      await _pumpApp(tester, c);
      await c.start();
      await tester.pumpAndSettle();
      await _openMonitor(tester);
      expect(find.byType(StaleBanner), findsOneWidget);
      // The server comes back with a snapshot that covers "now".
      source.cached = _snap;
      now = _inside;
      await c.refreshNow();
      await tester.pump();
      expect(find.byType(StaleBanner), findsNothing);
      expect(c.status, MarketStatus.live);
    });
  });

  group('empty and loading states', () {
    testWidgets('no snapshot yet: progress, title and 1 MB hint',
        (tester) async {
      final source = FakeSource(deviceNowMs: () => _inside)
        ..refreshGate = Completer<RefreshResult>();
      final c = MarketController(source: source);
      addTearDown(c.dispose);
      await _pumpApp(tester, c);
      await tester.pumpAndSettle();
      unawaited(c.start());
      await tester.pump(const Duration(milliseconds: 100));
      // The progress indicator never settles: pump fixed durations.
      await tester.tap(find.bySemanticsLabel('Monitör'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Piyasa yükleniyor…'), findsOneWidget);
      expect(find.text('İlk açılışta yaklaşık 1 MB veri indirilir.'),
          findsOneWidget);
      source.refreshGate!.complete(_failed);
      await tester.pumpAndSettle();
      expect(find.text('Piyasa yükleniyor…'), findsNothing);
    });

    testWidgets('no cache + failed refresh: empty state, retry calls refresh',
        (tester) async {
      final source =
          FakeSource(results: [_failed], deviceNowMs: () => _inside);
      final c = MarketController(source: source);
      addTearDown(c.dispose);
      await _pumpApp(tester, c);
      await c.start();
      await tester.pumpAndSettle();
      await _openMonitor(tester);
      expect(find.text('İnternet bağlantısı yok'), findsOneWidget);
      expect(find.text('Tekrar dene'), findsOneWidget);
      // The office behind the monitor stays usable.
      await tester.tap(find.text('← Ofis'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Monitör'), findsOneWidget);
      await _openMonitor(tester);

      source.cached = _snap;
      source.results
        ..clear()
        ..add(RefreshResult.updated);
      source.refreshCalls = 0;
      await tester.tap(find.text('Tekrar dene'));
      await tester.pumpAndSettle();
      expect(source.refreshCalls, 1);
      expect(find.byType(EmptyState), findsNothing);
      expect(find.byType(StaleBanner), findsNothing);
    });

    testWidgets('retry is disabled while a refresh runs; double tap is safe',
        (tester) async {
      final source =
          FakeSource(results: [_failed], deviceNowMs: () => _inside);
      final c = MarketController(source: source);
      addTearDown(c.dispose);
      await _pumpApp(tester, c);
      await c.start();
      await tester.pumpAndSettle();
      await _openMonitor(tester);
      source.refreshCalls = 0;
      final gate = source.refreshGate = Completer<RefreshResult>();
      await tester.tap(find.text('Tekrar dene'));
      await tester.pump();
      await tester.tap(find.text('Tekrar dene'), warnIfMissed: false);
      await tester.pump();
      expect(source.refreshCalls, 1);
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.onPressed, isNull);
      gate.complete(_failed);
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNotNull);
    });
  });

  group('corrupted cache', () {
    late Directory tmp;
    late Map<String, List<int>> site;
    var served = false;

    setUp(() {
      tmp = Directory.systemTemp.createTempSync('offline_test');
      site = Map.of(FixtureSite.load());
      served = false;
    });
    tearDown(() {
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });

    testWidgets('loadCached is null, UI shows empty, next refresh recovers',
        (tester) async {
      // Write the fixture as a cache, then flip one byte of universe.json.
      final current = Directory('${tmp.path}/market/current');
      for (final e in site.entries) {
        final f = File('${current.path}/${e.key}')
          ..createSync(recursive: true);
        f.writeAsBytesSync(e.value);
      }
      final victim = File('${current.path}/universe.json');
      final bytes = victim.readAsBytesSync();
      bytes[bytes.length ~/ 2] ^= 0x01;
      victim.writeAsBytesSync(bytes);

      final client = MockClient((req) async {
        if (!served) throw const SocketException('offline');
        final rel = req.url.path.substring('/data/'.length);
        final body = site[rel];
        if (body == null) return http.Response('nope', 404);
        return http.Response.bytes(body, 200);
      });
      final repo = MarketRepository(
        client: client,
        cacheDir: tmp,
        verifier: SiteVerifier(FixtureSite.publicKey),
        clock: ServerClock(deviceNowMs: () => _inside),
        baseUrl: Uri.parse('https://example.test/data/'),
      );
      expect(await tester.runAsync(repo.loadCached), isNull);

      final c = MarketController(source: repo);
      addTearDown(c.dispose);
      await _pumpApp(tester, c);
      await tester.runAsync(c.start);
      await tester.pumpAndSettle();
      await _openMonitor(tester);
      expect(find.byType(EmptyState), findsOneWidget);
      expect(c.status, MarketStatus.empty);

      served = true;
      await tester.runAsync(c.refreshNow);
      await tester.pumpAndSettle();
      expect(c.status, MarketStatus.live);
      expect(find.byType(EmptyState), findsNothing);
      expect(find.byType(StaleBanner), findsNothing);
      expect(find.byKey(ValueKey('row-${_snap.universe.companies.first.id}')),
          findsOneWidget);
    });
  });
}
