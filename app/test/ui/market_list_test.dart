import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/domain/market_playback.dart';
import 'package:stockgame/domain/money.dart';
import 'package:stockgame/l10n/app_localizations.dart';
import 'package:stockgame/main.dart';
import 'package:stockgame/market_controller.dart';
import 'package:stockgame/ui/monitor/market_list.dart';
import 'package:stockgame/ui/stock/stock_screen.dart';
import 'package:stockgame/ui/theme.dart';
import 'package:stockgame/ui/widgets/change_label.dart';
import 'package:stockgame/ui/widgets/sparkline.dart';

import '../support/fake_market_source.dart';
import '../support/trading_app.dart';
import '../support/fixture_site.dart';
import '../support/fixture_snapshot.dart';

final int _dayStart = MarketPlayback.marketDayStart(1800000000000);
final int _t0 = _dayStart + 2 * hourMs;

Company _co(String id, String name) =>
    Company(id: id, name: name, sectorId: 's', sharesOutstanding: 1000000);

Candle _day(int c) => Candle(tMs: _dayStart - dayMs, o: c, h: c, l: c, c: c);

/// A (+3.10 %, then +5.00 %), B (-5.00 %), C (flat), D (no reference close).
MarketSnapshot _snapshot() {
  final base = fixtureSnapshot();
  return MarketSnapshot(
    manifest: base.manifest,
    universe: Universe(
      sectors: const [],
      companies: [
        _co('A', 'Alfa'),
        _co('B', 'Beta'),
        _co('C', 'Ceta'),
        _co('D', 'Delta'),
      ],
      funds: const [],
    ),
    windows: [
      TickWindow(startMs: _t0, stepMs: 10000, prices: {
        'A': [10310, 10500, 10500],
        'B': [19000, 19000, 19000],
        'C': [3000, 3000, 3000],
        'D': [500, 500, 500],
      }),
    ],
    candles1m: Candles({
      'A': [
        for (var i = 0; i < 5; i++)
          Candle(
              tMs: _t0 - (5 - i) * 60000,
              o: 10000 + i,
              h: 10100,
              l: 9900,
              c: 10000 + i),
      ],
    }),
    candles1h: const Candles({}),
    candles1d: Candles({
      'A': [_day(10000)],
      'B': [_day(20000)],
      'C': [_day(3000)],
    }),
    news: const [],
    funds: const FundNav({}),
    corporate: base.corporate,
  );
}

class MonitorEnv {
  MonitorEnv(this.controller, this.setNow);
  final MarketController controller;
  final void Function(int) setNow;
}

/// Not the header, which has a dash too while there is no account.
Finder inList(String text) =>
    find.descendant(of: find.byType(MarketList), matching: find.text(text));

