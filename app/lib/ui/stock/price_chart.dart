import 'dart:ui' show PathMetric;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../widgets/sparkline.dart';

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

/// Close-price line chart (no chart library). Drawn in [color]; the painter
/// is excluded from semantics and the whole chart carries [semanticsLabel].
class PriceChart extends StatelessWidget {
  const PriceChart({
    super.key,
    required this.closes,
    required this.color,
    this.semanticsLabel = '',
    this.height = 240,
  });

  final List<int> closes;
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
                downsampleCloses(closes, maxPoints: maxPoints), color),
            size: Size.infinite,
          );
        }),
      ),
    );
  }
}

class PriceChartPainter extends CustomPainter {
  PriceChartPainter(this.points, this.color);

  final List<int> points;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    _paintGuides(canvas, size);
    if (points.isEmpty) return;
    var lo = points.first;
    var hi = points.first;
    for (final p in points) {
      if (p < lo) lo = p;
      if (p > hi) hi = p;
    }
    double y(int v) => chartY(value: v, lo: lo, hi: hi, height: size.height);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round;
    if (points.length == 1) {
      canvas.drawCircle(Offset(size.width / 2, y(points.first)), 3,
          Paint()..color = color);
      return;
    }
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final x = size.width * i / (points.length - 1);
      if (i == 0) {
        path.moveTo(x, y(points[i]));
      } else {
        path.lineTo(x, y(points[i]));
      }
    }
    canvas.drawPath(path, paint);
  }

  void _paintGuides(Canvas canvas, Size size) {
    final guide = Paint()
      ..color = AppColors.surface2
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    for (var i = 1; i <= 3; i++) {
      final y = size.height * i / 4;
      final line = Path()
        ..moveTo(0, y)
        ..lineTo(size.width, y);
      for (final PathMetric m in line.computeMetrics()) {
        var d = 0.0;
        while (d < m.length) {
          canvas.drawPath(m.extractPath(d, d + 4), guide);
          d += 8;
        }
      }
    }
  }

  @override
  bool shouldRepaint(PriceChartPainter old) =>
      old.color != color || !_same(old.points, points);

  static bool _same(List<int> a, List<int> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
