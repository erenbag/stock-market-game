/// What a fund order would ask for, for the order sheet.
library;

import 'account.dart';
import 'trade_math.dart';

int _commission(int grossKurus) => commissionKurus(grossKurus);

/// Uses the same math and the same checks as the ledger. What depends on the
/// NAV is an estimate at the last known one: the order is filled at the next
/// (ADR-0011).
class FundOrderPreview {
  const FundOrderPreview._({
    this.grossKurus,
    this.commissionKurus,
    this.totalKurus,
    this.units,
    this.roundedToAll = false,
    this.error,
  });

  const FundOrderPreview._refused(TradeError error) : this._(error: error);

  /// [account] is null while it is loading: the amounts are known, whether the
  /// order can go through is not. [amountKurus] is null when none was entered.
  factory FundOrderPreview.buy({
    required AccountState? account,
    required int? amountKurus,
    required int? navE4,
  }) {
    if (navE4 == null || navE4 <= 0) {
      return const FundOrderPreview._refused(TradeError.noPrice);
    }
    if (amountKurus == null || amountKurus <= 0) {
      return const FundOrderPreview._refused(TradeError.invalidQty);
    }
    try {
      final commission = _commission(amountKurus);
      final total = checkedSum(amountKurus, commission);
      final units = fundUnitsForAmount(amountKurus, navE4);
      return FundOrderPreview._(
        grossKurus: amountKurus,
        commissionKurus: commission,
        totalKurus: total,
        units: units,
        error: account != null && total > account.availableKurus
            ? TradeError.insufficientCash
            : units == 0
                ? TradeError.amountTooSmall
                : null,
      );
    } on TradeOverflow {
      return const FundOrderPreview._refused(TradeError.overflow);
    }
  }

  /// [units] are the micro-units entered, null when none were.
  ///
  /// When what would be left is worth less than half a kurus it could never be
  /// sold: the order is then for everything, see [roundedToAll].
  factory FundOrderPreview.sell({
    required AccountState? account,
    required String fundId,
    required int? units,
    required int? navE4,
  }) {
    if (navE4 == null || navE4 <= 0) {
      return const FundOrderPreview._refused(TradeError.noPrice);
    }
    if (units == null || units <= 0) {
      return const FundOrderPreview._refused(TradeError.invalidQty);
    }
    try {
      var sold = units;
      if (account != null) {
        final available = account.availableUnits(fundId);
        if (units > available) {
          return const FundOrderPreview._refused(TradeError.insufficientQty);
        }
        final rest = available - units;
        if (rest > 0 && fundGrossKurus(rest, navE4) == 0) sold = available;
      }
      final gross = fundGrossKurus(sold, navE4);
      final commission = _commission(gross);
      return FundOrderPreview._(
        grossKurus: gross,
        commissionKurus: commission,
        totalKurus: checkedSum(gross, -commission),
        units: sold,
        roundedToAll: sold != units,
        error: gross == 0 ? TradeError.amountTooSmall : null,
      );
    } on TradeOverflow {
      return const FundOrderPreview._refused(TradeError.overflow);
    }
  }

  /// Exact for a buy, an estimate for a sale; so are the commission and total.
  final int? grossKurus;
  final int? commissionKurus;

  /// What a buy sets aside or a sale brings in, commission included.
  final int? totalKurus;

  /// Micro-units: an estimate for a buy, for a sale exactly those to send.
  final int? units;

  /// The sale was made one of all available units.
  final bool roundedToAll;

  /// Why the ledger would refuse the order, null if it would not.
  final TradeError? error;
}
