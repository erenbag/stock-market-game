import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:stockgame/app_scope.dart';
import 'package:stockgame/app_version.dart';
import 'package:stockgame/l10n/app_localizations.dart';
import 'package:stockgame/market_controller.dart';
import 'package:stockgame/ui/profile/profile_screen.dart';

import '../support/fake_market_source.dart';
import '../support/trading_app.dart';

void _mockVersion() => PackageInfo.setMockInitialValues(
      appName: 'stockgame',
      packageName: 'io.github.erenbag.stockgame',
      version: '0.2.0',
      buildNumber: '2',
      buildSignature: '',
    );

Future<void> _pump(WidgetTester tester, Widget home,
    {Locale locale = const Locale('tr')}) async {
  final market = MarketController(source: FakeSource());
  addTearDown(market.dispose);
  await tester.pumpWidget(MaterialApp(
    locale: locale,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: AppScope(
        controller: market, account: idleAccount(market), child: home),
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
    // The level is not known without an account.
    expect(find.text('—'), findsOneWidget);
    expect(find.text('Türkçe'), findsOneWidget);
    expect(find.text('Kurgusal piyasa · yatırım tavsiyesi değildir'),
        findsOneWidget);
    expect(
        find.text('İlerlemen yalnız bu telefonda durur. Uygulamayı silersen ya '
            'da telefon değiştirirsen kaybolur.'),
        findsOneWidget);
  });

  testWidgets('profile in English', (tester) async {
    await _pump(tester, const Scaffold(body: ProfileScreen()),
        locale: const Locale('en'));
    expect(find.text('Version 0.2.0 (2)'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
  });
}
