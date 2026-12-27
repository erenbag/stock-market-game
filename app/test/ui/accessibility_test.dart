import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:stockgame/main.dart';
import 'package:stockgame/market_controller.dart';
import 'package:stockgame/data/market_repository.dart';
import 'package:stockgame/account_controller.dart';

import '../support/fake_market_source.dart';
import '../support/fixture_site.dart';
import '../support/fixture_snapshot.dart';
import '../support/chart_market.dart';
import '../support/news_market.dart';
import '../support/trading_app.dart';
import '../support/trading_desk.dart' show noon;

const _failed = RefreshResult.failed('offline');
final _snap = fixtureSnapshot();
final _end = _snap.manifest.windows.last.endMs;

Future<MarketController> _pump(
  WidgetTester tester, {
  bool large = true,
  bool withData = true,
  bool stale = false,
}) async {
  PackageInfo.setMockInitialValues(
      appName: 'stockgame',
      packageName: 'io.github.erenbag.stockgame',
      version: '0.2.0',
      buildNumber: '2',
      buildSignature: '');
  await tester.binding.setSurfaceSize(const Size(360, 640));
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.textScaleFactorTestValue = large ? 2.0 : 1.0;
  addTearDown(() {
    tester.binding.setSurfaceSize(null);
    tester.view.resetDevicePixelRatio();
    tester.platformDispatcher.clearAllTestValues();
  });
  final source = FakeSource(
    cached: withData ? _snap : null,
    results: [_failed],
    deviceNowMs: () => stale ? _end + 5000 : FixtureSite.nowMs,
  );
  final c = MarketController(source: source);
  addTearDown(c.dispose);
  await tester.pumpWidget(StockGameApp(controller: c, account: idleAccount(c)));
  await c.start();
  await tester.pumpAndSettle();
  return c;
}

Future<void> _openMonitor(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('Monitör'));
  await tester.pumpAndSettle();
}

Future<void> _guidelines(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
}

