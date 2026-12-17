// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTagline => 'Learn by playing a fictional stock market';

  @override
  String get officeLevelChip => 'Level 1 · Intern · Home desk';

  @override
  String get officeMonitorLabel => 'Monitor';

  @override
  String get tabOffice => 'Office';

  @override
  String get tabLearn => 'Learn';

  @override
  String get tabProfile => 'Profile';

  @override
  String get learnComingSoon => 'Lessons coming soon';

  @override
  String get profileTitle => 'Profile';

  @override
  String get monitorBack => '← Office';

  @override
  String get monitorCash => 'Cash';

  @override
  String get monitorTabMarket => 'Market';

  @override
  String get monitorTabNews => 'News';

  @override
  String get monitorTabPortfolio => 'Portfolio';

  @override
  String get marketLoadingTitle => 'Loading the market…';

  @override
  String get marketLoadingHint =>
      'The first launch downloads about 1 MB of data.';

  @override
  String get offlineTitle => 'No internet connection';

  @override
  String get offlineBody =>
      'The market data could not be downloaded yet. Check your connection and try again.';

  @override
  String get offlineRetry => 'Try again';

  @override
  String staleBanner(String time) {
    return '⚠ Data is out of date · last update $time';
  }

  @override
  String get newsComingSoon => 'News coming soon';

  @override
  String get portfolioTotalValue => 'Total value';

  @override
  String get portfolioEmpty =>
      'You don\'t own any stocks yet. Browse the Market tab to look at one.';

  @override
  String changeUp(String percent) {
    return 'up $percent';
  }

  @override
  String changeDown(String percent) {
    return 'down $percent';
  }

  @override
  String get changeFlat => 'no change';

  @override
  String get changeUnavailable => 'change unknown';

  @override
  String get priceUnavailable => 'no price';
}
