import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../l10n/app_localizations.dart';
import '../widgets/detail_parts.dart';
import 'fund_list.dart';
import 'market_list.dart';
import 'valuation_list.dart';

/// What the market tab can list, in the order of its choices.
enum MarketSection { stocks, funds, valuation }

/// The market tab: stocks, funds or the value table. [section] belongs to the
/// monitor, because the tab itself is gone while another one is open.
class MarketTab extends StatelessWidget {
  const MarketTab({
    super.key,
    required this.ticker,
    required this.section,
    required this.onSection,
  });

  final Listenable ticker;
  final MarketSection section;
  final ValueChanged<MarketSection> onSection;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      children: [
        // Nothing to choose from before the first download.
        if (AppScope.of(context).playback != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
            child: SegmentRow(
              labels: [
                for (final s in MarketSection.values)
                  switch (s) {
                    MarketSection.stocks => l10n.marketStocks,
                    MarketSection.funds => l10n.marketFunds,
                    MarketSection.valuation => l10n.marketValuation,
                  },
              ],
              selected: section.index,
              onSelected: (i) => onSection(MarketSection.values[i]),
            ),
          ),
        Expanded(
          child: switch (section) {
            MarketSection.stocks => MarketList(ticker: ticker),
            MarketSection.funds => FundList(ticker: ticker),
            MarketSection.valuation => ValuationList(ticker: ticker),
          },
        ),
      ],
    );
  }
}
