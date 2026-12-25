import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:stockgame/ui/stock/candle_painter.dart';
import 'package:stockgame/ui/stock/indicator_panel.dart';

import '../support/chart_market.dart';
import '../support/trading_app.dart';

/// What the RSI painter draws.
class _Drawing extends Fake implements Canvas {
  final heights = <double>{};
  final paths = <Path>[];
  final circles = <Offset>[];

  @override
  void drawLine(Offset p1, Offset p2, Paint paint) => heights.add(p1.dy);
  @override
  void drawPath(Path path, Paint paint) => paths.add(path);
  @override
  void drawCircle(Offset c, double radius, Paint paint) => circles.add(c);
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

const _notDaily = "Göstergeler 1G'de kullanılamaz. 1H, 1A ya da Tümü'nü seç.";

void _expectAll(List<String> texts) {
  for (final text in texts) {
    expect(find.text(text), findsOneWidget, reason: text);
  }
}

void main() {
  test('the RSI pane goes from 0 to 100, with lines at 70 and 30', () {
    final edges = _Drawing();
    RsiPainter([null, 100, 0]).paint(edges, const Size(200, 50));
    expect(edges.heights, {closeTo(15, 1e-9), closeTo(35, 1e-9)});
    expect(edges.paths.single.getBounds(), const Rect.fromLTRB(100, 0, 200, 50));
    // Below candles each value is in the middle of its candle.
    final columns = _Drawing();
    RsiPainter([100, 0], inColumns: true).paint(columns, const Size(200, 50));
    expect(
        columns.paths.single.getBounds(), const Rect.fromLTRB(50, 0, 150, 50));
    final one = _Drawing();
    RsiPainter([null, 50]).paint(one, const Size(200, 50));
    expect(one.circles, [const Offset(200, 25)]);
    expect(RsiPainter([50]).shouldRepaint(RsiPainter([50])), isFalse);
    expect(RsiPainter([51]).shouldRepaint(RsiPainter([50])), isTrue);
  });

  tradingTest('indicators are locked at level 2', startLevel: 2,
      market: chartMarket, (tester, app) async {
    final h = tester.ensureSemantics();
    await app.openStock();
    expect(find.text('Göstergeler 3. seviyede açılır.'), findsOneWidget);
    expect(find.text(_notDaily), findsNothing);
    expect(find.bySemanticsLabel('Göstergeler, 3. seviyede açılır'),
        findsOneWidget);
    await _tap(tester, find.text('1H'));
    await _tap(tester, find.text('Göstergeler'));
    expect(find.byType(BottomSheet), findsOneWidget);
    await _tap(tester, find.byType(CloseButton));
    expect(find.textContaining('Ortalama ('), findsNothing);
    h.dispose();
  });

  tradingTest('they are off in 1G, and the screen says why',
      market: chartMarket, (tester, app) async {
    final h = tester.ensureSemantics();
    await app.openStock();
    expect(find.text(_notDaily), findsOneWidget);
    expect(find.text('Şartları gör'), findsNothing);
    expect(tester.getSemantics(find.bySemanticsLabel('Göstergeler')),
        isSemantics(isButton: true, hasEnabledState: true, isEnabled: false));
    await _tap(tester, find.text('Göstergeler'));
    expect(find.textContaining('Ortalama ('), findsNothing);
    await _tap(tester, find.text('1H'));
    expect(find.text(_notDaily), findsNothing);
    h.dispose();
  });

  tradingTest('1H: the average and the RSI of hourly candles',
      market: chartMarket, (tester, app) async {
    final h = tester.ensureSemantics();
    await app.openStock();
    await _tap(tester, find.text('1H'));
    expect(find.textContaining('Ortalama ('), findsNothing);
    await _tap(tester, find.text('Göstergeler'));
    _expectAll([
      'Ortalama (20 saat)', '₺42,00', 'RSI (14 saat)', '66,7', '70', '30', //
    ]);
    expect(find.bySemanticsLabel('RSI 100 üzerinden 66,7'), findsOneWidget);
    expect(
        find.bySemanticsLabel('Fiyat grafiği, 1H, 20 saatlik ortalama ile'),
        findsOneWidget);
    expect(
        tester.getSemantics(find.bySemanticsLabel('Göstergeler')),
        isSemantics(
            isButton: true,
            hasEnabledState: true,
            isEnabled: true,
            hasToggledState: true,
            isToggled: true));
    await _tap(tester, find.text('Göstergeler'));
    expect(find.textContaining('Ortalama ('), findsNothing);
    h.dispose();
  });

  tradingTest('the line names the periods in hours, in Tümü in days',
      market: chartMarket, (tester, app) async {
    final h = tester.ensureSemantics();
    await app.openStock();
    await _tap(tester, find.text('1A'));
    await _tap(tester, find.text('Göstergeler'));
    _expectAll(['Ortalama (20 saat)', '₺42,00', 'RSI (14 saat)', '66,7']);
    expect(find.bySemanticsLabel('Fiyat grafiği, 1A, 20 saatlik ortalama ile'),
        findsOneWidget);
    await _tap(tester, find.text('Tümü'));
    _expectAll(['Ortalama (20 gün)', '₺41,06', 'RSI (14 gün)', '100,0']);
    expect(find.bySemanticsLabel('Fiyat grafiği, Tümü, 20 günlük ortalama ile'),
        findsOneWidget);
    h.dispose();
  });

  tradingTest('they stay on over a visit to 1G', market: chartMarket,
      (tester, app) async {
    await app.openStock();
    await _tap(tester, find.text('1H'));
    await _tap(tester, find.text('Göstergeler'));
    await _tap(tester, find.text('1G'));
    expect(find.text(_notDaily), findsOneWidget);
    expect(find.textContaining('Ortalama ('), findsNothing);
    await _tap(tester, find.text('1H'));
    expect(find.text('Ortalama (20 saat)'), findsOneWidget);
  });

  tradingTest('with merged candles the periods are not called candles',
      market: () => chartMarket(hours: 168), (tester, app) async {
    final h = tester.ensureSemantics();
    await app.openStock();
    await _tap(tester, find.text('1H'));
    await _tap(tester, find.text('Göstergeler'));
    expect(find.text('Ortalama (20 saat)'), findsOneWidget);
    await _tap(tester, find.text('Mum'));
    expect(find.textContaining('Bir mum: 5 saat.'), findsOneWidget);
    // Still of the hourly closes.
    _expectAll(['Ortalama (20 saat)', 'RSI (14 saat)', '66,7']);
    // The price and the average.
    expect(find.text('₺42,10'), findsNWidgets(2));
    expect(
        find.bySemanticsLabel(
            RegExp('^Mum grafiği, 1H, 20 saatlik ortalama ile. ')),
        findsOneWidget);
    // One candle a day: 20 of them are 20 candles.
    await _tap(tester, find.text('Tümü'));
    _expectAll(['Ortalama (20 mum)', 'RSI (14 mum)']);
    expect(
        find.bySemanticsLabel(
            RegExp('^Mum grafiği, Tümü, 20 mumluk ortalama ile. ')),
        findsOneWidget);
    h.dispose();
  });

  tradingTest('merged candles have the values of their last hour',
      market: peakMarket, (tester, app) async {
    await app.openStock();
    await _tap(tester, find.text('1H'));
    await _tap(tester, find.text('Göstergeler'));
    await _tap(tester, find.text('Mum'));
    T painter<T extends CustomPainter>() => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((w) => w.painter)
        .whereType<T>()
        .single;
    final average = painter<CandleChartPainter>().average;
    final rsi = painter<RsiPainter>().values;
    // 5 hours each; the first ends with the 5th close, the last with the 169th.
    expect(average, hasLength(34));
    expect(rsi, hasLength(34));
    // Before the 20th and the 15th close there is nothing.
    expect((average[2], average[3]), (null, 3985));
    expect((rsi[1], rsi[2]), (null, 100));
    // 4 hours after the top: closes from 48.00 up to 48.90 and down to 48.50.
    // 100 x (13/14)^4.
    expect(average[20], 4825);
    expect(rsi[20], closeTo(74.3466, 0.0001));
    // 29 hours after it. 100 x (13/14)^29.
    expect(average[25], 4695);
    expect(rsi[25], closeTo(11.6585, 0.0001));
    expect(average[33], 4305);
    expect(rsi[33], closeTo(0.6478, 0.0001));
  });

  tradingTest('too few candles give a dash', market: () => chartMarket(hours: 5),
      (tester, app) async {
    final h = tester.ensureSemantics();
    await app.openStock();
    await _tap(tester, find.text('1H'));
    await _tap(tester, find.text('Göstergeler'));
    expect(find.text('—'), findsNWidgets(2));
    expect(find.bySemanticsLabel(RegExp('^Ortalama .20 saat.,? ?\\n?hesaplanamıyor')),
        findsOneWidget);
    expect(find.bySemanticsLabel('RSI (14 saat), hesaplanamıyor'),
        findsOneWidget);
    h.dispose();
  });

  tradingTest('they offer their lesson when they are first shown',
      market: chartMarket, lessonPopups: true, (tester, app) async {
    await app.account.markPopupSeen('al-sat');
    await tester.pump();
    await app.openStock();
    await _tap(tester, find.text('1H'));
    expect(find.byType(AlertDialog), findsNothing);
    await _tap(tester, find.text('Göstergeler'));
    expect(
        find.descendant(
            of: find.byType(AlertDialog), matching: find.text('Ortalama ve RSI')),
        findsOneWidget);
    await _tap(tester, find.text('Şimdi değil'));
  });

  tradingTest('in English', market: chartMarket, locale: const Locale('en'),
      (tester, app) async {
    final h = tester.ensureSemantics();
    await app.openStock();
    await _tap(tester, find.text('1W'));
    await _tap(tester, find.text('Indicators'));
    _expectAll(['Average (20 hours)', '₺42.00', 'RSI (14 hours)', '66.7']);
    expect(find.bySemanticsLabel('RSI 66.7 out of 100'), findsOneWidget);
    h.dispose();
  });
}
