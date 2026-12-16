import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'config/game_config.g.dart';
import 'l10n/app_localizations.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const StockGameApp());
}

class StockGameApp extends StatelessWidget {
  const StockGameApp({super.key, this.locale = const Locale('tr')});

  /// First release ships in Turkish; tests pass other locales.
  final Locale locale;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: GameConfig.gameName,
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: const _HomeScreen(),
    );
  }
}

class _HomeScreen extends StatelessWidget {
  const _HomeScreen();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(GameConfig.gameName, style: theme.textTheme.headlineMedium),
            const SizedBox(height: 8),
            Text(AppLocalizations.of(context)!.appTagline),
          ],
        ),
      ),
    );
  }
}
