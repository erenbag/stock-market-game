/// What a stock order would do right now, for the confirmation sheets.
library;

import 'account.dart';
import 'trade_math.dart';

int _commission(int grossKurus) => commissionKurus(grossKurus);

/// Uses the same math and the same checks as the ledger. The ledger decides
/// again when the order is placed, at the price of that moment.
class StockTradePreview {
  const StockTradePreview._({
    this.grossKurus,
    this.commissionKurus,
    this.totalKurus,
    this.availableAfterKurus,
    this.error,
  });

  /// [account] is null while it is loading: the amounts are known, whether the
  /// order can go through is not. [qty] is null when none was entered.
  factory StockTradePreview.of({
    required AccountState? account,
    required TradeSide side,
    required String companyId,
    required int? qty,
    required int? priceKurus,
  }) {
    if (priceKurus == null || priceKurus <= 0) {
      return const StockTradePreview._(error: TradeError.noPrice);
    }
    if (qty == null || qty <= 0) {
      return const StockTradePreview._(error: TradeError.invalidQty);
    }
    try {
      final gross = stockGrossKurus(qty, priceKurus);
      final commission = _commission(gross);
      final isBuy = side == TradeSide.buy;
      final total = checkedSum(gross, isBuy ? commission : -commission);
      TradeError? error;
      int? after;
      if (account != null) {
        final available = account.availableKurus;
        if (isBuy && total > available) {
          error = TradeError.insufficientCash;
        } else if (!isBuy && qty > (account.position(companyId)?.qty ?? 0)) {
          error = TradeError.insufficientQty;
        } else {
          after = checkedSum(available, isBuy ? -total : total);
        }
      }
      return StockTradePreview._(
        grossKurus: gross,
        commissionKurus: commission,
        totalKurus: total,
        availableAfterKurus: after,
        error: error,
      );
    } on TradeOverflow {
      return const StockTradePreview._(error: TradeError.overflow);
    }
  }

  final int? grossKurus;
  final int? commissionKurus;

  /// What a buy costs or a sale brings in, commission included.
  final int? totalKurus;

  /// Cash that can be spent afterwards, without the part reserved for fund
  /// orders. Null when the order cannot go through.
  final int? availableAfterKurus;

  /// Why the ledger would refuse the order, null if it would not.
  final TradeError? error;
}

/// Why the ledger refuses a stop-loss on [companyId] at [priceKurus], null if it
/// does not. The ledger itself uses this. [qty] and [triggerKurus] are null when
/// none was entered.
TradeError? stopOrderError({
  required AccountState account,
  required String companyId,
  required int? qty,
  required int? triggerKurus,
  required int? priceKurus,
}) {
  if (priceKurus == null || priceKurus <= 0) return TradeError.noPrice;
  if (qty == null || qty <= 0 || triggerKurus == null || triggerKurus <= 0) {
    return TradeError.invalidQty;
  }
  if (qty > (account.position(companyId)?.qty ?? 0)) {
    return TradeError.insufficientQty;
  }
  if (account.activeStop(companyId) != null) return TradeError.stopExists;
  if (triggerKurus >= priceKurus) return TradeError.triggerNotBelowPrice;
  return null;
}
