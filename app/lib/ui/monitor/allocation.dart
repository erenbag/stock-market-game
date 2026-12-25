import 'package:material_ui/material_ui.dart';

import '../../domain/money.dart';
import '../../domain/portfolio_view.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';

/// Cash, stocks and funds as a bar and as text. Three parts stay readable
/// however many holdings there are; the share of each is in its own card.
class Allocation extends StatelessWidget {
  const Allocation(this.view, {super.key});

  final PortfolioView view;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final parts = [
      (l10n.monitorCash, view.cashShareBp, AppColors.textMuted),
      (l10n.marketStocks, view.stockShareBp, AppColors.accent),
      (l10n.marketFunds, view.fundShareBp, AppColors.warning),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (view.totalKurus != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: SizedBox(
              height: 10,
              child: Row(
                spacing: 2,
                children: [
                  for (final (_, bp, color) in parts)
                    if (bp != null && bp > 0)
                      Expanded(
                          flex: bp,
                          child: ColoredBox(
                              color: color, child: const SizedBox.expand())),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        for (final (label, bp, color) in parts)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration:
                      BoxDecoration(color: color, shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('$label ${bp == null ? '—' : formatBp(bp, locale)}',
                      style: AppText.body),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
