/// What the portfolio is worth and how it is divided. Values are only added up
/// from published prices; no floating point is involved.
library;

import 'account.dart';
import 'market_playback.dart';
import 'trade_math.dart';

/// The price of every stock and the NAV of every fund that [account] holds, at
/// [nowMs]. What is not known is left out.
({Map<String, int> pricesKurus, Map<String, int> navsE4}) heldQuotes(
    AccountState account, MarketPlayback playback, int nowMs) {
  final prices = <String, int>{};
  final navs = <String, int>{};
  for (final Position(:instrumentId, :kind) in account.positions) {
    switch (kind) {
      case InstrumentKind.stock:
        if (playback.priceAt(instrumentId, nowMs) case final price?) {
          prices[instrumentId] = price;
        }
      case InstrumentKind.fund:
        if (playback.navAt(instrumentId, nowMs) case final nav?) {
          navs[instrumentId] = nav;
        }
    }
  }
  return (pricesKurus: prices, navsE4: navs);
}

/// One holding. What depends on its price or NAV is null while that is unknown.
class PortfolioLine {
  const PortfolioLine._({
    required this.position,
    required this.averageCost,
    this.valueKurus,
    this.profitKurus,
    this.profitBp,
    this.shareBp,
  });

  final Position position;

  /// Per share in kurus, per fund unit in TL x 10^4; buy commissions included.
  final int averageCost;
  final int? valueKurus;

  /// Value less the cost of what is held, which includes the buy commissions.
  final int? profitKurus;

  /// Profit relative to the cost; also null when that is 0.
  final int? profitBp;

  /// Share of the whole portfolio; see [PortfolioView.cashShareBp].
  final int? shareBp;
}

/// The portfolio at given prices.
class PortfolioView {
  PortfolioView._({
    required this.cashKurus,
    required this.reservedKurus,
    required List<PortfolioLine> lines,
    this.totalKurus,
    this.returnBp,
    this.cashShareBp,
  }) : lines = List.unmodifiable(lines);

  /// A price or NAV that is missing or 0 is unknown.
  factory PortfolioView.build(AccountState account,
      Map<String, int> pricesKurus, Map<String, int> navsE4) {
    final positions = [
      for (final kind in [InstrumentKind.stock, InstrumentKind.fund])
        ...account.positions.where((p) => p.kind == kind),
    ];
    final values = [
      for (final p in positions) _knownValue(p, pricesKurus, navsE4),
    ];
    final total = _total(account.cashKurus, values);
    final shares = total == null
        ? null
        : allocationBp([account.cashKurus, ...values.nonNulls]);
    return PortfolioView._(
      cashKurus: account.cashKurus,
      reservedKurus: account.reservedKurus,
      totalKurus: total,
      returnBp:
          total == null ? null : changeBp(total, account.startingCashKurus),
      cashShareBp: shares?.first,
      lines: [
        for (final (i, p) in positions.indexed)
          PortfolioLine._(
            position: p,
            averageCost: switch (p.kind) {
              InstrumentKind.stock =>
                averageCostKurus(p.costBasisKurus, p.qty),
              InstrumentKind.fund => averageCostE4(p.costBasisKurus, p.qty),
            },
            valueKurus: values[i],
            profitKurus: switch (values[i]) {
              final value? => value - p.costBasisKurus,
              null => null,
            },
            profitBp: switch (values[i]) {
              final value? => changeBp(value, p.costBasisKurus),
              null => null,
            },
            shareBp: shares?[i + 1],
          ),
      ],
    );
  }

  /// The balance, [reservedKurus] included.
  final int cashKurus;

  /// The part of the cash held back for pending fund orders.
  final int reservedKurus;

  /// Stocks, then funds; each in the order of the account.
  final List<PortfolioLine> lines;

  /// Cash and every holding. Null when the value of one is unknown: a total
  /// without it would look like a loss.
  final int? totalKurus;

  /// Change of the total since the start of the ledger.
  final int? returnBp;

  /// The shares of the cash and of all [lines] add up to exactly 10 000. Null
  /// without a total.
  final int? cashShareBp;

  int? get stockShareBp => _shareOf(InstrumentKind.stock);
  int? get fundShareBp => _shareOf(InstrumentKind.fund);

  int? _shareOf(InstrumentKind kind) {
    if (cashShareBp == null) return null;
    var sum = 0;
    for (final line in lines) {
      if (line.position.kind == kind) sum += line.shareBp ?? 0;
    }
    return sum;
  }

  static int? _total(int cashKurus, List<int?> values) {
    var total = BigInt.from(cashKurus);
    for (final value in values) {
      if (value == null) return null;
      total += BigInt.from(value);
    }
    return total.isValidInt ? total.toInt() : null;
  }
}

/// Divides 10 000 basis points in proportion to [values], none of them
/// negative, by the largest remainder method; of equal remainders the first
/// goes first. Null when all are 0.
List<int>? allocationBp(List<int> values) {
  final total = values.fold(BigInt.zero, (sum, v) => sum + BigInt.from(v));
  if (total == BigInt.zero) return null;
  final parts = [
    for (final v in values) BigInt.from(v) * BigInt.from(10000),
  ];
  final shares = [for (final part in parts) (part ~/ total).toInt()];
  final rests = [for (final part in parts) part % total];
  final order = [for (var i = 0; i < values.length; i++) i]
    ..sort((a, b) {
      final byRest = rests[b].compareTo(rests[a]);
      return byRest != 0 ? byRest : a - b;
    });
  final left = 10000 - shares.fold<int>(0, (sum, s) => sum + s);
  for (final i in order.take(left)) {
    shares[i]++;
  }
  return shares;
}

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

int? _knownValue(
    Position p, Map<String, int> pricesKurus, Map<String, int> navsE4) {
  try {
    return _valueKurus(p, pricesKurus, navsE4);
  } on TradeOverflow {
    return null;
  }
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
