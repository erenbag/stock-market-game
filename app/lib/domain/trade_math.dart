/// Integer money math for trading (ADR-0005, docs/veri-modeli.md section 2).
///
/// Money is in kurus, fund units in micro-units (10^-6 unit), NAV in
/// `nav_e4` (TL x 10^4). No floating point is involved. Dart ints are 64-bit
/// and wrap silently, so every product goes through [BigInt].
library;

import '../config/game_config.g.dart';

/// A result does not fit in int64.
class TradeOverflow implements Exception {
  @override
  String toString() => 'TradeOverflow';
}

final BigInt _ppmScale = BigInt.from(1000000);

/// Micro-units x nav_e4 per kurus.
final BigInt _fundScale = BigInt.from(100000000);

int _toInt(BigInt value) {
  if (!value.isValidInt) throw TradeOverflow();
  return value.toInt();
}

/// [numerator] / [denominator] rounded half up; both must be non-negative.
BigInt _halfUp(BigInt numerator, BigInt denominator) =>
    (numerator * BigInt.two + denominator) ~/ (denominator * BigInt.two);

void _require(bool ok, String message) {
  if (!ok) throw ArgumentError(message);
}

/// Commission on [grossKurus], half up, with no minimum. Buys, sales and fund
/// trades pay the same rate.
///
/// Throws [ArgumentError] if [grossKurus] is negative or [ppm] is outside
/// 0 <= ppm < 1 000 000.
int commissionKurus(int grossKurus, {int ppm = GameConfig.commissionPpm}) {
  _require(grossKurus >= 0, 'grossKurus must not be negative');
  _require(ppm >= 0 && ppm < 1000000, 'ppm must be in [0, 1000000)');
  return _toInt(_halfUp(BigInt.from(grossKurus) * BigInt.from(ppm), _ppmScale));
}

/// Value of [qty] shares at [priceKurus].
///
/// Throws [ArgumentError] unless both are positive, [TradeOverflow] if the
/// result does not fit in int64.
int stockGrossKurus(int qty, int priceKurus) {
  _require(qty > 0, 'qty must be positive');
  _require(priceKurus > 0, 'priceKurus must be positive');
  return _toInt(BigInt.from(qty) * BigInt.from(priceKurus));
}

/// Dividend on [qty] shares; 0 for a dividend of 0.
///
/// Throws [ArgumentError] unless [qty] is positive and [perShareKurus] is not
/// negative, [TradeOverflow] if the result does not fit in int64.
int dividendKurus(int qty, int perShareKurus) {
  _require(qty > 0, 'qty must be positive');
  _require(perShareKurus >= 0, 'perShareKurus must not be negative');
  return _toInt(BigInt.from(qty) * BigInt.from(perShareKurus));
}

/// Micro-units bought with [amountKurus] at [navE4], rounded down; may be 0.
///
/// Throws [ArgumentError] if [amountKurus] is negative or [navE4] is not
/// positive, [TradeOverflow] if the result does not fit in int64.
int fundUnitsForAmount(int amountKurus, int navE4) {
  _require(amountKurus >= 0, 'amountKurus must not be negative');
  _require(navE4 > 0, 'navE4 must be positive');
  return _toInt(BigInt.from(amountKurus) * _fundScale ~/ BigInt.from(navE4));
}

/// Value of [units] micro-units at [navE4], half up; may be 0.
///
/// Throws [ArgumentError] unless both are positive, [TradeOverflow] if the
/// result does not fit in int64.
int fundGrossKurus(int units, int navE4) {
  _require(units > 0, 'units must be positive');
  _require(navE4 > 0, 'navE4 must be positive');
  return _toInt(
      _halfUp(BigInt.from(units) * BigInt.from(navE4), _fundScale));
}

/// [a] + [b]. Throws [TradeOverflow] if the sum does not fit in int64.
int checkedSum(int a, int b) => _toInt(BigInt.from(a) + BigInt.from(b));

