import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/domain/money.dart';
import 'package:stockgame/domain/trade_math.dart' show TradeOverflow;

void main() {
  group('formatKurus', () {
    const cases = <(int, String, String)>[
      (0, '0,00', '0.00'),
      (1, '0,01', '0.01'),
      (99, '0,99', '0.99'),
      (100, '1,00', '1.00'),
      (4210, '42,10', '42.10'),
      (-4210, '-42,10', '-42.10'),
      (-5, '-0,05', '-0.05'),
      (123456, '1.234,56', '1,234.56'),
      (100000000, '1.000.000,00', '1,000,000.00'),
    ];
    for (final (kurus, tr, en) in cases) {
      test('$kurus', () {
        expect(formatKurus(kurus, 'tr'), tr);
        expect(formatKurus(kurus, 'en'), en);
      });
    }

    test('locale tags and unknown locales', () {
      expect(formatKurus(4210, 'tr_TR'), '42,10');
      expect(formatKurus(4210, 'tr-TR'), '42,10');
      expect(formatKurus(4210, 'en_US'), '42.10');
      expect(formatKurus(100000000, 'de'), '1,000,000.00');
    });
  });

  group('formatBp', () {
    const cases = <(int, String, String)>[
      (0, '%0,00', '0.00%'),
      (1, '%0,01', '0.01%'),
      (99, '%0,99', '0.99%'),
      (100, '%1,00', '1.00%'),
      (310, '%3,10', '3.10%'),
      (-310, '%3,10', '3.10%'),
      (123456, '%1.234,56', '1,234.56%'),
    ];
    for (final (bp, tr, en) in cases) {
      test('$bp', () {
        expect(formatBp(bp, 'tr'), tr);
        expect(formatBp(bp, 'en'), en);
      });
    }

    test('unknown locale falls back to en', () {
      expect(formatBp(310, 'fr'), '3.10%');
    });
  });

  test('formatShare has one decimal, rounded down', () {
    const cases = <(int, String, String)>[
      (0, '%0,0', '0.0%'),
      (42, '%0,4', '0.4%'),
      (4633, '%46,3', '46.3%'),
      (5059, '%50,5', '50.5%'),
      (10000, '%100,0', '100.0%'),
    ];
    for (final (bp, tr, en) in cases) {
      expect(formatShare(bp, 'tr'), tr);
      expect(formatShare(bp, 'en'), en);
    }
  });

  test('formatLimit has only the decimals it needs', () {
    const cases = <(int, String, String)>[
      (5000, '%50', '50%'),
      (5050, '%50,5', '50.5%'),
      (3333, '%33,33', '33.33%'),
      (0, '%0', '0%'),
    ];
    for (final (bp, tr, en) in cases) {
      expect(formatLimit(bp, 'tr'), tr);
      expect(formatLimit(bp, 'en'), en);
    }
  });

  group('formatMillionsTl has one decimal, half away from zero', () {
    const cases = <(int, String, String)>[
      (1482960000, '14,8', '14.8'),
      (650000000, '6,5', '6.5'),
      (-15000000, '-0,2', '-0.2'),
      (15000000, '0,2', '0.2'),
      (14999999, '0,1', '0.1'),
      (-14999999, '-0,1', '-0.1'),
      (5000000, '0,1', '0.1'),
      (-5000000, '-0,1', '-0.1'),
      // Less than 0.05 million is 0, without a sign.
      (4999999, '0,0', '0.0'),
      (-4999999, '0,0', '0.0'),
      (0, '0,0', '0.0'),
      (995000000, '10,0', '10.0'),
      (123456789000, '1.234,6', '1,234.6'),
      (9223372036854775807, '92.233.720.368,5', '92,233,720,368.5'),
      (-9223372036854775807 - 1, '-92.233.720.368,5', '-92,233,720,368.5'),
    ];
    for (final (kurus, tr, en) in cases) {
      test('$kurus', () {
        expect(formatMillionsTl(kurus, 'tr'), tr);
        expect(formatMillionsTl(kurus, 'en'), en);
      });
    }
  });

  test('formatQty groups the digits', () {
    expect(formatQty(0, 'tr'), '0');
    expect(formatQty(999, 'tr'), '999');
    expect(formatQty(2372, 'tr'), '2.372');
    expect(formatQty(2372, 'en'), '2,372');
    expect(formatQty(1234567, 'tr'), '1.234.567');
  });

  test('formatNav has four decimals', () {
    const cases = <(int, String, String)>[
      (10250, '1,0250', '1.0250'),
      (9615, '0,9615', '0.9615'),
      (7, '0,0007', '0.0007'),
      (12345678, '1.234,5678', '1,234.5678'),
    ];
    for (final (nav, tr, en) in cases) {
      expect(formatNav(nav, 'tr'), tr);
      expect(formatNav(nav, 'en'), en);
    }
  });

  test('formatUnits shows every micro-unit and no trailing zeros', () {
    const cases = <(int, String, String)>[
      (0, '0', '0'),
      (1, '0,000001', '0.000001'),
      (10000000, '10', '10'),
      (1500000, '1,5', '1.5'),
      (97560975, '97,560975', '97.560975'),
      (9756097560, '9.756,09756', '9,756.09756'),
    ];
    for (final (units, tr, en) in cases) {
      expect(formatUnits(units, 'tr'), tr);
      expect(formatUnits(units, 'en'), en);
    }
    expect(formatUnits(9756097560, 'tr', grouped: false), '9756,09756');
  });

  test('formatUnitsShort has two decimals, more only below 0.01', () {
    expect(formatUnitsShort(97560975, 'tr'), '97,56');
    expect(formatUnitsShort(97569999, 'en'), '97.56');
    expect(formatUnitsShort(9756097560, 'tr'), '9.756,09');
    expect(formatUnitsShort(10000, 'tr'), '0,01');
    expect(formatUnitsShort(9756, 'tr'), '0,009756');
    expect(formatUnitsShort(0, 'tr'), '0,00');
  });

  group('parseDecimal', () {
    void check(int decimals, List<(String, int?, int?)> cases) {
      for (final (text, tr, en) in cases) {
        expect(parseDecimal(text, 'tr', decimals: decimals), tr,
            reason: 'tr "$text"');
        expect(parseDecimal(text, 'en', decimals: decimals), en,
            reason: 'en "$text"');
      }
    }

    test('amounts in kurus', () {
      check(2, [
        ('1.000,50', 100050, 100050),
        ('1,000.50', 100050, 100050),
        ('1000,5', 100050, 100050),
        ('1000.5', 100050, 100050),
        ('100', 10000, 10000),
        ('0', 0, 0),
        ('0,01', 1, 1),
        ('0,1', 10, 10),
        (',5', 50, 50),
        ('5,', 500, 500),
        ('1.234.567', 123456700, 123456700),
        ('1.234.567,89', 123456789, 123456789),
        (' 12,30 ', 1230, 1230),
        // Alone and before three digits it depends on the language.
        ('1.000', 100000, null),
        ('1,000', null, 100000),
      ]);
    });

    test('not a number', () {
      for (final text in [
        '', ' ', ',', '.', 'abc', '12a', '-5', '+5', '1e3', '1 000', //
        '1,234,56', '1.00,50', '1,2.3', '1000.000,50', '0.123,45', '1,005',
        '1..5', '1,,5', '1.2.3', '.500,1', '\u0661',
      ]) {
        expect(parseDecimal(text, 'tr', decimals: 2), isNull, reason: text);
      }
    });

    test('units in micro-units', () {
      check(6, [
        ('97,560975', 97560975, 97560975),
        ('97.560975', 97560975, 97560975),
        ('97,5609751', null, null),
        ('0,500', 500000, 500000),
        ('0.500', 500000, 500000),
        ('1,234', 1234000, 1234000000),
        ('1.234', 1234000000, 1234000),
      ]);
    });

    test('a number that does not fit is refused, not wrapped', () {
      expect(parseDecimal('92233720368547758,07', 'tr', decimals: 2),
          9223372036854775807);
      expect(() => parseDecimal('92233720368547758,08', 'tr', decimals: 2),
          throwsA(isA<TradeOverflow>()));
      expect(() => parseDecimal('9' * 40, 'tr', decimals: 6),
          throwsA(isA<TradeOverflow>()));
    });
  });

  test('formatRatio writes two decimals', () {
    expect(formatRatio(1282, 'tr'), '12,82');
    expect(formatRatio(94, 'tr'), '0,94');
    expect(formatRatio(1282, 'en'), '12.82');
    expect(formatRatio(123456, 'tr'), '1.234,56');
  });

  test('formatRsi writes one decimal', () {
    expect(formatRsi(200 / 3, 'tr'), '66,7');
    expect(formatRsi(200 / 3, 'en'), '66.7');
    expect(formatRsi(100, 'tr'), '100,0');
    expect(formatRsi(0, 'tr'), '0,0');
    expect(formatRsi(29.96, 'tr'), '30,0');
  });
}
