import 'package:material_ui/material_ui.dart';

import '../../data/schema.dart' show Candle;
import '../theme.dart';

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
