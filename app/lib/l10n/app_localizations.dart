import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_tr.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('tr'),
  ];

  /// Short tagline shown under the game name on the home screen.
  ///
  /// In tr, this message translates to:
  /// **'Kurgusal borsada oynayarak öğren'**
  String get appTagline;

  /// No description provided for @officeLevelChip.
  ///
  /// In tr, this message translates to:
  /// **'Seviye 1 · Stajyer · Ev masası'**
  String get officeLevelChip;

  /// No description provided for @officeMonitorLabel.
  ///
  /// In tr, this message translates to:
  /// **'Monitör'**
  String get officeMonitorLabel;

  /// No description provided for @tabOffice.
  ///
  /// In tr, this message translates to:
  /// **'Ofis'**
  String get tabOffice;

  /// No description provided for @tabLearn.
  ///
  /// In tr, this message translates to:
  /// **'Eğitim'**
  String get tabLearn;

  /// No description provided for @tabProfile.
  ///
  /// In tr, this message translates to:
  /// **'Profil'**
  String get tabProfile;

  /// No description provided for @learnComingSoon.
  ///
  /// In tr, this message translates to:
  /// **'Dersler yakında'**
  String get learnComingSoon;

  /// No description provided for @profileTitle.
  ///
  /// In tr, this message translates to:
  /// **'Profil'**
  String get profileTitle;

  /// No description provided for @monitorBack.
  ///
  /// In tr, this message translates to:
  /// **'← Ofis'**
  String get monitorBack;

  /// No description provided for @monitorCash.
  ///
  /// In tr, this message translates to:
  /// **'Nakit'**
  String get monitorCash;

  /// No description provided for @monitorTabMarket.
  ///
  /// In tr, this message translates to:
  /// **'Piyasa'**
  String get monitorTabMarket;

  /// No description provided for @monitorTabNews.
  ///
  /// In tr, this message translates to:
  /// **'Haber'**
  String get monitorTabNews;

  /// No description provided for @monitorTabPortfolio.
  ///
  /// In tr, this message translates to:
  /// **'Portföy'**
  String get monitorTabPortfolio;

  /// No description provided for @marketLoadingTitle.
  ///
  /// In tr, this message translates to:
  /// **'Piyasa yükleniyor…'**
  String get marketLoadingTitle;

  /// No description provided for @marketLoadingHint.
  ///
  /// In tr, this message translates to:
  /// **'İlk açılışta yaklaşık 1 MB veri indirilir.'**
  String get marketLoadingHint;

  /// No description provided for @offlineTitle.
  ///
  /// In tr, this message translates to:
  /// **'İnternet bağlantısı yok'**
  String get offlineTitle;

  /// No description provided for @offlineBody.
  ///
  /// In tr, this message translates to:
  /// **'Piyasa verisi henüz indirilemedi. Bağlantını kontrol edip tekrar dene.'**
  String get offlineBody;

  /// No description provided for @offlineRetry.
  ///
  /// In tr, this message translates to:
  /// **'Tekrar dene'**
  String get offlineRetry;

  /// No description provided for @staleBanner.
  ///
  /// In tr, this message translates to:
  /// **'⚠ Veri güncel değil · son güncelleme {time}'**
  String staleBanner(String time);

  /// No description provided for @newsComingSoon.
  ///
  /// In tr, this message translates to:
  /// **'Haberler yakında'**
  String get newsComingSoon;

  /// No description provided for @portfolioTotalValue.
  ///
  /// In tr, this message translates to:
  /// **'Toplam değer'**
  String get portfolioTotalValue;

  /// No description provided for @portfolioEmpty.
  ///
  /// In tr, this message translates to:
  /// **'Henüz hissen yok. Piyasa sekmesinden bir hisseye bakabilirsin.'**
  String get portfolioEmpty;

  /// No description provided for @changeUp.
  ///
  /// In tr, this message translates to:
  /// **'yükseliş {percent}'**
  String changeUp(String percent);

  /// No description provided for @changeDown.
  ///
  /// In tr, this message translates to:
  /// **'düşüş {percent}'**
  String changeDown(String percent);

  /// No description provided for @changeFlat.
  ///
  /// In tr, this message translates to:
  /// **'değişim yok'**
  String get changeFlat;

  /// No description provided for @changeUnavailable.
  ///
  /// In tr, this message translates to:
  /// **'değişim bilinmiyor'**
  String get changeUnavailable;

  /// No description provided for @priceUnavailable.
  ///
  /// In tr, this message translates to:
  /// **'fiyat yok'**
  String get priceUnavailable;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'tr'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'tr':
      return AppLocalizationsTr();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
