import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/ui/stock/candle_painter.dart';
import 'package:stockgame/ui/stock/price_chart.dart';
import 'package:stockgame/ui/theme.dart';

import '../support/chart_market.dart';
import '../support/level_market.dart';
import '../support/trading_app.dart';

Finder get _sheet => find.byType(BottomSheet);

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// What a painter draws.
class _Drawing extends Fake implements Canvas {
  final rects = <(Rect, Paint)>[];
  final lines = <(Offset, Offset)>[];
  final paths = <(ui.Path, Paint)>[];

  @override
  void drawRect(Rect rect, Paint paint) => rects.add((rect, paint));
  @override
  void drawLine(Offset p1, Offset p2, Paint paint) => lines.add((p1, p2));
  @override
  void drawPath(ui.Path path, Paint paint) => paths.add((path, paint));
}

_Drawing _draw(CustomPainter painter, Size size) {
  final drawing = _Drawing();
  painter.paint(drawing, size);
  return drawing;
}

_Drawing _drawChart(WidgetTester tester) {
  final paint = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is CandleChartPainter);
  return _draw(tester.widget<CustomPaint>(paint).painter!,
      tester.getSize(paint));
}

Candle _candle(int o, int h, int l, int c) =>
    Candle(tMs: 0, o: o, h: h, l: l, c: c);

