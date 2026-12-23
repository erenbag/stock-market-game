import 'package:material_ui/material_ui.dart';

import '../../domain/account.dart';
import '../../domain/market_playback.dart';
import '../../domain/money.dart';
import '../../domain/trade_math.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';
import '../widgets/local_time.dart';

/// A fund order that waits for its price: when it is filled, what is held back
/// until then, and a button to cancel it. Without [onCancel] the button is off.
class PendingOrderCard extends StatelessWidget {
  const PendingOrderCard(
      {super.key, required this.order, required this.onCancel});

  final FundOrder order;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    String money(int kurus) => l10n.moneyTl(formatKurus(kurus, locale));
    final time =
        localDayTime(context)(MarketPlayback.nextNavMs(order.createdMs));
    final amount = order.amountKurus ?? 0;
    final (title, note) = switch (order.side) {
      TradeSide.buy => (
          l10n.fundPendingBuy(money(amount)),
          l10n.fundPendingBuyNote(
              time, money(checkedSum(amount, commissionKurus(amount)))),
        ),
      TradeSide.sell => (
          l10n.fundPendingSell(formatUnits(order.qty ?? 0, locale)),
          l10n.fundPendingSellNote(time),
        ),
    };
    return Container(
      key: ValueKey('fund-order-${order.id}'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppText.rowTitle),
          const SizedBox(height: 4),
          Text(note, style: AppText.caption),
          TextButton(
            onPressed: onCancel,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.accent,
              disabledForegroundColor: AppColors.textMuted,
              minimumSize: const Size(48, 48),
              padding: EdgeInsets.zero,
            ),
            child: Text(l10n.fundCancelOrder,
                semanticsLabel: '${l10n.fundCancelOrder}, $title'),
          ),
        ],
      ),
    );
  }
}
