/// What the portfolio is worth and how it is divided. Values are only added up
/// from published prices; no floating point is involved.
library;

import 'account.dart';
import 'trade_math.dart';

/// Share of [companyId] in the portfolio, in basis points rounded down, after
/// buying [qty] shares at its price in [pricesKurus].
///
/// The portfolio is the cash that is left, the part reserved for fund orders
/// included, and every holding at its price or NAV. A holding whose price or
/// NAV is unknown counts at what it cost: the share is then an estimate, but
/// neither the warning nor the buy depends on another instrument's data.
///
/// [pricesKurus] must hold a positive price of [companyId]. For a buy that the
/// cash does not cover the result has no meaning, but stays in 0..10000.
int concentrationBpAfterBuy(AccountState a, Map<String, int> pricesKurus,
    Map<String, int> navsE4, String companyId, int qty) {
  final price = BigInt.from(pricesKurus[companyId]!);
  final gross = BigInt.from(qty) * price;
  final held = BigInt.from(a.position(companyId)?.qty ?? 0) * price;
  final value = held + gross;
  if (!gross.isValidInt) return 10000;
  // The gross leaves the cash and comes back as shares.
  var total = BigInt.from(a.cashKurus) +
      held -
      BigInt.from(commissionKurus(gross.toInt()));
  for (final p in a.positions) {
    if (p.instrumentId == companyId) continue;
    total += BigInt.from(_valueKurus(p, pricesKurus, navsE4) ?? p.costBasisKurus);
  }
  if (value >= total) return 10000;
  return (value * BigInt.from(10000) ~/ total).toInt();
}

/// Null when the price or NAV is unknown.
int? _valueKurus(
    Position p, Map<String, int> pricesKurus, Map<String, int> navsE4) {
  final quote = switch (p.kind) {
    InstrumentKind.stock => pricesKurus[p.instrumentId],
    InstrumentKind.fund => navsE4[p.instrumentId],
  };
  if (quote == null || quote <= 0) return null;
  return switch (p.kind) {
    InstrumentKind.stock => stockGrossKurus(p.qty, quote),
    InstrumentKind.fund => fundGrossKurus(p.qty, quote),
  };
}
