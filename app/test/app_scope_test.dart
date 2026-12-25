import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/app_scope.dart';

void main() {
  test('the default time zone is that of the device', () {
    final local = deviceLocalTime(1798804800000);
    expect(local.isUtc, isFalse);
    expect(local.millisecondsSinceEpoch, 1798804800000);
  });
}
