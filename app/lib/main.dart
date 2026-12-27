import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'account_controller.dart';
import 'app_scope.dart';
import 'app_version.dart';
import 'config/game_config.g.dart';
import 'data/ledger/ledger_archive.dart';
import 'data/ledger/ledger_carry.dart';
import 'data/ledger/ledger_database.dart';
import 'data/market_repository.dart';
import 'data/server_clock.dart';
import 'data/site_verifier.dart';
import 'l10n/app_localizations.dart';
import 'market_controller.dart';
import 'ui/app_shell.dart';
import 'ui/away/account_notices.dart';
import 'ui/away/away_window.dart';
import 'ui/education/lesson_popup.dart';
import 'ui/education/lesson_screen.dart';
import 'ui/fund/fund_screen.dart';
import 'ui/ledger/market_reset_dialog.dart';
import 'ui/level/level_up_dialog.dart';
import 'ui/stock/stock_screen.dart';
import 'ui/theme.dart';
import 'ui/tour/first_tour.dart';
import 'ui/tour/guest_warning.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  final supportDir = await getApplicationSupportDirectory();
  final version = await loadAppVersion();
  final (:market, :account) = composeApp(
      supportDir: supportDir, client: http.Client(), version: version);
  runApp(StockGameApp(controller: market, account: account));
  // Not awaited: the first frame never waits for the network.
  unawaited(market.start());
  // Nor for the database (NFR-02).
  unawaited(WidgetsBinding.instance.waitUntilFirstFrameRasterized
      .then((_) => account.start()));
}

/// Builds the two controllers of the app; neither is started. [supportDir] is
/// the app's private directory: it holds the market cache and the ledger.
///
/// There is exactly one [MarketRepository] and one ledger connection for the
/// whole app: refreshes are single-flight per repository, and a second
/// connection could write behind the first one's back. Tests pass the
/// [publicKey] of their own signed files and a [clock].
({MarketController market, AccountController account}) composeApp({
  required Directory supportDir,
  required http.Client client,
  required AppVersion version,
  String publicKey = GameConfig.dataPublicKey,
  ServerClock? clock,
}) {
  final market = MarketController(
    source: MarketRepository(
      client: client,
      cacheDir: supportDir,
      verifier: SiteVerifier(publicKey),
      clock: clock ?? ServerClock(),
      userAgent: version.userAgent,
    ),
  );
  final ledgerFile = File(p.join(supportDir.path, 'ledger.sqlite'));
  final account = AccountController(
    market: market,
    openLedger: () => LedgerDatabase.open(ledgerFile),
    archiveLedger: (reason) => archiveLedger(ledgerFile, reason),
    carry: ProgressCarry(File(p.join(supportDir.path, 'ledger-carry.json'))),
  );
  return (market: market, account: account);
}

class StockGameApp extends StatefulWidget {
  const StockGameApp({
    super.key,
    this.locale = const Locale('tr'),
    required this.controller,
    this.account,
    this.toLocal,
  });

  /// First release ships in Turkish; tests pass other locales.
  final Locale locale;
  final MarketController controller;

  /// Null only in tests of screens without an account.
  final AccountController? account;

  /// The time zone; tests pass their own, see [AppScope.toLocal].
  final ToLocal? toLocal;

  @override
  State<StockGameApp> createState() => _StockGameAppState();
}

class _StockGameAppState extends State<StockGameApp> {
  final _lessonOffers = LessonOffers();
  final _marketResetWindow = MarketResetWindow();
  final _awayWindow = AwayWindow();
  final _levelUpWindow = LevelUpWindow();
  final _screenWatcher = ScreenWatcher();
  late final _tour = FirstTour(
      account: widget.account, nowMs: () => widget.controller.nowMs());
  late final _guestWarning = GuestWarning(_tour);

  @override
  void dispose() {
    _tour.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      controller: widget.controller,
      account: widget.account,
      toLocal: widget.toLocal ?? deviceLocalTime,
      child: TourScope(tour: _tour, child: _app()),
    );
  }

  Widget _app() => MaterialApp(
        title: GameConfig.gameName,
        theme: buildAppTheme(),
        locale: widget.locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: AppShell(),
        builder: (_, child) =>
            AccountNotices(watcher: _screenWatcher, child: child!),
        navigatorObservers: [
          _screenWatcher,
          _marketResetWindow,
          _tour.observer,
          _guestWarning,
          _lessonOffers,
          _awayWindow,
          _levelUpWindow,
        ],
        onGenerateRoute: (settings) {
          final id = settings.arguments;
          if (id is! String) return null;
          final screen = switch (settings.name) {
            StockScreen.routeName => StockScreen(companyId: id),
            FundScreen.routeName => FundScreen(fundId: id),
            LessonScreen.routeName => LessonScreen(id),
            _ => null,
          };
          if (screen == null) return null;
          return MaterialPageRoute<void>(
              settings: settings, builder: (_) => screen);
        },
      );
}
