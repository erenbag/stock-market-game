import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/ui/stock/candle_painter.dart';
import 'package:stockgame/ui/stock/indicator_panel.dart';
import 'package:stockgame/ui/trade/sheet_widgets.dart';

import '../support/away_market.dart';
import '../support/chart_market.dart';
import '../support/news_market.dart';
import '../support/trading_app.dart';
import '../support/trading_desk.dart' show noon;

/// Text at 200 % and the largest display size of a phone, with the font of
/// Android: the letters of the test font are about twice as wide.
void main() {
  setUpAll(() async {
    final fonts = Directory('${Platform.environment['FLUTTER_ROOT']}'
            '/bin/cache/artifacts/material_fonts')
        .listSync()
        .whereType<File>()
        // Their names are not in the same case everywhere.
        .where((f) => RegExp(r'[/\\]roboto-(regular|medium|bold)\.ttf$',
                caseSensitive: false)
            .hasMatch(f.path))
        .toList();
    expect(fonts, hasLength(3));
    final loader = FontLoader('Roboto');
    for (final font in fonts) {
      loader.addFont(font.readAsBytes().then(ByteData.sublistView));
    }
    await loader.load();
  });

  for (final (scale, level) in [(1.0, 1), (1.0, 3), (1.3, 1), (1.3, 3)]) {
    tradingTest('the chart tools on 320 dp at $scale, level $level',
        startLevel: level, textScale: scale,
        market: () => chartMarket(hours: 720), (tester, app) async {
      final h = tester.ensureSemantics();
      tester.view.physicalSize = const Size(320, 2000);
      await app.openStock();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      if (level == 3) {
        for (final text in ['1A', 'Mum', 'Göstergeler']) {
          await tester.tap(find.text(text));
          await tester.pumpAndSettle();
        }
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      }
      expect(tester.takeException(), isNull);
      // On one line each.
      for (final text in ['Mum', 'Göstergeler']) {
        final paragraph = tester.renderObject<RenderParagraph>(
            find.descendant(
                of: find.text(text), matching: find.byType(RichText)));
        expect(paragraph.size.width,
            greaterThanOrEqualTo(
                paragraph.getMaxIntrinsicWidth(double.infinity)),
            reason: text);
      }
      h.dispose();
    });
  }

  group('320 dp wide at 200%', () {
    void test(String name,
            Future<void> Function(WidgetTester, TradingApp) body,
            {bool lessonPopups = false,
            bool levelUp = false,
            int startLevel = 3,
            MarketSnapshot Function() market = fundMarket}) =>
        tradingTest(name, market: market, textScale: 2,
            lessonPopups: lessonPopups,
            levelUp: levelUp,
            startLevel: startLevel,
            (tester, app) async {
          tester.view.physicalSize = const Size(320, 711);
          await tester.pumpAndSettle();
          await body(tester, app);
          expect(tester.takeException(), isNull);
        });

    for (final height in [640.0, 711.0]) {
      test('the longest notice, $height high', startLevel: 3,
          market: () => fallingMarket(fallMs: noon + 10000),
          (tester, app) async {
        tester.view.physicalSize = Size(320, height);
        await app.buy(10);
        await app.stop(10, 4000);
        await app.tickAt(noon + 10000);
        await tester.pump(const Duration(seconds: 1));
        expect(find.textContaining('Zarar kes çalıştı: 10 adet'),
            findsOneWidget);
      });
    }

    test('the notice for many events', startLevel: 3,
        market: () => fallingMarket(fallMs: noon + 10000, dividends: [
              for (var i = 1; i <= 11; i++)
                DividendRecord(
                    companyId: 'C1',
                    announceMs: noon - awayDay,
                    exMs: noon + i * 500,
                    amountPerShareKurus: 85),
            ]), (tester, app) async {
      final h = tester.ensureSemantics();
      tester.view.physicalSize = const Size(320, 640);
      await app.buy(10);
      await app.stop(10, 4000);
      await app.tickAt(noon + 10000);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Hesabında 12 hareket oldu'), findsOneWidget);
      expect(find.text('Portföyü aç').hitTestable(), findsOneWidget);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      h.dispose();
    });

    test('the tab labels are whole', (tester, app) async {
      final h = tester.ensureSemantics();
      await tester.tap(find.bySemanticsLabel('Monitör'));
      await tester.pumpAndSettle();
      for (final label in ['Piyasa', 'Haber', 'Portföy']) {
        final text = tester.renderObject<RenderParagraph>(find.descendant(
            of: find.byType(TabBar), matching: find.text(label)));
        expect(text.size.width,
            greaterThanOrEqualTo(text.getMaxIntrinsicWidth(double.infinity)),
            reason: label);
      }
      expect(tester.getSize(find.byType(TabBar)).height,
          greaterThanOrEqualTo(48));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      h.dispose();
    });

    test('the news with its dots', market: () => newsMarket(longNews),
        (tester, app) async {
      await tester.tap(find.bySemanticsLabel('Monitör'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('news-tab-dot')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(Tab).at(1));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(find.textContaining('7 günden eski').hitTestable(),
          findsOneWidget);
    });

    test('the news of a stock', market: () => newsMarket(longNews),
        (tester, app) async {
      await app.openStock('SFBT');
      expect(find.byKey(const ValueKey('stock-news-dot')), findsOneWidget);
      await tester.tap(find.text('Haber'));
      await tester.pumpAndSettle();
      expect(find.byType(CloseButton).hitTestable(), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(find.textContaining('7 günden eski').hitTestable(),
          findsOneWidget);
    });

    test('a lesson pop-up', lessonPopups: true, (tester, app) async {
      await app.openStock();
      for (final label in ['Dersi aç', 'Şimdi değil']) {
        await tester.ensureVisible(find.text(label));
        await tester.pumpAndSettle();
        expect(find.text(label).hitTestable(), findsOneWidget);
      }
      await tester.tap(find.text('Şimdi değil'));
      await tester.pumpAndSettle();
    });

    test('the level window', startLevel: 1, (tester, app) async {
      await app.buy(1000);
      await tester.tap(find.textContaining('Seviye 1 · '));
      await tester.pumpAndSettle();
      expect(find.byType(CloseButton).hitTestable(), findsOneWidget);
      expect(find.text('Derslere git').hitTestable(), findsOneWidget);
      await tester.drag(
          find.byType(SingleChildScrollView), const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(find.textContaining('sıfırdan başlar').hitTestable(),
          findsOneWidget);
    });

    test('a damaged ledger', (tester, app) async {
      await app.openPortfolio();
      await app.damageLedger();
      await tester.ensureVisible(find.text('Yeniden başla'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Yeniden başla'));
      await tester.pumpAndSettle();
      for (final text in ['Vazgeç', 'Yeniden başla']) {
        final button = find.widgetWithText(FilledButton, text);
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        expect(button.hitTestable(), findsOneWidget);
      }
    });

    test('a new level', levelUp: true, (tester, app) async {
      await tester.ensureVisible(find.text('Devam'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Devam'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });

    test('locked tools', startLevel: 1, (tester, app) async {
      await app.buy(10);
      await tester.tap(find.bySemanticsLabel('Monitör'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fon'));
      await tester.pumpAndSettle();
      expect(find.text('2. seviyede açılır'), findsWidgets);
      await app.openFund('TKFN');
      await tester.ensureVisible(find.text('Şartları gör'));
      await tester.pumpAndSettle();
      expect(find.text('Şartları gör').hitTestable(), findsOneWidget);
    });

    test('the locked tools of the chart', startLevel: 1, (tester, app) async {
      await app.openStock();
      for (final text in ['Mum', 'Göstergeler', 'Şartları gör']) {
        await tester.ensureVisible(find.text(text));
        await tester.pumpAndSettle();
        expect(find.text(text).hitTestable(), findsOneWidget, reason: text);
      }
    });

    test('candles and indicators', market: () => chartMarket(hours: 720),
        (tester, app) async {
      await app.openStock();
      for (final text in ['1A', 'Mum', 'Göstergeler', 'RSI (14 saat)']) {
        await tester.ensureVisible(find.text(text));
        await tester.pumpAndSettle();
        await tester.tap(find.text(text));
        await tester.pumpAndSettle();
      }
      expect(find.textContaining('Bir mum: 20 saat.'), findsOneWidget);
    });

    test('the choices are on one line', (tester, app) async {
      Future<void> check(List<String> labels) async {
        for (final label in labels) {
          final paragraph = tester.renderObject<RenderParagraph>(
              find.descendant(
                  of: find.text(label), matching: find.byType(RichText)));
          expect(paragraph.size.width,
              greaterThanOrEqualTo(
                  paragraph.getMaxIntrinsicWidth(double.infinity)),
              reason: label);
        }
      }

      await app.openStock();
      await check(['Çizgi', 'Mum', '1G', '1H', '1A', 'Tümü']);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      final h = tester.ensureSemantics();
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Monitör'));
      await tester.pumpAndSettle();
      await check(['Hisse', 'Fon', 'Değer']);
      h.dispose();
    });

    test('the RSI lies exactly below the price chart',
        market: () => chartMarket(hours: 720), (tester, app) async {
      await app.openStock();
      for (final text in ['1A', 'Mum', 'Göstergeler']) {
        await tester.ensureVisible(find.text(text));
        await tester.pumpAndSettle();
        await tester.tap(find.text(text));
        await tester.pumpAndSettle();
      }
      Rect plot(bool Function(CustomPainter?) isIt) => tester.getRect(
          find.byWidgetPredicate((w) => w is CustomPaint && isIt(w.painter)));
      final rsi = plot((p) => p is RsiPainter);
      final price = plot((p) => p is CandleChartPainter);
      expect((rsi.left, rsi.right), (price.left, price.right));
    });

    test('the value table', market: valuationMarket, (tester, app) async {
      final h = tester.ensureSemantics();
      await tester.tap(find.bySemanticsLabel('Monitör'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Değer'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('value-pb')));
      await tester.pumpAndSettle();
      expect(find.text('PD/DD ▲').hitTestable(), findsOneWidget);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await tester.drag(find.byType(ListView), const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(find.text('Derinsu Petrol').hitTestable(), findsOneWidget);
      h.dispose();
    });

    test('the locked value table', startLevel: 2, (tester, app) async {
      await tester.tap(find.bySemanticsLabel('Monitör'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Değer'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Şartları gör'));
      await tester.pumpAndSettle();
      expect(find.text('Şartları gör').hitTestable(), findsOneWidget);
      final text = tester.getRect(find.text('Şartları gör'));
      final button = tester.getRect(find.byType(FilledButton));
      expect(text.left - button.left, greaterThanOrEqualTo(16));
      expect(button.right - text.right, greaterThanOrEqualTo(16));
    });

    test('a lesson and its list', (tester, app) async {
      await tester.tap(find.text('Eğitim'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await app.openLesson('mum-grafikleri');
      await tester.drag(
          find.byType(SingleChildScrollView), const Offset(0, -900));
      await tester.pumpAndSettle();
    });

    /// Between the top of the screen and the button above the keyboard.
    void expectInSight(WidgetTester tester, Key button) {
      final reason = tester.getRect(find.descendant(
          of: find.byType(BottomSheet), matching: find.byType(ReasonBox)));
      expect(reason.bottom,
          lessThanOrEqualTo(tester.getRect(find.byKey(button)).top));
      expect(reason.top, greaterThanOrEqualTo(0));
      expect(
          find
              .descendant(
                  of: find.byType(BottomSheet),
                  matching: find.byType(ReasonBox))
              .hitTestable(),
          findsOneWidget);
    }

    test('the reason for a refused order is in sight', (tester, app) async {
      await app.openStock();
      await app.openSheet('AL');
      tester.view.viewInsets = const FakeViewPadding(bottom: 287);
      await tester.pumpAndSettle();
      for (var i = 0; i < 2; i++) {
        app.account.refuseNext = TradeError.insufficientCash;
        await tester.tap(find.byKey(const ValueKey('trade-confirm')));
        await tester.pumpAndSettle();
        expectInSight(tester, const ValueKey('trade-confirm'));
        // The second time the player has scrolled away.
        await tester.drag(find.byType(TextField), const Offset(0, 300));
        await tester.pumpAndSettle();
      }
    });

    test('the reason why a stop-loss cannot be placed is in sight',
        (tester, app) async {
      await app.buy(10);
      await app.openPortfolio();
      final open = find.byKey(const ValueKey('stop-C1'));
      await tester.scrollUntilVisible(open, 100,
          scrollable: find
              .descendant(
                  of: find.byType(CustomScrollView),
                  matching: find.byType(Scrollable))
              .first);
      await tester.pumpAndSettle();
      await tester.tap(open);
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 287);
      await tester.pumpAndSettle();
      final price = find.byType(TextField).first;
      await tester.enterText(price, '99');
      await tester.pumpAndSettle();
      expectInSight(tester, const ValueKey('stop-confirm'));
      // The field comes back when the player goes on typing.
      await tester.enterText(price, '40');
      await tester.pumpAndSettle();
      expect(price.hitTestable(), findsOneWidget);
    });
  });
}
