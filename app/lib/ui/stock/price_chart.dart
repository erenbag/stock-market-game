import 'dart:math';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../widgets/sparkline.dart';

const double kChartHeight = 240;

/// Vertical position for [value] inside [height]: the range [lo]..[hi] fills
/// the height minus 5 % padding top and bottom. A flat series sits at
/// mid-height (no division by zero).
double chartY({
  required int value,
  required int lo,
  required int hi,
  required double height,
}) {
  final range = hi - lo;
  if (range <= 0) return height / 2;
  final pad = height * 0.05;
  return pad + (height - 2 * pad) * (1 - (value - lo) / range);
}

/// Horizontal position of point [i] of [count]: from edge to edge, or
/// [inColumns] in the middle of its column, where a candle is.
double chartX(int i, int count, double width, {bool inColumns = false}) =>
    inColumns || count == 1
        ? width * (i + 0.5) / count
        : width * i / (count - 1);

/// A line through [points]; there have to be two at least.
Path linePath(List<Offset> points) => Path()..addPolygon(points, false);

Paint linePaint(Color color) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = 2
  ..strokeJoin = StrokeJoin.round;

/// A dashed horizontal line at each of [ys].
void paintGuides(Canvas canvas, Size size, Iterable<double> ys,
    {Color color = AppColors.surface2}) {
  final paint = Paint()
    ..color = color
    ..strokeWidth = 1;
  for (final y in ys) {
    for (var x = 0.0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, y), Offset(min(x + 4, size.width), y), paint);
    }
  }
}

/// The guides at each quarter of the height.
void paintQuarters(Canvas canvas, Size size) => paintGuides(
    canvas, size, [for (var i = 1; i <= 3; i++) size.height * i / 4]);

/// The moving average: dashed, so that it is not told from the prices by its
/// colour alone. Nothing for a single point.
void paintAverage(Canvas canvas, List<Offset> points) {
  if (points.length < 2) return;
  canvas.drawPath(dashedPath(points), linePaint(AppColors.warning));
}

/// Dashes of 6 with gaps of 4 along the line through [points].
Path dashedPath(List<Offset> points) {
  const dash = 6.0, gap = 4.0;
  final path = Path();
  if (points.isEmpty) return path;
  path.moveTo(points.first.dx, points.first.dy);
  var drawing = true;
  var left = dash;
  for (var i = 1; i < points.length; i++) {
    final from = points[i - 1];
    final way = points[i] - from;
    final length = way.distance;
    var done = 0.0;
    while (length - done > left) {
      done += left;
      final p = from + way * (done / length);
      drawing ? path.lineTo(p.dx, p.dy) : path.moveTo(p.dx, p.dy);
      drawing = !drawing;
      left = drawing ? dash : gap;
    }
    left -= length - done;
    if (drawing) path.lineTo(points[i].dx, points[i].dy);
  }
  return path;
}

/// Close-price line chart (no chart library). Drawn in [color]; the painter
/// is excluded from semantics and the whole chart carries [semanticsLabel].
class PriceChart extends StatelessWidget {
  const PriceChart({
    super.key,
    required this.closes,
    required this.color,
    this.semanticsLabel = '',
    this.height = kChartHeight,
    this.average = const [],
  });

  final List<int> closes;

  /// One value for each of [closes], or empty for no average.
  final List<int?> average;
  final Color color;
  final String semanticsLabel;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticsLabel,
      image: true,
      excludeSemantics: true,
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: LayoutBuilder(builder: (context, constraints) {
          final w = constraints.maxWidth.isFinite ? constraints.maxWidth : 300;
          final maxPoints = w.floor() < 2 ? 2 : w.floor();
          return CustomPaint(
            painter: PriceChartPainter(
                downsampleCloses(closes, maxPoints: maxPoints), color,
                average: downsample(average, maxPoints: maxPoints)),
            size: Size.infinite,
          );
        }),
      ),
    );
  }
}

class PriceChartPainter extends CustomPainter {
  PriceChartPainter(this.points, this.color, {this.average = const []});

  final List<int> points;

  /// As long as [points], or empty.
  final List<int?> average;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    paintQuarters(canvas, size);
    if (points.isEmpty) return;
    final lo = points.reduce(min);
    final hi = points.reduce(max);
    Offset at(int i, int value) => Offset(chartX(i, points.length, size.width),
        chartY(value: value, lo: lo, hi: hi, height: size.height));
    if (points.length == 1) {
      canvas.drawCircle(at(0, points.first), 3, Paint()..color = color);
      return;
    }
    canvas.drawPath(
        linePath([for (final (i, p) in points.indexed) at(i, p)]),
        linePaint(color));
    paintAverage(canvas, [
      for (final (i, a) in average.indexed)
        if (a != null) at(i, a),
    ]);
  }

  @override
  bool shouldRepaint(PriceChartPainter old) =>
      old.color != color ||
      !listEquals(old.points, points) ||
      !listEquals(old.average, average);
}
