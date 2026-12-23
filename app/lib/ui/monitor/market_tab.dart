import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../domain/account.dart';
import '../../l10n/app_localizations.dart';
import '../widgets/detail_parts.dart';
import 'fund_list.dart';
import 'market_list.dart';

/// The market tab: stocks or funds. [kind] belongs to the monitor, because the
/// tab itself is gone while another one is open.
class MarketTab extends StatelessWidget {
  const MarketTab({
    super.key,
    required this.ticker,
    required this.kind,
    required this.onKind,
  });

  final Listenable ticker;
  final InstrumentKind kind;
  final ValueChanged<InstrumentKind> onKind;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    const kinds = [InstrumentKind.stock, InstrumentKind.fund];
    return Column(
      children: [
        // Nothing to choose from before the first download.
        if (AppScope.of(context).playback != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
            child: SegmentRow(
              labels: [l10n.marketStocks, l10n.marketFunds],
              selected: kinds.indexOf(kind),
              onSelected: (i) => onKind(kinds[i]),
            ),
          ),
        Expanded(
          child: switch (kind) {
            InstrumentKind.stock => MarketList(ticker: ticker),
            InstrumentKind.fund => FundList(ticker: ticker),
          },
        ),
      ],
    );
  }
}
