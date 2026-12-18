import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/config/game_config.g.dart';

void main() {
  final manifest =
      File('android/app/src/main/AndroidManifest.xml').readAsStringSync();

  test('only the INTERNET permission is requested', () {
    final permissions = RegExp(r'<uses-permission[^>]*android:name="([^"]+)"')
        .allMatches(manifest)
        .map((m) => m.group(1))
        .toList();
    expect(permissions, ['android.permission.INTERNET']);
  });

  test('cleartext traffic is disabled on the application', () {
    final application = RegExp(r'<application[^>]*>').firstMatch(manifest)!;
    expect(application.group(0), contains('android:usesCleartextTraffic="false"'));
  });

  test('data base URL is HTTPS', () {
    expect(GameConfig.dataBaseUrl, startsWith('https://'));
  });
}
