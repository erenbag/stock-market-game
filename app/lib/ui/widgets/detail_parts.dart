/// Parts that the stock and the fund screen share.
library;

import 'package:material_ui/material_ui.dart';

import '../../domain/account.dart';
import '../../domain/chart_series.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';
import '../tour/first_tour.dart';
import '../trade/sheet_widgets.dart';

/// Back button and, at the other end, [trailing].
class DetailHeader extends StatelessWidget {
  const DetailHeader({super.key, this.trailing});

  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Container(
        color: AppColors.surface,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          children: [
            const BackButton(),
            const Spacer(),
            if (trailing case final trailing?) ...[
              trailing,
              const SizedBox(width: 8),
            ],
          ],
        ),
      );
}

/// Around the scrolling part. The room at the end lets AL and SAT be scrolled
/// clear of the message that tells how an order ended.
EdgeInsets detailPadding(BuildContext context) => EdgeInsets.fromLTRB(
    16, 16, 16, 16 + MediaQuery.textScalerOf(context).scale(80));

/// The whole screen while there is nothing to show: no data yet, or an unknown
/// id.
class DetailMessage extends StatelessWidget {
  const DetailMessage(this.text, {super.key, this.style = AppText.title});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          leading: const BackButton(),
          backgroundColor: AppColors.surface,
        ),
        body: Center(child: Text(text, style: style)),
      );
}

String periodLabel(AppLocalizations l10n, ChartPeriod p) => switch (p) {
      ChartPeriod.day => l10n.stockPeriodDay,
      ChartPeriod.week => l10n.stockPeriodWeek,
      ChartPeriod.month => l10n.stockPeriodMonth,
      ChartPeriod.all => l10n.stockPeriodAll,
    };

class PeriodSelector extends StatelessWidget {
  const PeriodSelector({
    super.key,
    required this.periods,
    required this.selected,
    required this.onSelected,
  });

  final List<ChartPeriod> periods;
  final ChartPeriod selected;
  final ValueChanged<ChartPeriod> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SegmentRow(
      labels: [for (final p in periods) periodLabel(l10n, p)],
      selected: periods.indexOf(selected),
      onSelected: (i) => onSelected(periods[i]),
    );
  }
}

/// A row of equally wide choices of which one is [selected].
class SegmentRow extends StatelessWidget {
  const SegmentRow({
    super.key,
    required this.labels,
    this.locks = const {},
    required this.selected,
    required this.onSelected,
  });

  final List<String> labels;

  /// When a choice that is still locked can be used, by its index. It has a
  /// lock and can be tapped all the same.
  final Map<int, String> locks;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          for (final (i, label) in labels.indexed)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Semantics(
                  button: true,
                  selected: i == selected,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => onSelected(i),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: i == selected
                            ? AppColors.surface2
                            : AppColors.surface,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (locks.containsKey(i)) ...[
                            const Icon(Icons.lock_outline,
                                size: 16, color: AppColors.textMuted),
                            const SizedBox(width: 4),
                          ],
                          // Large text shrinks instead of breaking a word.
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                label,
                                semanticsLabel: switch (locks[i]) {
                                  final lock? => '$label, $lock',
                                  null => null,
                                },
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: i == selected
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                  color: i == selected
                                      ? AppColors.text
                                      : AppColors.textMuted,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
}

/// AL and SAT, with a [note] below. Without [onBuy] AL is off, without [onSell]
/// SAT.
class TradeButtons extends StatelessWidget {
  const TradeButtons(
      {super.key, required this.onBuy, required this.onSell, this.note});

  final VoidCallback? onBuy;
  final VoidCallback? onSell;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      children: [
        Row(
          children: [
            Expanded(
                child: TourTarget(
              TourStep.stock,
              child: _button(l10n.stockBuy, l10n.stockBuySemantics,
                  TradeSide.buy, onBuy),
            )),
            const SizedBox(width: 12),
            Expanded(
                child: _button(l10n.stockSell, l10n.stockSellSemantics,
                    TradeSide.sell, onSell)),
          ],
        ),
        if (note case final note?) ...[
          const SizedBox(height: 8),
          Text(note, style: AppText.caption),
        ],
      ],
    );
  }

  Widget _button(String label, String semantics, TradeSide side,
          VoidCallback? onPressed) =>
      FilledButton(
        onPressed: onPressed,
        style: tradeButtonStyle(side),
        child: Text(label, style: tradeButtonText, semanticsLabel: semantics),
      );
}
