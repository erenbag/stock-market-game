import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../data/market_snapshot.dart';
import '../../data/schema.dart';
import '../../domain/chart_series.dart';
import '../../domain/indicators.dart';
import '../../domain/lesson.dart';
import '../../domain/level_rules.dart';
import '../../domain/money.dart';
import '../../l10n/app_localizations.dart';
import '../education/lesson_popup.dart';
import '../level/level_sheet.dart';
import '../level/lock_note.dart';
import '../theme.dart';
import '../tour/first_tour.dart';
import '../trade/sheet_widgets.dart';
import '../widgets/detail_parts.dart';
import 'candle_painter.dart';
import 'indicator_panel.dart';
import 'price_chart.dart';

/// Builds the candle series for the chart; injectable for tests.
typedef SeriesBuilder = List<Candle> Function(
    MarketSnapshot, String, ChartPeriod, int nowMs);

/// Frames 30d, 31, 32 and 32b: the prices of a stock as a line or as candles,
/// with or without indicators, and the choice of the period.
class StockChart extends StatefulWidget {
  const StockChart({
    super.key,
    required this.snapshot,
    required this.companyId,
    required this.nowMs,
    required this.color,
    this.seriesBuilder = ChartSeries.build,
  });

  final MarketSnapshot snapshot;
  final String companyId;
  final int nowMs;

  /// Of the line.
  final Color color;
  final SeriesBuilder seriesBuilder;

  @override
  State<StockChart> createState() => _StockChartState();
}

class _StockChartState extends State<StockChart> {
  ChartPeriod _period = ChartPeriod.day;
  bool _candles = false;

  /// What the player chose; they are not shown in every period.
  bool _indicators = false;

  static const _tickMs = 10000;
  (MarketSnapshot, String, ChartPeriod, int)? _seriesKey;
  late _Series _series;

