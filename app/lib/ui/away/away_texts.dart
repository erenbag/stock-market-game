import '../../data/schema.dart';
import '../../domain/account.dart';
import '../../domain/catch_up_result.dart';
import '../../domain/money.dart';
import '../../l10n/app_localizations.dart';
import '../news/news_texts.dart';

/// What the market did to the account, as one or two sentences: in the summary
/// and in the notice.
String awayEventText(
    AppLocalizations l10n, Universe u, AppliedEvent e, String locale) {
  String money(int kurus) => l10n.moneyTl(formatKurus(kurus, locale));
  String company(String id) => companyOf(u, id)?.name ?? id;
  return switch (e) {
    StopSold(:final trade) => l10n.eventStopSold(
        formatQty(trade.qty, locale),
        company(trade.instrumentId),
        money(trade.priceKurus!),
        money(trade.grossKurus - trade.commissionKurus)),
    StopVoided() => l10n.eventStopVoided,
    DividendApplied(:final companyId, :final qtyHeld, :final amountKurus) =>
      l10n.eventDividend(
          company(companyId), formatQty(qtyHeld, locale), money(amountKurus)),
    FundOrderFilled(:final trade) => l10n.eventFundFilled(
        formatUnits(trade.qty, locale), trade.instrumentId),
    FundOrderVoided(:final order) => order.side == TradeSide.buy
        ? l10n.eventFundBuyVoided
        : l10n.eventFundSaleVoided,
  };
}
