import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/domain/trade_math.dart';

final _overflows = throwsA(isA<TradeOverflow>());

void main() {
  group('isBelowPaidPrice', () {
    test('compares prices; the commission is not a fall', () {
      // 10 at 42.10 cost 421.00 + 0.42.
      expect(isBelowPaidPrice(42142, 10, 4210), isFalse);
      expect(isBelowPaidPrice(42142, 10, 4211), isFalse);
      expect(isBelowPaidPrice(42142, 10, 4209), isTrue);
    });

    test('commissions rounded up trade by trade are not a fall either', () {
      // Five times 1 at 45.00, each with 0.045 rounded up to 0.05.
      expect(isBelowPaidPrice(22525, 5, 4500), isFalse);
      expect(isBelowPaidPrice(22525, 5, 4499), isTrue);
    });

    test('is about the average price', () {
      // 1 at 50.00 and 1 at 40.00: 45.00 on average.
      expect(isBelowPaidPrice(9009, 2, 4500), isFalse);
      expect(isBelowPaidPrice(9009, 2, 4400), isTrue);
    });
  });

  group('commissionKurus', () {
    const cases = <(int, int)>[
      (42500, 43),
      (42400, 42),
      (500, 1),
      (499, 0),
      (1, 0),
      (42100, 42),
      (0, 0),
    ];
    for (final (gross, expected) in cases) {
      test('$gross', () => expect(commissionKurus(gross), expected));
    }

    test('a zero rate charges nothing', () {
      expect(commissionKurus(42500, ppm: 0), 0);
    });

    test('rejects a negative gross and a rate outside [0, 1)', () {
      expect(() => commissionKurus(-1), throwsArgumentError);
      expect(() => commissionKurus(100, ppm: -1), throwsArgumentError);
      expect(() => commissionKurus(100, ppm: 1000000), throwsArgumentError);
    });
  });

  group('stockGrossKurus', () {
    test('quantity times price', () {
      expect(stockGrossKurus(10, 4210), 42100);
    });

    test('overflow is reported, not wrapped', () {
      expect(() => stockGrossKurus(4294967296, 4294967296), _overflows);
    });

    test('rejects non-positive quantity or price', () {
      expect(() => stockGrossKurus(0, 100), throwsArgumentError);
      expect(() => stockGrossKurus(-1, 100), throwsArgumentError);
      expect(() => stockGrossKurus(1, 0), throwsArgumentError);
      expect(() => stockGrossKurus(1, -100), throwsArgumentError);
    });
  });

  group('fundUnitsForAmount', () {
    test('rounds down', () {
      expect(fundUnitsForAmount(10000, 30000), 33333333);
      expect(fundUnitsForAmount(10000, 10250), 97560975);
    });

    test('a tiny amount buys no units', () {
      expect(fundUnitsForAmount(1, 2000000000), 0);
    });

    test('rejects a negative amount and a non-positive NAV', () {
      expect(() => fundUnitsForAmount(-1, 10000), throwsArgumentError);
      expect(() => fundUnitsForAmount(100, 0), throwsArgumentError);
      expect(() => fundUnitsForAmount(100, -1), throwsArgumentError);
    });
  });

  group('fundGrossKurus', () {
    test('rounds half up', () {
      expect(fundGrossKurus(97560975, 10260), 10010);
      expect(fundGrossKurus(5000, 10000), 1);
    });

    test('overflow is reported, not wrapped', () {
      expect(
          () => fundGrossKurus(9000000000000000000, 9000000000), _overflows);
    });

    test('rejects non-positive units or NAV', () {
      expect(() => fundGrossKurus(0, 10000), throwsArgumentError);
      expect(() => fundGrossKurus(-1, 10000), throwsArgumentError);
      expect(() => fundGrossKurus(1, 0), throwsArgumentError);
    });
  });

  test('checkedSum reports a sum outside int64', () {
    expect(checkedSum(42100, 42), 42142);
    expect(checkedSum(9223372036854775806, 1), 9223372036854775807);
    expect(() => checkedSum(9223372036854775807, 1), _overflows);
    expect(() => checkedSum(-9223372036854775808, -1), _overflows);
  });

  test('dividendKurus is shares times amount, checked', () {
    expect(dividendKurus(10, 85), 850);
    expect(dividendKurus(10, 0), 0);
    expect(() => dividendKurus(2, 9223372036854775807), _overflows);
    expect(() => dividendKurus(0, 85), throwsArgumentError);
    expect(() => dividendKurus(10, -1), throwsArgumentError);
  });

  group('removedCostKurus', () {
    test('partial sale removes the average cost, half up', () {
      expect(removedCostKurus(42142, 3, 10), 12643);
      expect(42142 - removedCostKurus(42142, 3, 10), 29499);
    });

    test('selling everything removes the whole basis', () {
      expect(removedCostKurus(42142, 10, 10), 42142);
    });

    test('rejects impossible inputs', () {
      expect(() => removedCostKurus(-1, 1, 2), throwsArgumentError);
      expect(() => removedCostKurus(100, 0, 2), throwsArgumentError);
      expect(() => removedCostKurus(100, -1, 2), throwsArgumentError);
      expect(() => removedCostKurus(100, 3, 2), throwsArgumentError);
      expect(() => removedCostKurus(100, 1, 0), throwsArgumentError);
    });
  });

  // T-14: a buy and an immediate sale at one NAV can never create money.
  test('fund round trip at one NAV never returns more than was paid', () {
    final random = Random(20261223);
    var sold = 0;
    for (var i = 0; i < 1000; i++) {
      final amount = 1 + random.nextInt(pow(10, 1 + random.nextInt(9)).toInt());
      final nav = 1 + random.nextInt(pow(10, 3 + random.nextInt(7)).toInt());
      final units = fundUnitsForAmount(amount, nav);
      if (units == 0) continue;
      sold++;
      expect(fundGrossKurus(units, nav), lessThanOrEqualTo(amount),
          reason: 'amount=$amount nav=$nav');
    }
    expect(sold, greaterThan(900));
  });

  // T-19: the same file is read by engine/tests/test_rounding_vectors.py.
  group('rounding_vectors_match_adr_0005', () {
    final vectors = jsonDecode(
            File('../engine/tests/vectors/rounding.json').readAsStringSync())
        as Map<String, dynamic>;

    void check(String name, int Function(Map<String, dynamic>) run) {
      test(name, () {
        final cases = (vectors[name] as List).cast<Map<String, dynamic>>();
        expect(cases, isNotEmpty);
        for (final c in cases) {
          final expected = c['expected'] as int?;
          if (expected == null) {
            expect(() => run(c), _overflows, reason: '$c');
          } else {
            expect(run(c), expected, reason: '$c');
          }
        }
      });
    }

    check('commission',
        (c) => commissionKurus(c['gross_kurus'] as int, ppm: c['ppm'] as int));
    check('stock_gross',
        (c) => stockGrossKurus(c['qty'] as int, c['price_kurus'] as int));
    check(
        'fund_units',
        (c) =>
            fundUnitsForAmount(c['amount_kurus'] as int, c['nav_e4'] as int));
    check('fund_gross',
        (c) => fundGrossKurus(c['units'] as int, c['nav_e4'] as int));
    check(
        'removed_cost',
        (c) => removedCostKurus(c['cost_basis_kurus'] as int,
            c['sell_qty'] as int, c['qty'] as int));
  });

  group('maxBuyQty', () {
    const cases = <(int, int, int)>[
      (10000000, 4210, 2372), // 2 373 cost 10 000 320
      (4214, 4210, 1),
      (4213, 4210, 0),
      (0, 4210, 0),
      (-1, 4210, 0),
      // The commission rounds down below half a kurus, up from there.
      (1, 1, 1),
      (400, 1, 400),
      (500, 1, 499),
      (9223372036854775807, 1, 9214157878975800007),
      (9223372036854775807, 9223372036854775807, 0),
    ];
    for (final (available, price, qty) in cases) {
      test('$available at $price', () {
        expect(maxBuyQty(available, price), qty);
      });
    }

    test('needs a price', () {
      expect(() => maxBuyQty(100, 0), throwsArgumentError);
    });
  });

  test('maxFundAmountKurus is exact at the boundary', () {
    const cases = <(int, int)>[
      (10000000, 9990010), // commission 9 990
      (9999999, 9990009),
      (10010, 10000),
      (10009, 9999),
      (500, 499), // 500 would cost 501
      (501, 500),
      (1, 1),
      (0, 0),
      (-5, 0),
    ];
    for (final (available, amount) in cases) {
      expect(maxFundAmountKurus(available), amount, reason: '$available');
    }
  });

  test('changeBp rounds half away from zero, both ways', () {
    for (final (value, ref, bp) in [
      (45000, 42142, 678),
      (4000, 4500, -1111),
      (20001, 20000, 1),
      (19999, 20000, -1),
      (20000, 20000, 0),
      (0, 5, -10000),
      (9223372036854775807, 9223372036854775806, 0),
    ]) {
      expect(changeBp(value, ref), bp, reason: '$value / $ref');
    }
    expect(changeBp(1, 0), isNull);
    expect(changeBp(9223372036854775807, 1), isNull);
  });

  test('average cost per share and per fund unit, half up', () {
    expect(averageCostKurus(42142, 10), 4214);
    expect(averageCostKurus(42145, 10), 4215);
    expect(averageCostE4(10010, 97560975), 10260);
    // 0.02 TL for 3 units is 0.006666... each; 0.01 TL for 8 is 0.00125.
    expect(averageCostE4(2, 3000000), 67);
    expect(averageCostE4(1, 8000000), 13);
    expect(averageCostE4(0, 5), 0);
  });
}