// Contrast is scale-independent, so textContrastGuideline runs at 100% only.
void main() {
  for (final large in [true, false]) {
    final tag = large ? '200%' : '100%';
    group('accessibility $tag', () {
      testWidgets('office', (tester) async {
        final h = tester.ensureSemantics();
        await _pump(tester, large: large);
        expect(tester.takeException(), isNull);
        await _guidelines(tester);
        if (!large) await expectLater(tester, meetsGuideline(textContrastGuideline));
        h.dispose();
      });

      testWidgets('office monitor exposes a tap action', (tester) async {
        final h = tester.ensureSemantics();
        await _pump(tester, large: large);
        final node = tester.getSemantics(find.bySemanticsLabel('Monitör'));
        expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
        h.dispose();
      });

      for (final tab in ['Piyasa', 'Haber', 'Portföy']) {
        testWidgets('monitor $tab', (tester) async {
          final h = tester.ensureSemantics();
          await _pump(tester, large: large);
          await _openMonitor(tester);
          await tester.tap(find.text(tab));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await _guidelines(tester);
          if (!large) {
            await expectLater(tester, meetsGuideline(textContrastGuideline));
          }
          h.dispose();
        });
      }

      testWidgets('stock', (tester) async {
        final h = tester.ensureSemantics();
        await _pump(tester, large: large);
        await _openMonitor(tester);
        await tester.tap(find.byKey(
            ValueKey('row-${_snap.universe.companies.first.id}')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await _guidelines(tester);
        if (!large) await expectLater(tester, meetsGuideline(textContrastGuideline));
        h.dispose();
      });

      for (final tab in ['Eğitim', 'Profil']) {
        testWidgets(tab, (tester) async {
          final h = tester.ensureSemantics();
          await _pump(tester, large: large);
          await tester.tap(find.text(tab));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await _guidelines(tester);
          if (!large) {
            await expectLater(tester, meetsGuideline(textContrastGuideline));
          }
          h.dispose();
        });
      }

      testWidgets('empty state', (tester) async {
        final h = tester.ensureSemantics();
        await _pump(tester, large: large, withData: false);
        await _openMonitor(tester);
        expect(tester.takeException(), isNull);
        await _guidelines(tester);
        if (!large) await expectLater(tester, meetsGuideline(textContrastGuideline));
        h.dispose();
      });

      testWidgets('stale banner', (tester) async {
        final h = tester.ensureSemantics();
        await _pump(tester, large: large, stale: true);
        await _openMonitor(tester);
        expect(find.textContaining('Veri güncel değil'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await _guidelines(tester);
        if (!large) await expectLater(tester, meetsGuideline(textContrastGuideline));
        h.dispose();
      });
    });

    group('chart tools and value table $tag', () {
      final scale = large ? 2.0 : 1.0;
      Future<void> check(WidgetTester tester) async {
        expect(tester.takeException(), isNull);
        await _guidelines(tester);
        if (!large) {
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        }
      }

      Future<void> tap(WidgetTester tester, String text) async {
        await tester.ensureVisible(find.text(text));
        await tester.pumpAndSettle();
        await tester.tap(find.text(text));
        await tester.pumpAndSettle();
      }

      for (final locale in const [Locale('tr'), Locale('en')]) {
        final tr = locale.languageCode == 'tr';
        final name = locale.languageCode;
        tradingTest('unlocked, $name', market: () => chartMarket(hours: 720),
            locale: locale, textScale: scale, (tester, app) async {
          final h = tester.ensureSemantics();
          tester.view.physicalSize = const Size(360, 2000);
          await app.openStock();
          await check(tester);
          await tap(tester, tr ? '1A' : '1M');
          await tap(tester, tr ? 'Göstergeler' : 'Indicators');
          await check(tester);
          await tap(tester, tr ? 'Mum' : 'Candles');
          await check(tester);
          h.dispose();
        });

        tradingTest('locked, $name', startLevel: 1, locale: locale,
            textScale: scale, (tester, app) async {
          final h = tester.ensureSemantics();
          tester.view.physicalSize = const Size(360, 2000);
          await app.openStock();
          await check(tester);
          h.dispose();
        });

        for (final level in [2, 3]) {
          tradingTest('value table at level $level, $name',
              startLevel: level, market: valuationMarket,
              locale: locale, textScale: scale, (tester, app) async {
            final h = tester.ensureSemantics();
            tester.view.physicalSize = const Size(360, 2000);
            await tester.tap(find.bySemanticsLabel(tr ? 'Monitör' : 'Monitor'));
            await tester.pumpAndSettle();
            await tester.tap(find.text(tr ? 'Değer' : 'Value'));
            await tester.pumpAndSettle();
            await check(tester);
            h.dispose();
          });
        }
      }
    });

    group('news $tag', () {
      final scale = large ? 2.0 : 1.0;
      Future<void> check(WidgetTester tester) async {
        expect(tester.takeException(), isNull);
        await _guidelines(tester);
        if (!large) {
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        }
      }

      tradingTest('list, dots and window', market: () => newsMarket(longNews),
          height: 640, textScale: scale, (tester, app) async {
        final h = tester.ensureSemantics();
        await _openMonitor(tester);
        await check(tester); // the dot on the tab
        await tester.tap(find.byType(Tab).at(1));
        await tester.pumpAndSettle();
        await check(tester);
        await tester.drag(find.byType(ListView), const Offset(0, -3000));
        await tester.pumpAndSettle();
        await check(tester);
        await tester.tap(find.byType(Tab).first);
        await tester.pumpAndSettle();
        await app.openStock('SFBT');
        await app.tickAt(noon + 10000);
        await check(tester); // the dot on the button
        await tester.tap(find.text('Haber'));
        await tester.pumpAndSettle();
        await check(tester);
        h.dispose();
      });
    });

    group('trade sheet $tag', () {
      final scale = large ? 2.0 : 1.0;
      Future<void> check(WidgetTester tester) async {
        expect(tester.takeException(), isNull);
        await _guidelines(tester);
        if (!large) {
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        }
      }

      tradingTest('buy, with the keyboard, and too much', height: 640,
          textScale: scale, (tester, app) async {
        final h = tester.ensureSemantics();
        await app.openStock();
        await app.openSheet('AL');
        await check(tester);
        for (final label in ['Kapat', 'Adedi azalt', 'Adedi artır']) {
          expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
        }
        expect(find.bySemanticsLabel('En çok, 2.372 adet'), findsOneWidget);

        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.enterText(find.byType(TextField), '999999999999');
        await tester.pumpAndSettle();
        await check(tester);
        final button = find.byKey(const ValueKey('trade-confirm'));
        expect(tester.getRect(button).bottom, lessThanOrEqualTo(340));
        h.dispose();
      });

      // High enough that the screen behind need not scroll at 100%: a button
      // that is partly scrolled away would count as too small.
      tradingTest('sell and its result', height: 720, textScale: scale,
          (tester, app) async {
        final h = tester.ensureSemantics();
        await app.buy(1000);
        await app.openStock();
        await app.openSheet('SAT');
        await check(tester);
        await tester.tap(find.byKey(const ValueKey('trade-confirm')));
        await tester.pumpAndSettle();
        expect(find.textContaining('1 adet satıldı'), findsOneWidget);
        await check(tester);
        h.dispose();
      });

      tradingTest('concentration warning', height: 640, textScale: scale,
          (tester, app) async {
        final h = tester.ensureSemantics();
        await app.openStock();
        await app.openSheet('AL');
        await tester.enterText(find.byType(TextField), '1200');
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('trade-confirm')));
        await tester.pumpAndSettle();
        expect(find.text('Emin misin?'), findsOneWidget);
        await check(tester);
        h.dispose();
      });

      tradingTest('lesson pop-up', height: 640, textScale: scale,
          lessonPopups: true, (tester, app) async {
        final h = tester.ensureSemantics();
        await app.openStock();
        expect(find.text('Dersi aç'), findsOneWidget);
        await check(tester);
        for (final label in ['Şimdi değil', 'Dersi aç']) {
          await tester.ensureVisible(find.text(label));
          await tester.pumpAndSettle();
          expect(find.text(label).hitTestable(), findsOneWidget);
        }
        await tester.tap(find.text('Şimdi değil'));
        await tester.pumpAndSettle();
        h.dispose();
      });

      tradingTest('lesson list, from top to bottom', height: 640,
          textScale: scale, (tester, app) async {
        final h = tester.ensureSemantics();
        await app.account.completeLesson('al-sat');
        await tester.tap(find.text('Eğitim'));
        await tester.pumpAndSettle();
        await check(tester);
        final last = find.text('Çeşitlendirme');
        for (var i = 0; i < 20 && last.hitTestable().evaluate().isEmpty; i++) {
          await tester.drag(find.byType(ListView), const Offset(0, -300));
          await tester.pumpAndSettle();
          await check(tester);
        }
        expect(last.hitTestable(), findsOneWidget);
        h.dispose();
      });

      for (final level in [1, 3]) {
        tradingTest('level window at level $level', height: 640,
            startLevel: level, textScale: scale, (tester, app) async {
          final h = tester.ensureSemantics();
          await check(tester);
          await tester.tap(find.textContaining('Seviye $level · '));
          await tester.pumpAndSettle();
          await check(tester);
          await tester.drag(
              find.byType(SingleChildScrollView), const Offset(0, -3000));
          await tester.pumpAndSettle();
          await check(tester);
          expect(
              find
                  .text(level == 1 ? 'Derslere git' : 'Tamam')
                  .hitTestable(),
              findsOneWidget);
          h.dispose();
        });
      }

      tradingTest('new level', height: 640, startLevel: 3, levelUp: true,
          textScale: scale, (tester, app) async {
        final h = tester.ensureSemantics();
        await tester.pumpAndSettle();
        await check(tester);
        await tester.ensureVisible(find.text('Devam'));
        await tester.pumpAndSettle();
        await check(tester);
        await tester.tap(find.text('Devam'));
        await tester.pumpAndSettle();
        expect(find.text('Devam'), findsNothing);
        h.dispose();
      });

      tradingTest('locked fund and stop-loss', market: fundMarket, height: 640,
          startLevel: 1, textScale: scale, (tester, app) async {
        final h = tester.ensureSemantics();
        await app.buy(10);
        await _openMonitor(tester);
        await tester.tap(find.text('Fon'));
        await tester.pumpAndSettle();
        await check(tester);
        await tester.tap(find.byType(Tab).last);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
            find.byKey(const ValueKey('stop-C1')), 100,
            scrollable: find
                .descendant(
                    of: find.byType(CustomScrollView),
                    matching: find.byType(Scrollable))
                .first);
        await tester.pumpAndSettle();
        await check(tester);
        await app.openFund('TKFN');
        await tester.ensureVisible(find.text('Şartları gör'));
        await tester.pumpAndSettle();
        await check(tester);
        h.dispose();
      });

      for (final (id, wrong, right) in [
        ('mum-grafikleri', 'Yükseliş mumu', 'Düşüş mumu'),
        ('komisyon', '10 TL', '100 TL'),
        ('trend', '40, 47, 40, 47, 40, 47', '40, 43, 41, 45, 43, 47'),
      ]) {
        tradingTest('lesson $id, wrong, not stored and done', height: 640,
            textScale: scale, (tester, app) async {
          final h = tester.ensureSemantics();
          await app.openLesson(id);
          await check(tester);
          Future<void> tap(String text) async {
            await tester.scrollUntilVisible(find.text(text), 100,
                scrollable: find.byType(Scrollable).last);
            await tester.pumpAndSettle();
            await check(tester);
            await tester.ensureVisible(find.text(text));
            await tester.pumpAndSettle();
            await tester.tap(find.text(text));
            await tester.pumpAndSettle();
            await check(tester);
          }

          await tap(wrong);
          app.account.failNextLesson = true;
          await tap(right);
          await tap('Tekrar dene');
          expect(app.account.progress!.lessonsDone.keys, [id]);
          await tester.drag(
              find.byType(SingleChildScrollView), const Offset(0, -3000));
          await tester.pumpAndSettle();
          await check(tester);
          h.dispose();
        });
      }

      for (final block in TradeBlock.values) {
        tradingTest('closed: ${block.name}', height: 640, textScale: scale,
            (tester, app) async {
          final h = tester.ensureSemantics();
          await app.openStock();
          await app.openSheet('AL');
          app.account.closeTrading(block);
          await tester.pumpAndSettle();
          await check(tester);
          h.dispose();
        });
      }

      tradingTest('fund list and fund', market: fundMarket, height: 640,
          textScale: scale, (tester, app) async {
        final h = tester.ensureSemantics();
        await _openMonitor(tester);
        await tester.tap(find.text('Fon'));
        await tester.pumpAndSettle();
        await check(tester);
        await app.orderFund(amountKurus: 10000);
        await app.openFund();
        await check(tester);
        expect(find.bySemanticsLabel('DNGE, risk 7 üzerinden 3'),
            findsOneWidget);
        await tester.drag(
            find.byType(SingleChildScrollView), const Offset(0, -2000));
        await tester.pumpAndSettle();
        await check(tester);
        expect(
            find.bySemanticsLabel('Emri iptal et, Bekleyen alış · ₺100,00'),
            findsOneWidget);
        app.account.closeTrading(TradeBlock.pricesMissing);
        await tester.pumpAndSettle();
        await check(tester);
        h.dispose();
      });

      tradingTest('fund buy, with the keyboard, too much and closed',
          market: fundMarket, height: 640, textScale: scale,
          (tester, app) async {
        final h = tester.ensureSemantics();
        await app.openFund();
        await app.openSheet('AL');
        await check(tester);
        expect(find.bySemanticsLabel('En çok, ₺99.900,10'), findsOneWidget);

        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.enterText(find.byType(TextField), '99999999');
        await tester.pumpAndSettle();
        await check(tester);
        final button = find.byKey(const ValueKey('fund-confirm'));
        expect(tester.getRect(button).bottom, lessThanOrEqualTo(340));
        tester.view.viewInsets = FakeViewPadding.zero;
        app.account.closeTrading(TradeBlock.dataEnded);
        await tester.pumpAndSettle();
        await check(tester);
        h.dispose();
      });

      tradingTest('fund sale and its result', market: fundMarket, height: 640,
          textScale: scale, (tester, app) async {
        final h = tester.ensureSemantics();
        await app.holdFund();
        await app.openFund();
        await app.openSheet('SAT');
        expect(find.bySemanticsLabel('Tümünü sat, 97,560975 pay'),
            findsOneWidget);
        await tester.enterText(find.byType(TextField), '97,5609');
        await tester.pumpAndSettle();
        expect(find.textContaining('tamamı satılacak'), findsOneWidget);
        await check(tester);
        await tester.tap(find.byKey(const ValueKey('fund-confirm')));
        await tester.pumpAndSettle();
        expect(find.textContaining('Satış emrin bekliyor'), findsOneWidget);
        await check(tester);
        h.dispose();
      });

      tradingTest('portfolio, empty', height: 640, textScale: scale,
          (tester, app) async {
        final h = tester.ensureSemantics();
        await app.openPortfolio();
        await check(tester);
        app.account.closeTrading(TradeBlock.storage);
        await tester.pumpAndSettle();
        await check(tester);
        h.dispose();
      });

      tradingTest('a damaged ledger, the question and a failure', height: 640,
          textScale: scale, (tester, app) async {
        final h = tester.ensureSemantics();
        await app.openPortfolio();
        await app.damageLedger();
        await check(tester);
        await tester.ensureVisible(find.text('Yeniden başla'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Yeniden başla'));
        await tester.pumpAndSettle();
        await check(tester);
        app.account.failNextStartOver = true;
        final confirm = find.widgetWithText(FilledButton, 'Yeniden başla');
        await tester.ensureVisible(confirm);
        await tester.pumpAndSettle();
        await tester.tap(confirm);
        await tester.pumpAndSettle();
        expect(find.textContaining('Yeniden başlanamadı'), findsOneWidget);
        await check(tester);
        h.dispose();
      });

      tradingTest('portfolio, from top to bottom', market: fundMarket,
          height: 640, textScale: scale, (tester, app) async {
        final h = tester.ensureSemantics();
        await app.holdFund();
        await app.buy(500);
        await app.stop(500, 4000);
        await app.buy(3, companyId: 'C2');
        await app.orderFund(amountKurus: 10000);
        await app.openPortfolio();
        await check(tester);
        await app.passNotices(); // they cover the last rows
        final last = find.byKey(const ValueKey('movement-2'));
        for (var i = 0; i < 20 && last.hitTestable().evaluate().isEmpty; i++) {
          await tester.drag(
              find.byType(CustomScrollView), const Offset(0, -250));
          await tester.pumpAndSettle();
          await check(tester);
        }
        expect(last.hitTestable(), findsOneWidget);
        h.dispose();
      });

      tradingTest('stop-loss, with the keyboard, too high, placed and shown',
          height: 640, textScale: scale, (tester, app) async {
        final h = tester.ensureSemantics();
        await app.buy(10);
        await app.openPortfolio();
        final open = find.byKey(const ValueKey('stop-C1'));
        Future<void> bringUp(Finder target) async {
          await tester.scrollUntilVisible(target, 100,
              scrollable: find
                  .descendant(
                      of: find.byType(CustomScrollView),
                      matching: find.byType(Scrollable))
                  .first);
          await tester.pumpAndSettle();
        }

        await bringUp(open);
        await tester.tap(open);
        await tester.pumpAndSettle();
        await check(tester);
        for (final label in ['Fiyatı azalt', 'Fiyatı artır', 'Adedi azalt']) {
          expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
        }
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        final price = find.byType(TextField).first;
        await tester.enterText(price, '99');
        await tester.pumpAndSettle();
        await check(tester);
        final button = find.byKey(const ValueKey('stop-confirm'));
        expect(tester.getRect(button).bottom, lessThanOrEqualTo(340));
        tester.view.viewInsets = FakeViewPadding.zero;
        await tester.enterText(price, '40');
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
        await check(tester);
        await bringUp(open);
        await tester.tap(open);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('stop-cancel')), findsOneWidget);
        await check(tester);
        h.dispose();
      });

      tradingTest('monitor with a balance', height: 640, textScale: scale,
          (tester, app) async {
        final h = tester.ensureSemantics();
        await app.buy(10);
        await _openMonitor(tester);
        expect(find.text('₺99.578,58'), findsOneWidget);
        await check(tester);
        h.dispose();
      });
    });
  }

  group('the area behind', () {
    void barrierTest(String name, Finder window,
            Future<void> Function(WidgetTester, TradingApp) open) =>
        tradingTest('$name closes it and says so', market: fundMarket,
            (tester, app) async {
          final h = tester.ensureSemantics();
          await app.buy(10);
          await open(tester, app);
          expect(window, findsOneWidget);
          expect(find.semantics.byLabel('opaklık katmanı'), findsNothing);
          expect(find.semantics.byLabel('Pencereyi kapat'), findsOne);
          tester.semantics.tap(find.semantics.byLabel('Pencereyi kapat'));
          await tester.pumpAndSettle();
          expect(window, findsNothing);
          h.dispose();
        });

    final sheet = find.byType(BottomSheet);
    barrierTest('the trade sheet', sheet, (tester, app) async {
      await app.openStock();
      await app.openSheet('AL');
    });
    barrierTest('the fund sheet', sheet, (tester, app) async {
      await app.openFund();
      await app.openSheet('AL');
    });
    barrierTest('the stop-loss sheet', sheet, (tester, app) async {
      await app.openPortfolio();
      final open = find.byKey(const ValueKey('stop-C1'));
      await tester.ensureVisible(open);
      await tester.tap(open);
      await tester.pumpAndSettle();
    });
    barrierTest('the news sheet', sheet, (tester, app) async {
      await app.openStock();
      await tester.tap(find.text('Haber'));
      await tester.pumpAndSettle();
    });
    barrierTest('the level sheet', sheet, (tester, app) async {
      await tester.tap(find.textContaining('Seviye 3 · '));
      await tester.pumpAndSettle();
    });
    barrierTest('the question', find.byType(AlertDialog), (tester, app) async {
      await app.openStock();
      await app.openSheet('AL');
      await tester.enterText(find.byType(TextField), '1200');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('trade-confirm')));
      await tester.pumpAndSettle();
    });
  });
}
