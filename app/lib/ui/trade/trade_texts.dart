import '../../account_controller.dart';
import '../../domain/account.dart';
import '../../l10n/app_localizations.dart';

// No default branches: a new code without a text does not compile.

/// Why trading is closed and what the player can do about it.
String tradeBlockText(AppLocalizations l10n, TradeBlock block) =>
    switch (block) {
      TradeBlock.loading => l10n.blockLoading,
      TradeBlock.clockUnsynced => l10n.blockClockUnsynced,
      TradeBlock.storage => l10n.blockStorage,
      TradeBlock.ledgerDamaged => l10n.blockLedgerDamaged,
      TradeBlock.marketReset => l10n.blockMarketReset,
      TradeBlock.appOutdated => l10n.blockAppOutdated,
      TradeBlock.clockBehind => l10n.blockClockBehind,
      TradeBlock.dataEnded => l10n.blockDataEnded,
      TradeBlock.pricesMissing => l10n.blockPricesMissing,
    };

/// Why an order was refused and what the player can do about it.
String tradeErrorText(AppLocalizations l10n, TradeError error) =>
    switch (error) {
      TradeError.insufficientCash => l10n.errorInsufficientCash,
      TradeError.insufficientQty => l10n.errorInsufficientQty,
      TradeError.invalidQty => l10n.errorInvalidQty,
      TradeError.amountTooSmall => l10n.errorAmountTooSmall,
      TradeError.noPrice => l10n.errorNoPrice,
      TradeError.eventsPending => l10n.errorEventsPending,
      TradeError.clockBehind => l10n.errorClockBehind,
      TradeError.triggerNotBelowPrice => l10n.errorTriggerNotBelowPrice,
      TradeError.stopExists => l10n.errorStopExists,
      TradeError.alreadyClosed => l10n.errorAlreadyClosed,
      TradeError.overflow => l10n.errorOverflow,
      TradeError.storage => l10n.errorStorage,
      TradeError.ledgerDamaged => l10n.blockLedgerDamaged,
      TradeError.marketReset => l10n.blockMarketReset,
      TradeError.levelLocked => l10n.errorLevelLocked,
    };

/// Why trading is closed, or else why the order cannot go through; null when
/// neither is the case.
String? closedOrRefusedText(AppLocalizations l10n, TradeBlock? block,
    TradeError? error, String Function(TradeError) errorText) {
  if (block != null) return tradeBlockText(l10n, block);
  return error == null ? null : errorText(error);
}