Future<MonitorEnv> pumpMonitor(
  WidgetTester tester, {
  MarketSnapshot? snapshot,
  int? nowMs,
  Locale locale = const Locale('tr'),
  Size size = const Size(360, 800),
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  var now = nowMs ?? _t0 + 1000;
  final source = FakeSource(cached: snapshot ?? _snapshot(), deviceNowMs: () => now);
  final controller = MarketController(source: source);
  addTearDown(controller.dispose);
  await tester.pumpWidget(StockGameApp(
      controller: controller,
      account: idleAccount(controller),
      locale: locale));
  await controller.start();
  await tester.pumpAndSettle();
  await tester
      .tap(find.bySemanticsLabel(locale.languageCode == 'tr' ? 'Monitör' : 'Monitor'));
  await tester.pumpAndSettle();
  return MonitorEnv(controller, (v) => now = v);
}

void main() {
  group('market list', () {
    testWidgets('rows in universe order with name, price, arrow and percent',
        (tester) async {
      await pumpMonitor(tester);
      final names = ['Alfa', 'Beta', 'Ceta', 'Delta'];
      final ys = [for (final n in names) tester.getTopLeft(find.text(n)).dy];
      expect(ys, [...ys]..sort());
      expect(find.text(formatKurus(10310, 'tr')), findsOneWidget);
      expect(find.text('▲ %3,10'), findsOneWidget);
      expect(find.text(formatKurus(19000, 'tr')), findsOneWidget);
      expect(find.text('▼ %5,00'), findsOneWidget);
    });

    testWidgets('flat has no arrow; missing reference shows a dash',
        (tester) async {
      await pumpMonitor(tester);
      expect(find.text('%0,00'), findsOneWidget);
      expect(inList('—'), findsOneWidget);
    });

    testWidgets('colours follow the sign', (tester) async {
      await pumpMonitor(tester);
      Color colorOf(String t) =>
          tester.widget<Text>(inList(t)).style!.color!;
      expect(colorOf('▲ %3,10'), AppColors.up);
      expect(colorOf('▼ %5,00'), AppColors.down);
      expect(colorOf('%0,00'), AppColors.textMuted);
      expect(colorOf('—'), AppColors.textMuted);
    });

    testWidgets('semantics read the phrase, not the arrow', (tester) async {
      await pumpMonitor(tester);
      final handle = tester.ensureSemantics();
      expect(find.bySemanticsLabel(RegExp('Alfa.*yükseliş %3,10')),
          findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Beta.*düşüş %5,00')),
          findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('▲')), findsNothing);
      handle.dispose();
    });

    testWidgets('advancing the clock 10 s updates the price', (tester) async {
      final env = await pumpMonitor(tester);
      expect(find.text(formatKurus(10310, 'tr')), findsOneWidget);
      env.setNow(_t0 + 11000);
      await tester.pump(const Duration(seconds: 10));
      expect(find.text(formatKurus(10310, 'tr')), findsNothing);
      expect(find.text(formatKurus(10500, 'tr')), findsOneWidget);
      expect(find.text('▲ %5,00'), findsOneWidget);
    });

    testWidgets('before the first window prices are dashes', (tester) async {
      await pumpMonitor(tester, nowMs: _t0 - 5000);
      expect(inList('—'), findsNWidgets(4 * 2));
    });

    tradingTest('header shows the balance, also what is set aside',
        (tester, app) async {
      await tester.tap(find.bySemanticsLabel('Monitör'));
      await tester.pumpAndSettle();
      expect(find.text('₺100.000,00'), findsOneWidget);
      await app.buy(10);
      expect(find.text('₺99.578,58'), findsOneWidget);
      await app.account
          .buyFund(clientOrderId: 'f', fundId: 'F1', amountKurus: 5000000);
      await tester.pump();
      expect(find.text('₺99.578,58'), findsOneWidget);
    });

    testWidgets('header has a dash while there is no account', (tester) async {
      await pumpMonitor(tester);
      expect(find.text('—'), findsNWidgets(2)); // header, change of Delta
      expect(find.text('₺100.000,00'), findsNothing);
    });

    testWidgets('portfolio has a dash while there is no account',
        (tester) async {
      await pumpMonitor(tester);
      await tester.tap(find.text('Portföy'));
      await tester.pumpAndSettle();
      expect(find.text('Toplam değer'), findsOneWidget);
      expect(find.text('Nakit —'), findsOneWidget);
      expect(find.textContaining('Henüz hissen yok'), findsNothing);
    });

    testWidgets('English uses its own phrases and number format',
        (tester) async {
      await pumpMonitor(tester, locale: const Locale('en'));
      expect(find.text('▲ 3.10%'), findsOneWidget);
      expect(find.text(formatKurus(10310, 'en')), findsOneWidget);
    });

    testWidgets('News and Portfolio tabs show the ARB placeholders',
        (tester) async {
      await pumpMonitor(tester);
      await tester.tap(find.text('Haber'));
      await tester.pumpAndSettle();
      expect(find.text('Haberler yakında'), findsOneWidget);
      await tester.tap(find.text('Portföy'));
      await tester.pumpAndSettle();
      expect(find.text('Toplam değer'), findsOneWidget);
    });

    testWidgets('tapping a row opens the stock route with the company id',
        (tester) async {
      await pumpMonitor(tester);
      await tester.tap(find.text('Beta'));
      await tester.pumpAndSettle();
      final ctx = tester.element(find.byType(StockScreen));
      final route = ModalRoute.of(ctx)!;
      expect(route.settings.name, StockScreen.routeName);
      expect(route.settings.arguments, 'B');
      expect(find.text('Beta'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(StockScreen), findsNothing);
    });

    testWidgets('the fixture lists all 20 companies in universe order',
        (tester) async {
      final snap = fixtureSnapshot();
      await pumpMonitor(tester,
          snapshot: snap,
          nowMs: FixtureSite.nowMs,
          size: const Size(360, 3000));
      final names = [for (final c in snap.universe.companies) c.name];
      expect(names, hasLength(20));
      final ys = [for (final n in names) tester.getTopLeft(find.text(n)).dy];
      expect(ys, [...ys]..sort());
    });
  });

  group('ChangeLabel', () {
    Future<void> pump(WidgetTester tester, int? bp) => tester.pumpWidget(
          MaterialApp(
            locale: const Locale('tr'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: ChangeLabel(bp: bp)),
          ),
        );

    testWidgets('positive, negative, zero and null', (tester) async {
      await pump(tester, 310);
      expect(find.text('▲ %3,10'), findsOneWidget);
      await pump(tester, -310);
      expect(find.text('▼ %3,10'), findsOneWidget);
      await pump(tester, 0);
      expect(find.text('%0,00'), findsOneWidget);
      await pump(tester, null);
      expect(find.text('—'), findsOneWidget);
    });

    testWidgets('semantics label per sign', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, 310);
      expect(find.bySemanticsLabel('yükseliş %3,10'), findsOneWidget);
      await pump(tester, -310);
      expect(find.bySemanticsLabel('düşüş %3,10'), findsOneWidget);
      handle.dispose();
    });
  });

  group('sparkline points', () {
    test('short series is kept', () {
      expect(downsampleCloses([1, 2, 3]), [1, 2, 3]);
    });

    test('long series is cut to 60 points keeping first and last', () {
      final closes = [for (var i = 0; i < 1440; i++) i];
      final out = downsampleCloses(closes);
      expect(out.length, lessThanOrEqualTo(60));
      expect(out.first, 0);
      expect(out.last, 1439);
      expect([...out]..sort(), out);
    });

    test('empty stays empty', () {
      expect(downsampleCloses([]), isEmpty);
    });
  });

  group('Sparkline widget', () {
    testWidgets('is excluded from semantics and paints in the given colour',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Sparkline(closes: [1, 3, 2, 5], color: AppColors.up),
      ));
      expect(
        find.descendant(
            of: find.byType(Sparkline), matching: find.byType(ExcludeSemantics)),
        findsWidgets,
      );
      final paint = tester.widget<CustomPaint>(find.descendant(
          of: find.byType(Sparkline), matching: find.byType(CustomPaint)));
      expect((paint.painter! as SparklinePainter).color, AppColors.up);
    });
  });
}
