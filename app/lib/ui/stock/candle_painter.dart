import 'dart:math';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../../data/schema.dart' show Candle;
import '../theme.dart';
import 'price_chart.dart';

/// The two colours also differ clearly in brightness.
Color candleColor(Candle candle) => candle.c > candle.o
    ? AppColors.up
    : candle.c < candle.o
        ? AppColors.candleDown
        : AppColors.textMuted;

/// Draws [candle] around [x]: the wick as a line, over it the body, filled
/// whatever the direction. [yOf] turns a price into a height on the canvas.
void paintCandle(
  Canvas canvas,
  Candle candle, {
  required double x,
  required double bodyWidth,
  required double Function(int price) yOf,
}) {
  final color = candleColor(candle);
  canvas.drawLine(
      Offset(x, yOf(candle.h)),
      Offset(x, yOf(candle.l)),
      Paint()
        ..color = color
        ..strokeWidth = bodyWidth < 16 ? 1.5 : 2);
  final top = yOf(candle.c > candle.o ? candle.c : candle.o);
  final bottom = yOf(candle.c > candle.o ? candle.o : candle.c);
  canvas.drawRect(
      Rect.fromLTRB(x - bodyWidth / 2, top, x + bodyWidth / 2,
          // A body without a height would not show.
          bottom - top < 2 ? top + 2 : bottom),
      Paint()..color = color);
}

/// Candles take at least this much of the width, the gap beside them included.
const double kCandleColumn = 8;

/// Candles next to each other, each in the middle of its column.
class CandleChartPainter extends CustomPainter {
  CandleChartPainter(this.candles, {this.average = const []});

  final List<Candle> candles;

  /// One value for each of [candles], or empty.
  final List<int?> average;

  @override
  void paint(Canvas canvas, Size size) {
    paintQuarters(canvas, size);
    if (candles.isEmpty) return;
    final lo = candles.map((k) => k.l).reduce(min);
    final hi = candles.map((k) => k.h).reduce(max);
    double yOf(int price) =>
        chartY(value: price, lo: lo, hi: hi, height: size.height);
    double xOf(int i) =>
        chartX(i, candles.length, size.width, inColumns: true);
    final bodyWidth = (size.width / candles.length * 0.7).clamp(6.0, 16.0);
    for (final (i, candle) in candles.indexed) {
      paintCandle(canvas, candle,
          x: xOf(i), bodyWidth: bodyWidth, yOf: yOf);
    }
    paintAverage(canvas, [
      for (final (i, a) in average.indexed)
        if (a != null) Offset(xOf(i), yOf(a)),
    ]);
  }

  @override
  bool shouldRepaint(CandleChartPainter old) =>
      !listEquals(old.average, average) || !_same(old.candles, candles);

  static bool _same(List<Candle> a, List<Candle> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final (x, y) = (a[i], b[i]);
      if (x.o != y.o || x.h != y.h || x.l != y.l || x.c != y.c) return false;
    }
    return true;
  }
}
