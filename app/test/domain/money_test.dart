import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/domain/money.dart';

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

  test('formatQty groups the digits', () {
    expect(formatQty(0, 'tr'), '0');
    expect(formatQty(999, 'tr'), '999');
    expect(formatQty(2372, 'tr'), '2.372');
    expect(formatQty(2372, 'en'), '2,372');
    expect(formatQty(1234567, 'tr'), '1.234.567');
  });
}
