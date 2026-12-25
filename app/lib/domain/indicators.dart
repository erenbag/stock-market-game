/// Indicators over the closes of the candles on screen. Nothing is traded at
/// them.
///
/// Both functions take closes oldest first and give one value per close, null
/// where there are not enough closes yet.
library;

/// In candles of the chart, whatever their length.
const int smaPeriod = 20, rsiPeriod = 14;

/// Simple moving average in kurus, rounded half up. Closes are not negative.
/// Null for the first [period] - 1.
List<int?> sma(List<int> closes, int period) {
  _checkPeriod(period);
  final out = List<int?>.filled(closes.length, null);
  final length = BigInt.from(period);
  var sum = BigInt.zero;
  for (var i = 0; i < closes.length; i++) {
    sum += BigInt.from(closes[i]);
    if (i >= period) sum -= BigInt.from(closes[i - period]);
    if (i >= period - 1) {
      out[i] = ((sum * BigInt.two + length) ~/ (length * BigInt.two)).toInt();
    }
  }
  return out;
}

/// Relative strength index, 0 to 100, with Wilder smoothing: 100 with only
/// rises, 0 with only falls, 50 without any change. Null for the first
/// [period], as that many changes are needed.
List<double?> rsi(List<int> closes, int period) {
  _checkPeriod(period);
  final out = List<double?>.filled(closes.length, null);
  var gain = 0.0;
  var loss = 0.0;
  for (var i = 1; i < closes.length; i++) {
    final change = closes[i] - closes[i - 1];
    final up = change > 0 ? change.toDouble() : 0.0;
    final down = change < 0 ? -change.toDouble() : 0.0;
    if (i <= period) {
      // The first averages are plain means of the first [period] changes.
      gain += up / period;
      loss += down / period;
    } else {
      gain = (gain * (period - 1) + up) / period;
      loss = (loss * (period - 1) + down) / period;
    }
    if (i >= period) {
      final total = gain + loss;
      // Divided first, so that only rises give exactly 100.
      out[i] = total == 0 ? 50 : gain / total * 100;
    }
  }
  return out;
}

void _checkPeriod(int period) {
  if (period < 1) {
    throw ArgumentError.value(period, 'period', 'must be at least 1');
  }
}
