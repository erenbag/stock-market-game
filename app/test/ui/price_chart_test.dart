import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:stockgame/ui/stock/price_chart.dart';
import 'package:stockgame/ui/theme.dart';

Future<void> _pump(WidgetTester tester, List<int> closes,
    {Color color = AppColors.up}) {
  return tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: SizedBox(
        width: 300,
        height: 240,
        child: PriceChart(closes: closes, color: color, semanticsLabel: 'chart'),
      ),
    ),
  ));
}

CustomPaint _paint(WidgetTester tester) => tester.widget<CustomPaint>(
    find.descendant(
        of: find.byType(PriceChart), matching: find.byType(CustomPaint)));

void main() {
  testWidgets('draws a normal series without error', (tester) async {
    await _pump(tester, [100, 120, 90, 150]);
    expect(tester.takeException(), isNull);
    expect(find.bySemanticsLabel('chart'), findsOneWidget);
  });

  testWidgets('empty series does not crash', (tester) async {
    await _pump(tester, const []);
    expect(tester.takeException(), isNull);
  });

  testWidgets('single point does not crash', (tester) async {
    await _pump(tester, [100]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('flat series (all equal) does not divide by zero',
      (tester) async {
    await _pump(tester, [100, 100, 100, 100]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('long series is downsampled and paints', (tester) async {
    await _pump(tester, [for (var i = 0; i < 5000; i++) 1000 + i % 37]);
    expect(tester.takeException(), isNull);
  });

  test('chartY maps range with padding and handles flat series', () {
    expect(chartY(value: 100, lo: 100, hi: 100, height: 200), 100);
    final top = chartY(value: 200, lo: 100, hi: 200, height: 200);
    final bottom = chartY(value: 100, lo: 100, hi: 200, height: 200);
    expect(top, closeTo(10, 1e-9)); // 5 % padding
    expect(bottom, closeTo(190, 1e-9));
  });

  testWidgets('painter repaints only on a real change', (tester) async {
    await _pump(tester, [1, 2, 3]);
    final old = _paint(tester).painter! as PriceChartPainter;
    expect(PriceChartPainter([1, 2, 3], AppColors.up).shouldRepaint(old),
        isFalse);
    expect(PriceChartPainter([1, 2, 4], AppColors.up).shouldRepaint(old),
        isTrue);
    expect(PriceChartPainter([1, 2, 3], AppColors.down).shouldRepaint(old),
        isTrue);
  });
}
