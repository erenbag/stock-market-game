import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'fixture_site.dart';

void main() {
  test('fixture site loads with manifest and 20 companies', () {
    final files = FixtureSite.load();
    expect(files, contains('manifest.json'));
    expect(files, contains('manifest.sig'));
    expect(files.containsKey('fixture.json'), isFalse);
    final universe = jsonDecode(utf8.decode(files['universe.json']!)) as Map;
    expect((universe['companies'] as List).length, 20);
    expect(FixtureSite.publicKey, isNotEmpty);
    expect(FixtureSite.smallOrderKeys.length, 14);
    expect(FixtureSite.nowMs, greaterThan(FixtureSite.launchMs));
  });
}
