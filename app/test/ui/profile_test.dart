import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:stockgame/app_version.dart';
import 'package:stockgame/l10n/app_localizations.dart';
import 'package:stockgame/ui/education/education_placeholder.dart';
import 'package:stockgame/ui/profile/profile_screen.dart';

void _mockVersion() => PackageInfo.setMockInitialValues(
      appName: 'stockgame',
      packageName: 'io.github.erenbag.stockgame',
      version: '0.2.0',
      buildNumber: '2',
      buildSignature: '',
    );

Future<void> _pump(WidgetTester tester, Widget home,
    {Locale locale = const Locale('tr')}) async {
  await tester.pumpWidget(MaterialApp(
    locale: locale,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
  ));
  await tester.pumpAndSettle();
}

void main() {
  setUp(_mockVersion);

  test('user agent and display version come from the same AppVersion',
      () async {
    final v = await loadAppVersion();
    expect(v.name, '0.2.0');
    expect(v.build, '2');
    expect(v.userAgent, 'stockgame/0.2.0');
  });

  testWidgets('profile shows version, level, language and data note',
      (tester) async {
    await _pump(tester, const Scaffold(body: ProfileScreen()));
    expect(find.text('Profil'), findsOneWidget);
    expect(find.text('Sürüm 0.2.0 (2)'), findsOneWidget);
    expect(find.text('1 · Stajyer'), findsOneWidget);
    expect(find.text('Türkçe'), findsOneWidget);
    expect(find.text('Kurgusal piyasa · yatırım tavsiyesi değildir'),
        findsOneWidget);
  });

  testWidgets('profile in English', (tester) async {
    await _pump(tester, const Scaffold(body: ProfileScreen()),
        locale: const Locale('en'));
    expect(find.text('Version 0.2.0 (2)'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
  });

  testWidgets('education placeholder', (tester) async {
    await _pump(tester, const Scaffold(body: EducationPlaceholder()));
    expect(find.text('Dersler yakında'), findsOneWidget);
    expect(
        find.text('Borsayı adım adım öğreten dersler üzerinde çalışıyoruz. '
            'Bu arada oyunda hisse ve fon alıp satabilirsin.'),
        findsOneWidget);
    expect(find.byIcon(Icons.school_outlined), findsOneWidget);
  });
}
