import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/domain/time_format.dart';

void main() {
  test('formatClockIstanbul uses fixed UTC+03:00', () {
    const h = 3600000;
    const day = 24 * h;
    final cases = <int, String>{
      0: '03:00',
      21 * h: '00:00', // market day boundary
      21 * h + 5 * 60000: '00:05',
      23 * h + 59 * 60000: '02:59',
      day + 9 * h + 7 * 60000: '12:07',
      1798848000000: '03:00', // 2027-01-02T00:00Z
      1798785000000: '09:30', // fixture "now", 2027-01-01T06:30Z
    };
    cases.forEach((ms, text) {
      expect(formatClockIstanbul(ms), text, reason: '$ms');
    });
  });

  test('formatClock writes 24 hours the way of the language', () {
    expect(formatClock(DateTime.utc(2027, 1, 2), 'tr'), '00.00');
    expect(formatClock(DateTime.utc(2027, 1, 2), 'en'), '00:00');
    expect(formatClock(DateTime.utc(2027, 1, 2, 16, 5), 'tr-TR'), '16.05');
  });
}