void main() {
  group('candles', () {
    tradingTest('open at level 2 and tell what they show', startLevel: 2,
        market: () => chartMarket(hours: 720), (tester, app) async {
      final h = tester.ensureSemantics();
      await app.openStock();
      expect(find.textContaining('Bir mum:'), findsNothing);
      await _tap(tester, find.text('1A'));
      await _tap(tester, find.text('Mum'));
      expect(
          find.text('Yeşil mum yükseliş, kırmızı mum düşüş. Bir mum: 18 saat.'),
          findsOneWidget);
      // Only the first of the 41 has a body: from 40.60 to 42.10.
      expect(
          find.bySemanticsLabel('Mum grafiği, 1A. 1 mum yükseliş, 0 mum düşüş, '
              '40 mum değişmedi. İlk fiyat ₺40,60, son fiyat ₺42,10, en yüksek '
              '₺42,60, en düşük ₺40,60.'),
          findsOneWidget);
      expect(find.byType(PriceChart), findsNothing);
      await _tap(tester, find.text('Çizgi'));
      expect(find.byType(PriceChart), findsOneWidget);
      expect(find.textContaining('Bir mum:'), findsNothing);
      h.dispose();
    });

    for (final (width, columns, span) in [
      (360.0, 41, '18 saat'),
      (320.0, 37, '20 saat'),
    ]) {
      tradingTest('are at least 6 dp wide on ${width.toInt()} dp',
          market: () => chartMarket(hours: 720), (tester, app) async {
        tester.view.physicalSize = Size(width, 800);
        await app.openStock();
        await _tap(tester, find.text('1A'));
        await _tap(tester, find.text('Mum'));
        expect(find.textContaining('Bir mum: $span.'), findsOneWidget);
        final bodies = _drawChart(tester).rects;
        expect(bodies, hasLength(columns));
        for (final (i, (rect, _)) in bodies.indexed) {
          expect(rect.width, greaterThanOrEqualTo(5.999));
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(width - 32));
          if (i > 0) expect(rect.left - bodies[i - 1].$1.right, greaterThan(1));
        }
      });
    }

    tradingTest('name the length of one in the other periods',
        market: () => chartMarket(hours: 168), (tester, app) async {
      await app.openStock();
      await _tap(tester, find.text('Mum'));
      // One minute has begun, there are no others.
      expect(find.textContaining('Bir mum: 1 dakika.'), findsOneWidget);
      await _tap(tester, find.text('1H'));
      expect(find.textContaining('Bir mum: 5 saat.'), findsOneWidget);
      await _tap(tester, find.text('Tümü'));
      expect(find.textContaining('Bir mum: 1 gün.'), findsOneWidget);
    });

    tradingTest('in English', locale: const Locale('en'),
        market: () => chartMarket(hours: 720), (tester, app) async {
      await app.openStock();
      await _tap(tester, find.text('Candles'));
      expect(
          find.text('Green candle up, red candle down. One candle: 1 minute.'),
          findsOneWidget);
      await _tap(tester, find.text('1M'));
      expect(find.textContaining('One candle: 18 hours.'), findsOneWidget);
    });

    tradingTest('offer their lesson when they are first shown', startLevel: 2,
        lessonPopups: true, (tester, app) async {
      await app.account.markPopupSeen('al-sat');
      await tester.pump();
      await app.openStock();
      expect(find.byType(AlertDialog), findsNothing);
      await _tap(tester, find.text('Mum'));
      expect(
          find.descendant(
              of: find.byType(AlertDialog), matching: find.text('Mum grafikleri')),
          findsOneWidget);
      await _tap(tester, find.text('Şimdi değil'));
    });
  });

  group('at level 1', () {
    tradingTest('candles are locked and lead to the level window',
        startLevel: 1, (tester, app) async {
      final h = tester.ensureSemantics();
      await app.openStock();
      expect(
          find.text('Mum grafiği 2. seviyede, göstergeler 3. seviyede açılır.'),
          findsOneWidget);
      expect(find.bySemanticsLabel('Mum, 2. seviyede açılır'), findsOneWidget);
      await _tap(tester, find.text('Mum'));
      expect(
          find.descendant(of: _sheet, matching: find.text('Seviye 1 · Stajyer')),
          findsOneWidget);
      await _tap(tester, find.byType(CloseButton));
      expect(find.byType(PriceChart), findsOneWidget);
      expect(find.textContaining('Bir mum:'), findsNothing);
      await _tap(tester, find.text('Şartları gör'));
      expect(_sheet, findsOneWidget);
      h.dispose();
    });

    tradingTest('candles open as soon as level 2 is reached', startLevel: 1,
        market: levelMarket, (tester, app) async {
      await almostLevelTwo(app);
      await app.openStock();
      await app.account.completeLesson('fon-ve-risk');
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Devam'));
      expect(find.text('Göstergeler 3. seviyede açılır.'), findsOneWidget);
      await _tap(tester, find.text('Mum'));
      expect(find.textContaining('Bir mum:'), findsOneWidget);
      expect(_sheet, findsNothing);
    });
  });

  group('painting', () {
    test('both directions are filled and differ in brightness', () {
      final drawing = _draw(
          CandleChartPainter([
            _candle(100, 130, 90, 120),
            _candle(120, 125, 95, 100),
            _candle(100, 110, 90, 100),
          ]),
          const Size(300, 200));
      expect([for (final (_, p) in drawing.rects) p.style],
          everyElement(PaintingStyle.fill));
      final [up, down, flat] = [for (final (_, p) in drawing.rects) p.color];
      expect(up, isSameColorAs(AppColors.up));
      expect(down, isSameColorAs(AppColors.candleDown));
      expect(flat, isSameColorAs(AppColors.textMuted));
      expect(up.computeLuminance(), greaterThan(2 * down.computeLuminance()));
      // Few candles do not become blocks.
      expect(drawing.rects.first.$1.width, 16);
    });

    test('nothing, one candle and equal prices can be drawn', () {
      expect(_draw(CandleChartPainter(const []), const Size(300, 200)).rects,
          isEmpty);
      final one = _draw(CandleChartPainter([_candle(100, 100, 100, 100)]),
          const Size(300, 200));
      expect(one.rects.single.$1.center.dx, 150);
      expect(one.rects.single.$1.top, 100);
    });

    test('the dashes of the guides are lines', () {
      for (final painter in [
        PriceChartPainter(const [], AppColors.up),
        CandleChartPainter(const []),
      ]) {
        final drawing = _draw(painter, const Size(14, 200));
        expect(drawing.lines, [
          (const Offset(0, 50), const Offset(4, 50)),
          (const Offset(8, 50), const Offset(12, 50)),
          (const Offset(0, 100), const Offset(4, 100)),
          (const Offset(8, 100), const Offset(12, 100)),
          (const Offset(0, 150), const Offset(4, 150)),
          (const Offset(8, 150), const Offset(12, 150)),
        ]);
        expect(drawing.paths, isEmpty);
      }
    });

    test('the average is a dashed line over both charts', () {
      final line = _draw(
          PriceChartPainter(const [100, 100, 100], AppColors.up,
              average: const [null, 100, 100]),
          const Size(100, 200));
      expect(line.paths, hasLength(2));
      final (path, paint) = line.paths.last;
      expect(paint.color, isSameColorAs(AppColors.warning));
      expect(path.getBounds().left, 50);
      // 6 on, 4 off: 50-56, 60-66, 70-76, 80-86, 90-96.
      expect(path.computeMetrics().map((m) => m.length),
          everyElement(closeTo(6, 0.001)));
      expect(path.computeMetrics().length, 5);
      // Equal prices are at half the height, and so is their average.
      expect((path.getBounds().top, path.getBounds().bottom), (100, 100));

      final flat = _candle(100, 100, 100, 100);
      final candles = _draw(
          CandleChartPainter([flat, flat], average: const [100, 100]),
          const Size(100, 200));
      // From the middle of one candle to that of the other, at 75, where there
      // is a gap.
      expect(candles.paths.single.$1.getBounds(),
          const Rect.fromLTRB(25, 100, 71, 100));
    });

    test('dashes go on around a corner', () {
      final path = dashedPath(
          const [Offset(0, 0), Offset(4, 0), Offset(4, 20)]);
      // 4 to the right and 2 down, a gap of 4, then 6 down and so on.
      expect(path.computeMetrics().map((m) => m.length), [6, 6, 4]);
      expect(dashedPath(const []).computeMetrics(), isEmpty);
    });

    test('painters repaint only for something new', () {
      final a = _candle(1, 2, 1, 2);
      final old = CandleChartPainter([a], average: const [1]);
      expect(CandleChartPainter([_candle(1, 2, 1, 2)], average: const [1])
          .shouldRepaint(old), isFalse);
      expect(CandleChartPainter([_candle(1, 3, 1, 2)], average: const [1])
          .shouldRepaint(old), isTrue);
      expect(CandleChartPainter([a], average: const [2]).shouldRepaint(old),
          isTrue);
      expect(
          PriceChartPainter(const [1], AppColors.up, average: const [2])
              .shouldRepaint(PriceChartPainter(const [1], AppColors.up,
                  average: const [1])),
          isTrue);
    });
  });
}