  /// Prices change with a tick, so the series is built once for each.
  _Series _currentSeries() {
    final key = (
      widget.snapshot,
      widget.companyId,
      _period,
      widget.nowMs ~/ _tickMs,
    );
    if (key != _seriesKey) {
      _series = _Series(widget.seriesBuilder(
          widget.snapshot, widget.companyId, _period, widget.nowMs));
      _seriesKey = key;
    }
    return _series;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final progress = AppScope.accountOf(context).progress;
    final candlesLocked = isLocked(progress, Feature.candleChart);
    final indicatorsLocked = isLocked(progress, Feature.indicators);
    final isDaily = _period == ChartPeriod.day;
    final series = _currentSeries();
    final candles = _candles && !candlesLocked;
    final indicators = _indicators && !indicatorsLocked && !isDaily;
    // It needs the room of the notes, so that the name of the stock and AL can
    // be seen together. The locks themselves stay.
    final inTour = FirstTour.maybeOf(context)?.step != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _tools(l10n,
            candles: candles,
            candlesLocked: candlesLocked,
            indicators: indicators,
            indicatorsLocked: indicatorsLocked),
        const SizedBox(height: 12),
        if (!inTour && (candlesLocked || indicatorsLocked)) ...[
          LockNote(
            candlesLocked ? Feature.candleChart : Feature.indicators,
            text: candlesLocked && indicatorsLocked
                ? l10n.chartLocked('${requiredLevel(Feature.candleChart)}',
                    '${requiredLevel(Feature.indicators)}')
                : null,
          ),
          const SizedBox(height: 12),
        ] else if (!inTour && isDaily) ...[
          Text(l10n.indicatorsNotDaily, style: AppText.caption),
          const SizedBox(height: 12),
        ],
        LayoutBuilder(
          builder: (context, constraints) => candles
              ? _candleView(context, series, constraints.maxWidth,
                  indicators: indicators)
              : _lineView(context, series, indicators: indicators),
        ),
        const SizedBox(height: 12),
        PeriodSelector(
          periods: ChartPeriod.values,
          selected: _period,
          onSelected: (p) => setState(() => _period = p),
        ),
      ],
    );
  }

  Widget _tools(
    AppLocalizations l10n, {
    required bool candles,
    required bool candlesLocked,
    required bool indicators,
    required bool indicatorsLocked,
  }) {
    final kind = SegmentRow(
      labels: [l10n.chartLine, l10n.chartCandles],
      locks: {if (candlesLocked) 1: lockUntil(l10n, Feature.candleChart)},
      selected: candles ? 1 : 0,
      onSelected: (i) => i == 1 && candlesLocked
          ? showLevelSheet(context)
          : setState(() => _candles = i == 1),
    );
    final VoidCallback? onIndicators;
    if (indicatorsLocked) {
      onIndicators = () => showLevelSheet(context);
    } else if (_period == ChartPeriod.day) {
      onIndicators = null;
    } else {
      onIndicators = () => setState(() => _indicators = !_indicators);
    }
    final button = _IndicatorButton(
      lock: indicatorsLocked ? lockUntil(l10n, Feature.indicators) : null,
      isOn: indicators,
      onTap: onIndicators,
    );
    if (isLargeText(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [kind, const SizedBox(height: 8), button],
      );
    }
    return Row(
      children: [Expanded(child: kind), const SizedBox(width: 8), button],
    );
  }

  Widget _lineView(BuildContext context, _Series series,
      {required bool indicators}) {
    final l10n = AppLocalizations.of(context)!;
    final name = l10n.stockChartSemantics(periodLabel(l10n, _period));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PriceChart(
          closes: series.closes,
          average: indicators ? series.average : const [],
          color: widget.color,
          semanticsLabel:
              indicators ? _withAverage(l10n, name, inTime: true) : name,
        ),
        if (indicators)
          // Nobody sees a candle here.
          _panel(l10n, series, series.rsiValues,
              inTime: true, inColumns: false),
      ],
    );
  }

  Widget _candleView(BuildContext context, _Series series, double width,
      {required bool indicators}) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final columns = width ~/ kCandleColumn;
    final perColumn = candlesPerColumn(
        series.candles.length, columns < 1 ? 1 : columns, _period);
    final merged = mergeCandles(series.candles, perColumn, _period);
    final ends = columnEnds(series.candles, perColumn, _period);
    // The indicators are those of the candles before they were merged.
    final inTime = _period == ChartPeriod.month || perColumn > 1;
    final name = l10n.candleChartSemantics(periodLabel(l10n, _period));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LessonCue(
          key: const ValueKey(LessonTrigger.candleChart),
          trigger: LessonTrigger.candleChart,
          child: Semantics(
            image: true,
            label: [
              indicators ? _withAverage(l10n, name, inTime: inTime) : name,
              if (merged.isNotEmpty) _summary(l10n, merged, locale),
            ].join('. '),
            child: SizedBox(
              height: kChartHeight,
              child: CustomPaint(
                size: Size.infinite,
                painter: CandleChartPainter(merged, average: [
                  if (indicators)
                    for (final i in ends) series.average[i],
                ]),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(l10n.candleLegend(_span(l10n, perColumn, inTime: true)),
            style: AppText.caption),
        if (indicators)
          _panel(l10n, series, [for (final i in ends) series.rsiValues[i]],
              inTime: inTime, inColumns: true),
      ],
    );
  }

  Widget _panel(AppLocalizations l10n, _Series series, List<double?> rsi,
          {required bool inTime, required bool inColumns}) =>
      LessonCue(
        key: const ValueKey(LessonTrigger.indicators),
        trigger: LessonTrigger.indicators,
        child: IndicatorPanel(
          averageKurus: series.average.lastOrNull,
          averageSpan: _span(l10n, smaPeriod, inTime: inTime),
          rsi: rsi,
          rsiSpan: _span(l10n, rsiPeriod, inTime: inTime),
          inColumns: inColumns,
        ),
      );

  /// [count] candles of the period, as such or as the time that they take.
  String _span(AppLocalizations l10n, int count, {required bool inTime}) =>
      !inTime
          ? l10n.spanCandles(count)
          : switch (_period) {
              ChartPeriod.day => l10n.spanMinutes(count),
              ChartPeriod.week || ChartPeriod.month => l10n.spanHours(count),
              ChartPeriod.all => l10n.spanDays(count),
            };

  String _withAverage(AppLocalizations l10n, String chart,
          {required bool inTime}) =>
      !inTime
          ? l10n.chartAverageCandles(chart, '$smaPeriod')
          : _period == ChartPeriod.all
              ? l10n.chartAverageDays(chart, '$smaPeriod')
              : l10n.chartAverageHours(chart, '$smaPeriod');

  /// What the colours and heights of [candles] show.
  static String _summary(
      AppLocalizations l10n, List<Candle> candles, String locale) {
    var up = 0, down = 0;
    var high = candles.first.h, low = candles.first.l;
    for (final k in candles) {
      if (k.c > k.o) up++;
      if (k.c < k.o) down++;
      if (k.h > high) high = k.h;
      if (k.l < low) low = k.l;
    }
    String price(int kurus) => l10n.moneyTl(formatKurus(kurus, locale));
    return l10n.candleChartSummary(
        '$up',
        '$down',
        '${candles.length - up - down}',
        price(candles.first.o),
        price(candles.last.c),
        price(high),
        price(low));
  }
}

/// The candles of a period with what is calculated from their closes, once and
/// only if it is shown.
class _Series {
  _Series(this.candles);

  final List<Candle> candles;
  late final List<int> closes = [for (final k in candles) k.c];
  late final List<int?> average = sma(closes, smaPeriod);
  late final List<double?> rsiValues = rsi(closes, rsiPeriod);
}

class _IndicatorButton extends StatelessWidget {
  const _IndicatorButton(
      {required this.lock, required this.isOn, required this.onTap});

  /// When it can be used, if that is not yet.
  final String? lock;
  final bool isOn;

  /// Null turns it off.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final label = AppLocalizations.of(context)!.toolIndicators;
    final color = onTap == null
        ? AppColors.textMuted
        : isOn
            ? AppColors.text
            : AppColors.accent;
    final icon = lock != null
        ? Icons.lock_outline
        : isOn
            ? Icons.check
            : null;
    return Semantics(
      container: true,
      button: true,
      enabled: onTap != null,
      toggled: lock == null ? isOn : null,
      label: [label, ?lock].join(', '),
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: onTap == null
            ? AppColors.surface
            : isOn
                ? AppColors.surface2
                : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(
              color: onTap == null ? AppColors.surface2 : AppColors.accent),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: color),
                  const SizedBox(width: 4),
                ],
                Flexible(
                  child: Text(label,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: isOn ? FontWeight.w700 : FontWeight.w400,
                          color: color)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
