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

  test('the activity is locked to portrait', () {
    final activity = RegExp(r'<activity[^>]*>').firstMatch(manifest)!;
    expect(activity.group(0), contains('android:screenOrientation="portrait"'));
  });

  test('Android backup of game data is turned off', () {
    final application = RegExp(r'<application[^>]*>').firstMatch(manifest)!;
    expect(application.group(0), contains('android:allowBackup="false"'));
    expect(
      application.group(0),
      contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
    );
  });

  // Device-to-device transfer ignores allowBackup on some Android 12+ phones,
  // so the rules must exclude every domain for both transports.
  for (final section in ['cloud-backup', 'device-transfer']) {
    test('data extraction rules exclude everything from $section', () {
      final rules =
          File('android/app/src/main/res/xml/data_extraction_rules.xml')
              .readAsStringSync();
      final body =
          RegExp('<$section>(.*?)</$section>', dotAll: true).firstMatch(rules);
      expect(body, isNotNull);
      final excluded = RegExp(r'<exclude domain="([^"]+)" path="\." />')
          .allMatches(body!.group(1)!)
          .map((m) => m.group(1))
          .toList();
      expect(excluded, [
        'root',
        'file',
        'database',
        'sharedpref',
        'external',
        'device_root',
        'device_file',
        'device_database',
        'device_sharedpref',
      ]);
      expect(rules, isNot(contains('<include')));
    });
  }
}
