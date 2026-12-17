import 'dart:async';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import 'app_scope.dart';
import 'config/game_config.g.dart';
import 'data/market_repository.dart';
import 'data/server_clock.dart';
import 'data/site_verifier.dart';
import 'l10n/app_localizations.dart';
import 'market_controller.dart';
import 'ui/app_shell.dart';
import 'ui/stock/stock_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  final supportDir = await getApplicationSupportDirectory();
  final info = await PackageInfo.fromPlatform();
  // Exactly one MarketRepository for the whole app: its refresh() is
  // single-flight per instance, so a second instance would break that.
  final repository = MarketRepository(
    client: http.Client(),
    cacheDir: supportDir,
    verifier: SiteVerifier(GameConfig.dataPublicKey),
    clock: ServerClock(),
    userAgent: 'stockgame/${info.version}',
  );
  final controller = MarketController(source: repository);
  runApp(StockGameApp(controller: controller));
  // Not awaited: the first frame never waits for the network.
  unawaited(controller.start());
}

class StockGameApp extends StatelessWidget {
  const StockGameApp({
    super.key,
    this.locale = const Locale('tr'),
    required this.controller,
  });

  /// First release ships in Turkish; tests pass other locales.
  final Locale locale;
  final MarketController controller;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      controller: controller,
      child: MaterialApp(
        title: GameConfig.gameName,
        theme: buildAppTheme(),
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: const AppShell(),
        onGenerateRoute: (settings) {
          if (settings.name == StockScreen.routeName) {
            final id = settings.arguments;
            if (id is String) {
              return MaterialPageRoute<void>(
                settings: settings,
                builder: (_) => StockScreen(companyId: id),
              );
            }
          }
          return null;
        },
      ),
    );
  }
}
