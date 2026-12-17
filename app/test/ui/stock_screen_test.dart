import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:stockgame/app_scope.dart';
import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/domain/chart_series.dart';
import 'package:stockgame/domain/market_playback.dart';
import 'package:stockgame/domain/money.dart';
import 'package:stockgame/l10n/app_localizations.dart';
import 'package:stockgame/market_controller.dart';
import 'package:stockgame/ui/stock/price_chart.dart';
import 'package:stockgame/ui/stock/stock_screen.dart';
import 'package:stockgame/ui/theme.dart';
import 'package:stockgame/ui/widgets/stale_banner.dart';

import '../support/fake_market_source.dart';
import '../support/fixture_snapshot.dart';

final int _dayStart = MarketPlayback.marketDayStart(1800000000000);
final int _t0 = _dayStart + 2 * hourMs;

MarketSnapshot _snapshot() {
  final base = fixtureSnapshot();
  return MarketSnapshot(
    manifest: base.manifest,
    universe: const Universe(
      sectors: [Sector(id: 'tech', nameKey: 'sector_tech', risk: 6)],
      companies: [Company(id: 'A', name: 'Alfa', sectorId: 'tech')],
      funds: [],
    ),
    windows: [
      TickWindow(startMs: _t0, stepMs: 10000, prices: {
        'A': [10310, 10500, 10500],
      }),
    ],
    candles1m: const Candles({}),
    candles1h: const Candles({}),
    candles1d: Candles({
      'A': [
        Candle(tMs: _dayStart - dayMs, o: 10000, h: 10000, l: 10000, c: 10000)
      ],
    }),
    news: const [],
    funds: const FundNav({}),
  );
}

class Call {
  Call(this.period, this.nowMs);
  final ChartPeriod period;
  final int nowMs;
}

class Env {
  Env(this.calls, this.setNow);
  final List<Call> calls;
  final void Function(int) setNow;
}

