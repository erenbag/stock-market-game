import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../data/schema.dart' show Candle;
import '../../domain/money.dart';
import '../../l10n/app_localizations.dart';
import '../stock/candle_painter.dart';
import '../theme.dart';

/// The hand-written candles of a lesson. A single one has its four prices next
/// to it (frame 24d); several have the highest and the lowest price.
class LessonCandles extends StatelessWidget {
  const LessonCandles(this.candles, {super.key});

  final List<Candle> candles;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final scaler = MediaQuery.textScalerOf(context);
    String price(int kurus) => formatKurus(kurus, locale);
    String direction(Candle k) => k.c > k.o
        ? l10n.candleUp
        : k.c < k.o
            ? l10n.candleDown
            : l10n.candleFlat;

    final high = candles.map((k) => k.h).reduce(max);
    final low = candles.map((k) => k.l).reduce(min);
    final single = candles.length == 1 ? candles.single : null;
    final labels = single == null
        ? [(high, price(high)), (low, price(low))]
        : [
            (high, l10n.candleHigh(price(high))),
            (single.c, l10n.candleClose(price(single.c))),
            (single.o, l10n.candleOpen(price(single.o))),
            (low, l10n.candleLow(price(low))),
          ];
    return Semantics(
      image: true,
      label: single == null
          ? [
              l10n.lessonChartSemantics('${candles.length}'),
              for (final (i, k) in candles.indexed)
                l10n.lessonChartCandle('${i + 1}', direction(k), price(k.c)),
            ].join(' ')
          : l10n.lessonCandleSemantics(direction(single), price(single.o),
              price(high), price(low), price(single.c)),
      child: CustomPaint(
        key: const ValueKey('lesson-candles'),
        // Room for the labels when the text is large.
        size: Size(double.infinity, max(150, scaler.scale(150))),
        painter: _CandlesPainter(
          candles: candles,
          labels: [
            for (final (kurus, text) in labels)
              (
                kurus,
                TextPainter(
                  text: TextSpan(
                      text: text,
                      style: DefaultTextStyle.of(context).style.merge(
                          const TextStyle(fontSize: 12, color: AppColors.text))),
                  textDirection: TextDirection.ltr,
                  textScaler: scaler,
                  maxLines: 1,
                  ellipsis: '…',
                ),
              ),
          ],
          high: high,
          low: low,
        ),
      ),
    );
  }
}

class _CandlesPainter extends CustomPainter {
  _CandlesPainter({
    required this.candles,
    required this.labels,
    required this.high,
    required this.low,
  });

  final List<Candle> candles;

  /// Each at the height of its price.
  final List<(int, TextPainter)> labels;
  final int high;
  final int low;

  static const double _singleWidth = 32;
  static const double _gap = 10;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (_, label) in labels) {
      label.layout(maxWidth: max(0, size.width - _singleWidth - _gap));
    }
    final labelWidth = labels.map((l) => l.$2.width).reduce(max);
    final margin = labels.first.$2.height / 2;
    double yOf(int price) => high == low
        ? size.height / 2
        : margin + (size.height - 2 * margin) * (high - price) / (high - low);

    final double labelX;
    if (candles.length == 1) {
      // In the middle, or as far to the left as the labels need.
      final x = min(size.width / 2,
          size.width - labelWidth - _gap - _singleWidth / 2);
      paintCandle(canvas, candles.single,
          x: x, bodyWidth: _singleWidth, yOf: yOf);
      labelX = x + _singleWidth / 2 + _gap;
    } else {
      labelX = 0;
      final left = labelWidth + _gap;
      final slot = (size.width - left) / candles.length;
      for (final (i, candle) in candles.indexed) {
        paintCandle(canvas, candle,
            x: left + slot * (i + 0.5),
            bodyWidth: min(_singleWidth, slot * 0.6),
            yOf: yOf);
      }
    }
    for (final (price, label) in labels) {
      label.paint(canvas, Offset(labelX, yOf(price) - label.height / 2));
    }
  }

  @override
  bool shouldRepaint(_CandlesPainter old) => true;
}