/// Part of [costBasis] that leaves the position when [sellQty] of [qty] is
/// sold (average cost), half up; selling everything removes all of it.
///
/// Throws [ArgumentError] unless [costBasis] >= 0 and 0 < [sellQty] <= [qty].
int removedCostKurus(int costBasis, int sellQty, int qty) {
  _require(costBasis >= 0, 'costBasis must not be negative');
  _require(sellQty > 0 && sellQty <= qty, 'sellQty must be in (0, qty]');
  return _toInt(_halfUp(
      BigInt.from(costBasis) * BigInt.from(sellQty), BigInt.from(qty)));
}

/// Change from [reference] to [value] in basis points, half away from zero, so
/// that a fall is rounded like a rise. Null when [reference] is not positive or
/// the result does not fit in int64.
int? changeBp(int value, int reference) {
  if (reference <= 0) return null;
  final change =
      (BigInt.from(value) - BigInt.from(reference)) * BigInt.from(10000);
  final bp = _halfUp(change.abs(), BigInt.from(reference));
  final signed = change.isNegative ? -bp : bp;
  return signed.isValidInt ? signed.toInt() : null;
}

/// What a share of a position has cost on average, half up.
///
/// Throws [ArgumentError] unless [costBasis] >= 0 and [qty] is positive.
int averageCostKurus(int costBasis, int qty) {
  _require(costBasis >= 0, 'costBasis must not be negative');
  _require(qty > 0, 'qty must be positive');
  return _toInt(_halfUp(BigInt.from(costBasis), BigInt.from(qty)));
}

/// Whether [priceKurus] is below the average price paid for the [qty] shares
/// of a position. [costBasis] includes the commissions, which alone are not a
/// fall of the price.
///
/// Every purchase may have rounded its commission up by half a kurus, and there
/// was at most one per share; a price that is one kurus lower is more than that.
bool isBelowPaidPrice(int costBasis, int qty, int priceKurus) {
  _require(costBasis >= 0, 'costBasis must not be negative');
  _require(qty > 0, 'qty must be positive');
  final shares = BigInt.from(qty);
  final cost = shares *
      BigInt.from(priceKurus) *
      (_ppmScale + BigInt.from(GameConfig.commissionPpm));
  return BigInt.from(costBasis) * _ppmScale - cost >
      shares * (_ppmScale ~/ BigInt.two);
}

/// What a fund unit has cost on average, in TL x 10^4 like a NAV, half up.
///
/// Throws [ArgumentError] unless [costBasis] >= 0 and [units] (micro-units) is
/// positive, [TradeOverflow] if the result does not fit in int64.
int averageCostE4(int costBasis, int units) {
  _require(costBasis >= 0, 'costBasis must not be negative');
  _require(units > 0, 'units must be positive');
  return _toInt(
      _halfUp(BigInt.from(costBasis) * _fundScale, BigInt.from(units)));
}

/// The largest quantity whose value at [priceKurus] plus commission fits
/// [availableKurus]; 0 if not even one does.
///
/// Throws [ArgumentError] unless [priceKurus] is positive.
int maxBuyQty(int availableKurus, int priceKurus) {
  _require(priceKurus > 0, 'priceKurus must be positive');
  if (availableKurus <= 0) return 0;
  final available = BigInt.from(availableKurus);
  final price = BigInt.from(priceKurus);
  final ppm = BigInt.from(GameConfig.commissionPpm);
  // Exact for a commission that is not rounded. Rounding moves the cost by half
  // a kurus at most, so one more may fit, never two.
  final qty = available * _ppmScale ~/ (price * (_ppmScale + ppm));
  final gross = (qty + BigInt.one) * price;
  final cost = gross + _halfUp(gross * ppm, _ppmScale);
  return _toInt(cost <= available ? qty + BigInt.one : qty);
}

/// The largest amount for a fund order that, with its commission, fits
/// [availableKurus]; 0 if there is none.
int maxFundAmountKurus(int availableKurus) => maxBuyQty(availableKurus, 1);