Future<Env> _pump(
  WidgetTester tester, {
  String id = 'A',
  int? nowMs,
  Locale locale = const Locale('tr'),
}) async {
  await tester.binding.setSurfaceSize(const Size(360, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  var now = nowMs ?? _t0 + 1000;
  final source = FakeSource(cached: _snapshot(), deviceNowMs: () => now);
  final controller = MarketController(source: source);
  addTearDown(controller.dispose);
  await controller.start();
  final calls = <Call>[];
  await tester.pumpWidget(AppScope(
    controller: controller,
    child: MaterialApp(
      locale: locale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: StockScreen(
        companyId: id,
        seriesBuilder: (s, cid, period, n) {
          calls.add(Call(period, n));
          return [
            Candle(tMs: n - 60000, o: 100, h: 200, l: 50, c: 100),
            Candle(tMs: n, o: 100, h: 200, l: 50, c: 100 + n % 1000),
          ];
        },
      ),
    ),
  ));
  await tester.pump();
  return Env(calls, (v) => now = v);
}

void main() {
  testWidgets('shows name, sector, price, change, selector, buttons',
      (tester) async {
    await _pump(tester);
    expect(find.text('Alfa'), findsOneWidget);
    expect(find.text('A · Teknoloji'), findsOneWidget);
    expect(find.text(formatKurus(10310, 'tr')), findsOneWidget);
    expect(find.text('▲ %3,10'), findsOneWidget);
    expect(find.text('bugün'), findsOneWidget);
    for (final t in ['1G', '1H', '1A', 'Tümü']) {
      expect(find.text(t), findsOneWidget);
    }
    expect(find.text('AL'), findsOneWidget);
    expect(find.text('SAT'), findsOneWidget);
    expect(find.text('Alım satım yakında açılacak'), findsOneWidget);
    expect(find.byType(PriceChart), findsOneWidget);
  });

  testWidgets('default period is 1G and the chart gets that series',
      (tester) async {
    final env = await _pump(tester);
    expect(env.calls.last.period, ChartPeriod.day);
  });

  testWidgets('changing period passes that period to the series builder',
      (tester) async {
    final env = await _pump(tester);
    await tester.tap(find.text('1H'));
    await tester.pump();
    expect(env.calls.last.period, ChartPeriod.week);
    await tester.tap(find.text('1A'));
    await tester.pump();
    expect(env.calls.last.period, ChartPeriod.month);
    await tester.tap(find.text('Tümü'));
    await tester.pump();
    expect(env.calls.last.period, ChartPeriod.all);
    await tester.tap(find.text('1G'));
    await tester.pump();
    expect(env.calls.last.period, ChartPeriod.day);
  });

  testWidgets('BUY and SELL are disabled and have semantics labels',
      (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);
    final buttons =
        tester.widgetList<FilledButton>(find.byType(FilledButton)).toList();
    expect(buttons, hasLength(2));
    for (final b in buttons) {
      expect(b.onPressed, isNull);
    }
    expect(find.bySemanticsLabel('Al, yakında'), findsOneWidget);
    expect(find.bySemanticsLabel('Sat, yakında'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('News button opens the coming-soon sheet', (tester) async {
    await _pump(tester);
    await tester.tap(find.text('Haber'));
    await tester.pumpAndSettle();
    expect(find.text('Haberler yakında'), findsOneWidget);
  });

  testWidgets('10 s later the price and the last chart point update',
      (tester) async {
    final env = await _pump(tester);
    expect(find.text(formatKurus(10310, 'tr')), findsOneWidget);
    final newNow = _t0 + 11000;
    env.setNow(newNow);
    await tester.pump(const Duration(seconds: 10));
    expect(find.text(formatKurus(10310, 'tr')), findsNothing);
    expect(find.text(formatKurus(10500, 'tr')), findsOneWidget);
    expect(env.calls.last.nowMs, newNow);
    final chart = tester.widget<PriceChart>(find.byType(PriceChart));
    expect(chart.closes.last, 100 + newNow % 1000);
  });

  testWidgets('chart colour follows the sign of today change', (tester) async {
    await _pump(tester);
    expect(tester.widget<PriceChart>(find.byType(PriceChart)).color,
        AppColors.up);
  });

  testWidgets('stale data shows the banner', (tester) async {
    await _pump(tester, nowMs: _t0 + 10 * 3600 * 1000);
    expect(find.byType(StaleBanner), findsOneWidget);
  });

  testWidgets('unknown company shows not-found with a back button',
      (tester) async {
    await _pump(tester, id: 'ZZZ');
    expect(tester.takeException(), isNull);
    expect(find.text('Hisse bulunamadı'), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);
  });

  testWidgets('AL and SAT are exposed as disabled buttons', (tester) async {
    final h = tester.ensureSemantics();
    await _pump(tester);
    for (final label in ['Al, yakında', 'Sat, yakında']) {
      expect(
        tester.getSemantics(find.bySemanticsLabel(label)),
        matchesSemantics(
          label: label,
          isButton: true,
          hasEnabledState: true,
          isEnabled: false,
        ),
      );
    }
    h.dispose();
  });

  testWidgets('no snapshot yet shows a loading body, not not-found',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = MarketController(source: FakeSource());
    addTearDown(controller.dispose);
    await tester.pumpWidget(AppScope(
      controller: controller,
      child: MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: const StockScreen(companyId: 'A'),
      ),
    ));
    await tester.pump();
    expect(find.text('Hisse bulunamadı'), findsNothing);
    expect(find.text('Hisse yükleniyor…'), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);
  });

  testWidgets('English strings', (tester) async {
    await _pump(tester, locale: const Locale('en'));
    expect(find.text('A · Technology'), findsOneWidget);
    expect(find.text('BUY'), findsOneWidget);
    expect(find.text('SELL'), findsOneWidget);
    expect(find.text('All'), findsOneWidget);
  });
}
