import 'package:material_ui/material_ui.dart';

/// At most [maxPoints] values, evenly spread, keeping the first and the last
/// value exact.
List<int> downsampleCloses(List<int> closes, {int maxPoints = 60}) =>
    downsample(closes, maxPoints: maxPoints);

/// The same for values of any kind: lists of the same length keep the same
/// positions.
List<T> downsample<T>(List<T> values, {required int maxPoints}) {
  assert(maxPoints >= 2, 'maxPoints must be at least 2');
  if (values.length <= maxPoints) return List.of(values);
  final last = values.length - 1;
  return [
    for (var i = 0; i < maxPoints; i++) values[(i * last) ~/ (maxPoints - 1)],
  ];
}

/// Tiny axis-less line chart (60x22 in the design). Decorative: the price and
/// change text carry the information, so it is excluded from semantics.
class Sparkline extends StatelessWidget {
  const Sparkline({
    super.key,
    required this.closes,
    required this.color,
    this.width = 60,
    this.height = 22,
  });

  final List<int> closes;
  final Color color;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        width: width,
        height: height,
        child: CustomPaint(
          painter: SparklinePainter(downsampleCloses(closes), color),
        ),
      ),
    );
  }
}

class SparklinePainter extends CustomPainter {
  SparklinePainter(this.points, this.color);

  final List<int> points;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    var lo = points.first;
    var hi = points.first;
    for (final p in points) {
      if (p < lo) lo = p;
      if (p > hi) hi = p;
    }
    final range = (hi - lo).toDouble();
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final x = size.width * i / (points.length - 1);
      final y = range == 0
          ? size.height / 2
          : size.height - size.height * (points[i] - lo) / range;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(SparklinePainter old) =>
      old.color != color || !_same(old.points, points);

  static bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
