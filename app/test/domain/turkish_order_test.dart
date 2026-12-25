import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/domain/turkish_order.dart';

void main() {
  test('names are in the order of the Turkish alphabet', () {
    final names = [
      'Zeytin', 'Şifalı', 'Sarı', 'İnci', 'Irmak', 'Çaybahçe', 'Güvercin', //
      'Güneşköy', 'Gülümse', 'Ördek', 'Orman', 'Derinsu', 'Cam', 'Ünlü', 'Uçar',
    ]..sort(compareTurkish);
    expect(names, [
      'Cam', 'Çaybahçe', 'Derinsu', 'Gülümse', 'Güneşköy', 'Güvercin', //
      'Irmak', 'İnci', 'Orman', 'Ördek', 'Sarı', 'Şifalı', 'Uçar', 'Ünlü',
      'Zeytin',
    ]);
  });

  test('case, spaces, beginnings and other letters', () {
    expect(compareTurkish('ılık', 'ILIK'), 0);
    expect(compareTurkish('İnci', 'inci'), 0);
    expect(compareTurkish('Ada Gıda', 'Adana'), isNegative);
    expect(compareTurkish('Ada', 'Ada Gıda'), isNegative);
    expect(compareTurkish('Pas', 'Qua'), isNegative);
    expect(compareTurkish('Qua', 'Ray'), isNegative);
    expect(compareTurkish('3 Ada', 'Ada'), isNegative);
  });
}
