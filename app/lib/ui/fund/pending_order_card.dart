import 'package:material_ui/material_ui.dart';

import '../../account_controller.dart';
import '../../app_scope.dart';
import '../../domain/account.dart';
import '../../domain/catch_up_result.dart';
import '../../domain/market_playback.dart';
import '../../domain/money.dart';
import '../../domain/trade_math.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';
import '../trade/sheet_widgets.dart';
import '../trade/trade_texts.dart';
import '../widgets/local_time.dart';

/// A fund order that waits for its price: when it is filled, what is held back
/// until then, and a button to cancel it.
class PendingOrderCard extends StatefulWidget {
  const PendingOrderCard({
    super.key,
    required this.order,
    this.fundName,
    required this.enabled,
  });

  final FundOrder order;

  /// Shown where orders of several funds stand together.
  final String? fundName;

  /// Whether orders can be cancelled now.
  final bool enabled;

  @override
  State<PendingOrderCard> createState() => _PendingOrderCardState();
}

class _PendingOrderCardState extends State<PendingOrderCard> {
  bool _cancelling = false;

  Future<void> _cancel() async {
    if (_cancelling) return;
    setState(() => _cancelling = true);
    // The card may be gone when the cancellation ends; these are not.
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final account = AppScope.accountOf(context);
    final orderId = widget.order.id;
    final result = await account.cancelFundOrder(orderId);
    if (mounted) setState(() => _cancelling = false);
    if (result is OrderRejected) {
      showOrderMessage(messenger, Icons.info_outline, AppColors.text,
          _notCancelledText(l10n, account, orderId, result.error));
    } else {
      showOrderMessage(
          messenger, Icons.check, AppColors.up, l10n.fundCancelled);
    }
  }

  /// A closed order was filled, but for the rare one that was given up.
  static String _notCancelledText(AppLocalizations l10n,
      AccountController account, int orderId, TradeError error) {
    final gaveUp = account.appliedEvents
        .any((e) => e is FundOrderVoided && e.order.id == orderId);
    return error == TradeError.alreadyClosed && !gaveUp
        ? l10n.fundAlreadyFilled
        : tradeErrorText(l10n, error);
  }

  @override
  Widget build(BuildContext context) {
    final PendingOrderCard(:order, :fundName) = widget;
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
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (fundName != null) ...[
            Text(fundName, style: AppText.rowTitle),
            const SizedBox(height: 2),
          ],
          Text(title,
              style: fundName == null ? AppText.rowTitle : AppText.body),
          const SizedBox(height: 4),
          Text(note, style: AppText.caption),
          TextButton(
            onPressed: widget.enabled && !_cancelling ? _cancel : null,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.accent,
              disabledForegroundColor: AppColors.textMuted,
              minimumSize: const Size(48, 48),
              padding: EdgeInsets.zero,
            ),
            child: Text(l10n.fundCancelOrder,
                semanticsLabel:
                    [l10n.fundCancelOrder, ?fundName, title].join(', ')),
          ),
        ],
      ),
    );
  }
}
