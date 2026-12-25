import 'dart:math';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../../domain/money.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';
import '../widgets/sparkline.dart';
import 'price_chart.dart';

/// Frame 32, below the chart: the latest average, and the RSI with its course.
/// The average itself is drawn on the chart.
class IndicatorPanel extends StatelessWidget {
  const IndicatorPanel({
    super.key,
    required this.averageKurus,
    required this.averageSpan,
    required this.rsi,
    required this.rsiSpan,
    required this.inColumns,
  });

  /// Null while there are not enough candles.
  final int? averageKurus;

  /// What the average is taken over, "20 mum".
  final String averageSpan;

  /// One value for each point or, [inColumns], for each candle of the chart
  /// above. The last is the latest.
  final List<double?> rsi;
  final String rsiSpan;
  final bool inColumns;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final averageName = l10n.indicatorAverage(averageSpan);
    final average = switch (averageKurus) {
      final kurus? => l10n.moneyTl(formatKurus(kurus, locale)),
      null => null,
    };
    final rsiName = l10n.indicatorRsi(rsiSpan);
    final rsiText = switch (rsi.lastOrNull) {
      final value? => formatRsi(value, locale),
      null => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          excludeSemantics: true,
          label: '$averageName, ${average ?? l10n.notCalculable}',
          child: _LegendRow(
              name: averageName,
              value: average ?? '—',
              color: AppColors.warning,
              dashed: true),
        ),
        Semantics(
          container: true,
          excludeSemantics: true,
          label: rsiText == null
              ? '$rsiName, ${l10n.notCalculable}'
              : l10n.indicatorRsiSemantics(rsiText),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _LegendRow(
                  name: rsiName, value: rsiText ?? '—', color: AppColors.accent),
              if (rsiText != null) ...[
                const SizedBox(height: 6),
                _RsiChart(rsi, inColumns: inColumns),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.name,
    required this.value,
    required this.color,
    this.dashed = false,
  });

  final String name;
  final String value;
  final Color color;
  final bool dashed;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          children: [
            CustomPaint(
                size: const Size(28, 8),
                painter: _SamplePainter(color, dashed: dashed)),
            const SizedBox(width: 8),
            // The value goes below the name when both do not fit.
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                children: [
                  Text(name, style: AppText.body),
                  Text(value, style: AppText.body),
                ],
              ),
            ),
          ],
        ),
      );
}

/// The kind of line that a name in the legend belongs to.
class _SamplePainter extends CustomPainter {
  const _SamplePainter(this.color, {required this.dashed});

  final Color color;
  final bool dashed;

  @override
  void paint(Canvas canvas, Size size) {
    final points = [
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
    ];
    canvas.drawPath(
        dashed ? dashedPath(points) : linePath(points), linePaint(color));
  }

  @override
  bool shouldRepaint(_SamplePainter old) =>
      old.color != color || old.dashed != dashed;
}

class _RsiChart extends StatelessWidget {
  const _RsiChart(this.values, {required this.inColumns});

  final List<double?> values;
  final bool inColumns;

  static const double _height = 88;

  @override
  Widget build(BuildContext context) {
    // Beside the two digits of the labels, so that the line does not cross them.
    final left = MediaQuery.textScalerOf(context).scale(18);
    return SizedBox(
      height: _height,
      child: LayoutBuilder(
        builder: (context, constraints) => Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              left: left,
              child: CustomPaint(
                painter: RsiPainter(
                    downsample(values,
                        maxPoints:
                            max(2, (constraints.maxWidth - left).floor())),
                    inColumns: inColumns),
              ),
            ),
            for (final level in RsiPainter.levels)
              Positioned(
                left: 0,
                bottom: _height * level / 100,
                child: Text('$level', style: AppText.caption),
              ),
          ],
        ),
      ),
    );
  }
}

/// The RSI from 0 at the bottom to 100 at the top.
class RsiPainter extends CustomPainter {
  RsiPainter(this.values, {this.inColumns = false});

  /// The two lines that people compare it with.
  static const levels = [70, 30];

  final List<double?> values;
  final bool inColumns;

  @override
  void paint(Canvas canvas, Size size) {
    double yOf(num value) => size.height * (1 - value / 100);
    paintGuides(canvas, size, levels.map(yOf), color: AppColors.outline);
    final points = [
      for (final (i, value) in values.indexed)
        if (value != null)
          Offset(chartX(i, values.length, size.width, inColumns: inColumns),
              yOf(value)),
    ];
    if (points.length == 1) {
      canvas.drawCircle(points.single, 3, Paint()..color = AppColors.accent);
    } else if (points.length > 1) {
      canvas.drawPath(linePath(points), linePaint(AppColors.accent));
    }
  }

  @override
  bool shouldRepaint(RsiPainter old) =>
      old.inColumns != inColumns || !listEquals(old.values, values);
}
