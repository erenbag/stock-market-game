/// What a catch-up with the market did to the account
/// (docs/veri-modeli.md section 7).
library;

import 'account.dart';

/// One market event with the rows it led to. Orders are given as they are
/// after the event.
sealed class AppliedEvent {
  const AppliedEvent(this.timeMs);

  /// Market time of the event.
  final int timeMs;
}

/// A dividend on [qtyHeld] shares. [amountKurus] is 0 for a dividend of 0,
/// which is recorded but pays nothing.
final class DividendApplied extends AppliedEvent {
  const DividendApplied(
    super.timeMs, {
    required this.companyId,
    required this.qtyHeld,
    required this.amountPerShareKurus,
    required this.amountKurus,
  });

  final String companyId;
  final int qtyHeld;
  final int amountPerShareKurus;
  final int amountKurus;
}

final class FundOrderFilled extends AppliedEvent {
  const FundOrderFilled(super.timeMs, {required this.order, required this.trade});
  final FundOrder order;
  final TradeRecord trade;
}

/// The order could not be filled at its NAV and is closed without a trade.
final class FundOrderVoided extends AppliedEvent {
  const FundOrderVoided(super.timeMs, {required this.order});
  final FundOrder order;
}

/// A stop-loss sold; the trade can be smaller than the order.
final class StopSold extends AppliedEvent {
  const StopSold(super.timeMs, {required this.order, required this.trade});
  final StopOrder order;
  final TradeRecord trade;
}

/// The stop-loss had no shares, or no price, to sell at and is closed without a
/// trade.
final class StopVoided extends AppliedEvent {
  const StopVoided(super.timeMs, {required this.order});
  final StopOrder order;
}

class CatchUpResult {
  /// The list is copied and cannot be modified.
  CatchUpResult({required List<AppliedEvent> events, required this.pending})
      : events = List.unmodifiable(events);

  /// In the order in which they were applied.
  final List<AppliedEvent> events;

  /// Prices are missing before the last published tick: an active stop may
  /// have fired there. Until they arrive, orders and cancellations are
  /// rejected with [TradeError.eventsPending].
  final bool pending;
}
