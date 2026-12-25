import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/domain/indicators.dart';

void main() {
  test('periods of the screen', () {
    expect(smaPeriod, 20);
    expect(rsiPeriod, 14);
  });

  group('sma', () {
    test('null until the period is full, mean rounded half up', () {
      // (20 + 31) / 2 = 25.5
      expect(sma([10, 20, 31], 2), [null, 15, 26]);
      // 24.5 rounds up, not to the even 24.
      expect(sma([24, 25], 2), [null, 25]);
    });

    test('a mean below the half rounds down', () {
      // (1 + 1 + 2) / 3 = 1.33
      expect(sma([1, 1, 2], 3), [null, null, 1]);
    });

    test('period 1 is the closes themselves', () {
      expect(sma([7, 9], 1), [7, 9]);
    });

    test('a period longer than the list gives only nulls', () {
      expect(sma([10], 2), [null]);
      expect(sma([10, 20], 20), [null, null]);
    });

    test('no closes, no values', () {
      expect(sma([], 20), isEmpty);
    });

    test('a sum beyond int64 does not wrap', () {
      expect(sma([9000000000000000000, 9000000000000000000], 2), [
        null,
        9000000000000000000,
      ]);
    });

    test('a period below 1 is refused', () {
      expect(() => sma([10], 0), throwsArgumentError);
    });
  });

  group('rsi', () {
    test('Wilder smoothing', () {
      // Changes +1 -2 +3 -1. Averages after three: gain 4/3, loss 2/3.
      // Then gain (4/3 * 2 + 0) / 3 = 8/9, loss (2/3 * 2 + 1) / 3 = 7/9.
      final values = rsi([44, 45, 43, 46, 45], 3);
      expect(values, hasLength(5));
      expect(values.sublist(0, 3), [null, null, null]);
      expect(values[3], closeTo(66.67, 0.01));
      expect(values[4], closeTo(53.33, 0.01));
    });

    test('only rises is 100', () {
      expect(rsi([1, 2, 4, 7, 11], 3), [null, null, null, 100, 100]);
    });

    test('only falls is 0', () {
      expect(rsi([11, 7, 4, 2, 1], 3), [null, null, null, 0, 0]);
    });

    test('no change at all is 50', () {
      expect(rsi([5, 5, 5, 5, 5], 3), [null, null, null, 50, 50]);
    });

    test('the first move after a flat start decides', () {
      expect(rsi([5, 5, 5, 5, 6], 3), [null, null, null, 50, 100]);
    });

    test('a period as long as the list or longer gives only nulls', () {
      expect(rsi([1, 2, 3], 3), [null, null, null]);
      expect(rsi([1, 2], 14), [null, null]);
      expect(rsi([1], 1), [null]);
    });

    test('no closes, no values', () {
      expect(rsi([], 14), isEmpty);
    });

    test('a period below 1 is refused', () {
      expect(() => rsi([10], 0), throwsArgumentError);
    });
  });
}
