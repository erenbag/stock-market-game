import 'package:material_ui/material_ui.dart';

import '../../domain/account.dart';
import '../../domain/money.dart';
import '../../domain/movement.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';
import '../widgets/local_time.dart';

/// One trade or dividend: what, when, how many and what it did to the cash.
/// Screen readers hear one sentence.
class MovementRow extends StatelessWidget {
  const MovementRow({super.key, required this.movement, required this.name});

  final Movement movement;
  final String name;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final Movement(:kind, :qty, :price, :cashKurus) = movement;
    final what = switch (kind) {
      MovementKind.stockBuy => l10n.moveStockBuy,
      MovementKind.stockSale => l10n.moveStockSale,
      MovementKind.stopSale => l10n.moveStopSale,
      MovementKind.fundBuy => l10n.moveFundBuy,
      MovementKind.fundSale => l10n.moveFundSale,
      MovementKind.dividend => l10n.moveDividend,
    };
    final isStock = movement.instrumentKind == InstrumentKind.stock;
    final time = localDayTime(context)(movement.timeMs);
    final count = isStock
        ? l10n.moveShares(formatQty(qty, locale))
        : l10n.moveUnits(formatUnitsShort(qty, locale));
    // The quantity and the amount say enough about a dividend.
    final priceText = kind == MovementKind.dividend
        ? null
        : l10n.moneyTl(
            isStock ? formatKurus(price, locale) : formatNav(price, locale));
    final amount = l10n.moneyTl(formatKurus(cashKurus.abs(), locale));
    final isIn = cashKurus >= 0;
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: [
        what,
        name,
        time,
        count,
        if (priceText != null) l10n.movePrice(priceText),
        isIn ? l10n.moveCashIn(amount) : l10n.moveCashOut(amount),
      ].join(', '),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$what · $name', style: AppText.rowTitle),
                const SizedBox(height: 2),
                Text([time, count, ?priceText].join(' · '),
                    style: AppText.caption),
              ],
            ),
            Text('${isIn ? '+' : '−'}$amount', style: AppText.body),
          ],
        ),
      ),
    );
  }
}
