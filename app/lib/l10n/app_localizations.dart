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
  /// **'Seviye {level} · {name} · {office}'**
  String officeLevelChip(String level, String name, String office);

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

  /// No description provided for @learnYourLevel.
  ///
  /// In tr, this message translates to:
  /// **'Seviyen'**
  String get learnYourLevel;

  /// No description provided for @learnLevelName.
  ///
  /// In tr, this message translates to:
  /// **'Seviye {level} · {name}'**
  String learnLevelName(String level, String name);

  /// No description provided for @learnNextLevel.
  ///
  /// In tr, this message translates to:
  /// **'Sonraki: {name}'**
  String learnNextLevel(String name);

  /// No description provided for @levelNameIntern.
  ///
  /// In tr, this message translates to:
  /// **'Stajyer'**
  String get levelNameIntern;

  /// No description provided for @levelNameInvestor.
  ///
  /// In tr, this message translates to:
  /// **'Yatırımcı'**
  String get levelNameInvestor;

  /// No description provided for @levelNameExpert.
  ///
  /// In tr, this message translates to:
  /// **'Uzman'**
  String get levelNameExpert;

  /// No description provided for @officeLevelUnknown.
  ///
  /// In tr, this message translates to:
  /// **'Seviye —'**
  String get officeLevelUnknown;

  /// No description provided for @officeNameHome.
  ///
  /// In tr, this message translates to:
  /// **'Ev masası'**
  String get officeNameHome;

  /// No description provided for @officeNameSmall.
  ///
  /// In tr, this message translates to:
  /// **'Küçük ofis'**
  String get officeNameSmall;

  /// No description provided for @officeNameBig.
  ///
  /// In tr, this message translates to:
  /// **'Büyük ofis'**
  String get officeNameBig;

  /// No description provided for @levelNext.
  ///
  /// In tr, this message translates to:
  /// **'Sonraki seviye: {name} · {office}'**
  String levelNext(String name, String office);

  /// No description provided for @levelTarget.
  ///
  /// In tr, this message translates to:
  /// **'Hedef değer'**
  String get levelTarget;

  /// No description provided for @levelTargetValue.
  ///
  /// In tr, this message translates to:
  /// **'{value} / {target}'**
  String levelTargetValue(String value, String target);

  /// No description provided for @levelTargetMet.
  ///
  /// In tr, this message translates to:
  /// **'Tamam: toplam değerin hedefin üstünde.'**
  String get levelTargetMet;

  /// No description provided for @levelTargetLeft.
  ///
  /// In tr, this message translates to:
  /// **'Hedefe {amount} var.'**
  String levelTargetLeft(String amount);

  /// No description provided for @levelTargetUnknown.
  ///
  /// In tr, this message translates to:
  /// **'Toplam değerin şu an hesaplanamıyor: bir fiyat eksik.'**
  String get levelTargetUnknown;

  /// No description provided for @levelDays.
  ///
  /// In tr, this message translates to:
  /// **'Art arda gün'**
  String get levelDays;

  /// No description provided for @levelDaysCount.
  ///
  /// In tr, this message translates to:
  /// **'{held}/{days} gün'**
  String levelDaysCount(String held, String days);

  /// No description provided for @levelDaysNote.
  ///
  /// In tr, this message translates to:
  /// **'Hedefin üstünde kapanan piyasa günleri. Gün, saat {time} olunca kapanır.'**
  String levelDaysNote(String time);

  /// No description provided for @levelShare.
  ///
  /// In tr, this message translates to:
  /// **'En büyük hissenin payı'**
  String get levelShare;

  /// No description provided for @levelShareMet.
  ///
  /// In tr, this message translates to:
  /// **'Tamam: en çok {limit} olabilir.'**
  String levelShareMet(String limit);

  /// No description provided for @levelShareLimit.
  ///
  /// In tr, this message translates to:
  /// **'En çok {limit} olabilir.'**
  String levelShareLimit(String limit);

  /// No description provided for @levelHeld.
  ///
  /// In tr, this message translates to:
  /// **'Tamam: {days} gün sağlandı.'**
  String levelHeld(String days);

  /// No description provided for @levelHeldForGood.
  ///
  /// In tr, this message translates to:
  /// **'Tamam: portföyün düşse de bu şart kaybolmaz.'**
  String get levelHeldForGood;

  /// No description provided for @levelLessons.
  ///
  /// In tr, this message translates to:
  /// **'{level}. seviye dersleri'**
  String levelLessons(String level);

  /// No description provided for @levelLessonsMet.
  ///
  /// In tr, this message translates to:
  /// **'Tamam: bütün dersler bitti.'**
  String get levelLessonsMet;

  /// No description provided for @levelLessonsLeft.
  ///
  /// In tr, this message translates to:
  /// **'Kalan: {titles}'**
  String levelLessonsLeft(String titles);

  /// No description provided for @levelResetNote.
  ///
  /// In tr, this message translates to:
  /// **'Bir gün hedefin altında ya da tek hissede {limit} sınırının üstünde kapanırsa gün sayısı sıfırdan başlar.'**
  String levelResetNote(String limit);

  /// No description provided for @levelToLessons.
  ///
  /// In tr, this message translates to:
  /// **'Derslere git'**
  String get levelToLessons;

  /// No description provided for @levelHighest.
  ///
  /// In tr, this message translates to:
  /// **'Şu an en yüksek seviyedesin.'**
  String get levelHighest;

  /// No description provided for @levelForGood.
  ///
  /// In tr, this message translates to:
  /// **'Seviyen kalıcıdır; portföyün düşse de değişmez.'**
  String get levelForGood;

  /// No description provided for @levelTools.
  ///
  /// In tr, this message translates to:
  /// **'Açık araçların'**
  String get levelTools;

  /// No description provided for @levelOk.
  ///
  /// In tr, this message translates to:
  /// **'Tamam'**
  String get levelOk;

  /// No description provided for @levelUpReached.
  ///
  /// In tr, this message translates to:
  /// **'{level}. seviyeye geçtin'**
  String levelUpReached(String level);

  /// No description provided for @levelUpTitle.
  ///
  /// In tr, this message translates to:
  /// **'Yeni unvanın: {name}'**
  String levelUpTitle(String name);

  /// No description provided for @levelUpTools.
  ///
  /// In tr, this message translates to:
  /// **'Açılan araçlar'**
  String get levelUpTools;

  /// No description provided for @levelUpContinue.
  ///
  /// In tr, this message translates to:
  /// **'Devam'**
  String get levelUpContinue;

  /// No description provided for @toolStopLoss.
  ///
  /// In tr, this message translates to:
  /// **'Zarar kes'**
  String get toolStopLoss;

  /// No description provided for @toolSectorFund.
  ///
  /// In tr, this message translates to:
  /// **'Sektör fonları'**
  String get toolSectorFund;

  /// No description provided for @toolCandleChart.
  ///
  /// In tr, this message translates to:
  /// **'Mum grafiği'**
  String get toolCandleChart;

  /// No description provided for @toolIndicators.
  ///
  /// In tr, this message translates to:
  /// **'Göstergeler'**
  String get toolIndicators;

  /// No description provided for @toolValuation.
  ///
  /// In tr, this message translates to:
  /// **'Değer tablosu'**
  String get toolValuation;

  /// No description provided for @lockUntil.
  ///
  /// In tr, this message translates to:
  /// **'{level}. seviyede açılır'**
  String lockUntil(String level);

  /// No description provided for @lockNote.
  ///
  /// In tr, this message translates to:
  /// **'{tool} {level}. seviyede açılır.'**
  String lockNote(String tool, String level);

  /// No description provided for @lockConditions.
  ///
  /// In tr, this message translates to:
  /// **'Şartları gör'**
  String get lockConditions;

  /// No description provided for @lockFundBuy.
  ///
  /// In tr, this message translates to:
  /// **'Sektör fonu alımı {level}. seviyede açılır.'**
  String lockFundBuy(String level);

  /// No description provided for @lockFundBuyHeld.
  ///
  /// In tr, this message translates to:
  /// **'Sektör fonu alımı {level}. seviyede açılır. Elindeki payı satabilirsin.'**
  String lockFundBuyHeld(String level);

  /// No description provided for @learnLevel.
  ///
  /// In tr, this message translates to:
  /// **'{level}. seviye'**
  String learnLevel(String level);

  /// No description provided for @learnCount.
  ///
  /// In tr, this message translates to:
  /// **'{done}/{total} ders'**
  String learnCount(String done, String total);

  /// No description provided for @learnCountUnknown.
  ///
  /// In tr, this message translates to:
  /// **'{total} ders'**
  String learnCountUnknown(String total);

  /// No description provided for @lessonDone.
  ///
  /// In tr, this message translates to:
  /// **'Tamamlandı'**
  String get lessonDone;

  /// No description provided for @lessonNext.
  ///
  /// In tr, this message translates to:
  /// **'Sıradaki ders'**
  String get lessonNext;

  /// No description provided for @lessonBroken.
  ///
  /// In tr, this message translates to:
  /// **'Ders açılamadı'**
  String get lessonBroken;

  /// No description provided for @lessonBrokenBody.
  ///
  /// In tr, this message translates to:
  /// **'Bu dersin metni okunamadı. Öbür dersleri okuyabilirsin.'**
  String get lessonBrokenBody;

  /// No description provided for @lessonNotFound.
  ///
  /// In tr, this message translates to:
  /// **'Ders bulunamadı'**
  String get lessonNotFound;

  /// No description provided for @lessonExample.
  ///
  /// In tr, this message translates to:
  /// **'Örnek'**
  String get lessonExample;

  /// No description provided for @lessonTask.
  ///
  /// In tr, this message translates to:
  /// **'Mini görev'**
  String get lessonTask;

  /// No description provided for @lessonTaskHint.
  ///
  /// In tr, this message translates to:
  /// **'Bir yanıta dokun.'**
  String get lessonTaskHint;

  /// No description provided for @lessonTaskAgain.
  ///
  /// In tr, this message translates to:
  /// **'Yeniden deneyebilirsin.'**
  String get lessonTaskAgain;

  /// No description provided for @lessonRight.
  ///
  /// In tr, this message translates to:
  /// **'Doğru.'**
  String get lessonRight;

  /// No description provided for @lessonWrong.
  ///
  /// In tr, this message translates to:
  /// **'Yanlış.'**
  String get lessonWrong;

  /// No description provided for @lessonCompleted.
  ///
  /// In tr, this message translates to:
  /// **'Ders tamamlandı · {level}. seviyede {count}'**
  String lessonCompleted(String level, String count);

  /// No description provided for @lessonRealLife.
  ///
  /// In tr, this message translates to:
  /// **'Unutma: gerçek hayatta'**
  String get lessonRealLife;

  /// No description provided for @lessonNotSavedNoAccount.
  ///
  /// In tr, this message translates to:
  /// **'Ders tamamlandı olarak kaydedilemedi: hesabın henüz açılmadı. İnternet bağlantını kontrol edip tekrar dene.'**
  String get lessonNotSavedNoAccount;

  /// No description provided for @lessonNotSavedStorage.
  ///
  /// In tr, this message translates to:
  /// **'Ders tamamlandı olarak kaydedilemedi. Telefonunda yer açıp tekrar dene.'**
  String get lessonNotSavedStorage;

  /// No description provided for @lessonNotSavedOutdated.
  ///
  /// In tr, this message translates to:
  /// **'Ders tamamlandı olarak kaydedilemedi: hesap kaydın uygulamanın daha yeni bir sürümüne ait. Uygulamayı güncelle.'**
  String get lessonNotSavedOutdated;

  /// No description provided for @lessonNotSavedDamaged.
  ///
  /// In tr, this message translates to:
  /// **'Ders tamamlandı olarak kaydedilemedi: hesap kaydın bozulmuş.'**
  String get lessonNotSavedDamaged;

  /// No description provided for @lessonPopupOpen.
  ///
  /// In tr, this message translates to:
  /// **'Dersi aç'**
  String get lessonPopupOpen;

  /// No description provided for @lessonPopupLater.
  ///
  /// In tr, this message translates to:
  /// **'Şimdi değil'**
  String get lessonPopupLater;

  /// No description provided for @candleUp.
  ///
  /// In tr, this message translates to:
  /// **'yükseliş'**
  String get candleUp;

  /// No description provided for @candleDown.
  ///
  /// In tr, this message translates to:
  /// **'düşüş'**
  String get candleDown;

  /// No description provided for @candleFlat.
  ///
  /// In tr, this message translates to:
  /// **'değişmedi'**
  String get candleFlat;

  /// No description provided for @candleOpen.
  ///
  /// In tr, this message translates to:
  /// **'Açılış {price}'**
  String candleOpen(String price);

  /// No description provided for @candleHigh.
  ///
  /// In tr, this message translates to:
  /// **'En yüksek {price}'**
  String candleHigh(String price);

  /// No description provided for @candleLow.
  ///
  /// In tr, this message translates to:
  /// **'En düşük {price}'**
  String candleLow(String price);

  /// No description provided for @candleClose.
  ///
  /// In tr, this message translates to:
  /// **'Kapanış {price}'**
  String candleClose(String price);

  /// No description provided for @lessonCandleSemantics.
  ///
  /// In tr, this message translates to:
  /// **'Örnek mum, {direction}: açılış {open}, en yüksek {high}, en düşük {low}, kapanış {close}'**
  String lessonCandleSemantics(
    String direction,
    String open,
    String high,
    String low,
    String close,
  );

  /// No description provided for @lessonChartSemantics.
  ///
  /// In tr, this message translates to:
  /// **'Örnek grafik, {count} mum.'**
  String lessonChartSemantics(String count);

  /// No description provided for @lessonChartCandle.
  ///
  /// In tr, this message translates to:
  /// **'{number}. mum {direction}, kapanış {close}.'**
  String lessonChartCandle(String number, String direction, String close);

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

  /// No description provided for @moneyTl.
  ///
  /// In tr, this message translates to:
  /// **'₺{amount}'**
  String moneyTl(String amount);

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

  /// No description provided for @newsKindFundamental.
  ///
  /// In tr, this message translates to:
  /// **'Açıklama'**
  String get newsKindFundamental;

  /// No description provided for @newsKindMajor.
  ///
  /// In tr, this message translates to:
  /// **'Büyük haber'**
  String get newsKindMajor;

  /// No description provided for @newsKindLongTerm.
  ///
  /// In tr, this message translates to:
  /// **'Uzun vadeli'**
  String get newsKindLongTerm;

  /// No description provided for @newsKindRumor.
  ///
  /// In tr, this message translates to:
  /// **'Söylenti'**
  String get newsKindRumor;

  /// No description provided for @newsKindRumorConfirmed.
  ///
  /// In tr, this message translates to:
  /// **'Doğrulandı'**
  String get newsKindRumorConfirmed;

  /// No description provided for @newsKindRumorDenied.
  ///
  /// In tr, this message translates to:
  /// **'Yalanlandı'**
  String get newsKindRumorDenied;

  /// No description provided for @newsKindSector.
  ///
  /// In tr, this message translates to:
  /// **'Sektör'**
  String get newsKindSector;

  /// No description provided for @newsKindEarnings.
  ///
  /// In tr, this message translates to:
  /// **'Bilanço'**
  String get newsKindEarnings;

  /// No description provided for @newsKindDividend.
  ///
  /// In tr, this message translates to:
  /// **'Temettü'**
  String get newsKindDividend;

  /// No description provided for @newsKindUnknown.
  ///
  /// In tr, this message translates to:
  /// **'Haber'**
  String get newsKindUnknown;

  /// No description provided for @newsNew.
  ///
  /// In tr, this message translates to:
  /// **'Yeni'**
  String get newsNew;

  /// No description provided for @newsToday.
  ///
  /// In tr, this message translates to:
  /// **'Bugün'**
  String get newsToday;

  /// No description provided for @newsYesterday.
  ///
  /// In tr, this message translates to:
  /// **'Dün'**
  String get newsYesterday;

  /// No description provided for @newsTimeToday.
  ///
  /// In tr, this message translates to:
  /// **'bugün {time}'**
  String newsTimeToday(String time);

  /// No description provided for @newsTimeYesterday.
  ///
  /// In tr, this message translates to:
  /// **'dün {time}'**
  String newsTimeYesterday(String time);

  /// No description provided for @newsFirstRumor.
  ///
  /// In tr, this message translates to:
  /// **'İlk söylenti · {time}'**
  String newsFirstRumor(String time);

  /// No description provided for @newsLaterConfirmed.
  ///
  /// In tr, this message translates to:
  /// **'Sonradan doğrulandı'**
  String get newsLaterConfirmed;

  /// No description provided for @newsLaterDenied.
  ///
  /// In tr, this message translates to:
  /// **'Sonradan yalanlandı'**
  String get newsLaterDenied;

  /// No description provided for @newsListEnd.
  ///
  /// In tr, this message translates to:
  /// **'7 günden eski haberler gösterilmez; uzun vadeli haberler 21 gün kalır.'**
  String get newsListEnd;

  /// No description provided for @newsEmptyTitle.
  ///
  /// In tr, this message translates to:
  /// **'Şu an haber yok'**
  String get newsEmptyTitle;

  /// No description provided for @newsEmptyBody.
  ///
  /// In tr, this message translates to:
  /// **'Şirket ve sektör haberleri çıkınca burada görünür.'**
  String get newsEmptyBody;

  /// No description provided for @newsOfCompany.
  ///
  /// In tr, this message translates to:
  /// **'{company} · Haber'**
  String newsOfCompany(String company);

  /// No description provided for @newsUnreadSemantics.
  ///
  /// In tr, this message translates to:
  /// **'Haber, okunmamış haber var'**
  String get newsUnreadSemantics;

  /// No description provided for @newsMillionsTl.
  ///
  /// In tr, this message translates to:
  /// **'{amount} milyon TL'**
  String newsMillionsTl(String amount);

  /// No description provided for @newsEarnings.
  ///
  /// In tr, this message translates to:
  /// **'{company} bilançosunu açıkladı: haftalık net kâr {amount}.'**
  String newsEarnings(String company, String amount);

  /// No description provided for @newsEarningsCompared.
  ///
  /// In tr, this message translates to:
  /// **'{company} bilançosunu açıkladı: haftalık net kâr {amount}, geçen haftaya göre {change}.'**
  String newsEarningsCompared(String company, String amount, String change);

  /// No description provided for @newsEarningsLoss.
  ///
  /// In tr, this message translates to:
  /// **'{company} bilançosunu açıkladı: haftalık net zarar {amount}.'**
  String newsEarningsLoss(String company, String amount);

  /// No description provided for @newsDividend.
  ///
  /// In tr, this message translates to:
  /// **'{company} hisse başına {amount} temettü dağıtacak. Hak kazanmak için hisseyi {time} öncesinde almış olmak gerekir.'**
  String newsDividend(String company, String amount, String time);

  /// No description provided for @newsDividendPast.
  ///
  /// In tr, this message translates to:
  /// **'{company} hisse başına {amount} temettü dağıttı. {time} öncesinde hissesi olanlar hak kazandı.'**
  String newsDividendPast(String company, String amount, String time);

  /// No description provided for @newsUnknownCompany.
  ///
  /// In tr, this message translates to:
  /// **'{company} hakkında yeni bir haber var.'**
  String newsUnknownCompany(String company);

  /// No description provided for @newsUnknownSector.
  ///
  /// In tr, this message translates to:
  /// **'{sector} sektörü hakkında yeni bir haber var.'**
  String newsUnknownSector(String sector);

  /// No description provided for @newsUnknown.
  ///
  /// In tr, this message translates to:
  /// **'Piyasada yeni bir haber var.'**
  String get newsUnknown;

  /// No description provided for @newsContractWin.
  ///
  /// In tr, this message translates to:
  /// **'{company} büyük bir sipariş aldı.'**
  String newsContractWin(String company);

  /// No description provided for @newsNewProduct.
  ///
  /// In tr, this message translates to:
  /// **'{company} yeni ürününü tanıttı, ilk günlerde satışlar iyi gidiyor.'**
  String newsNewProduct(String company);

  /// No description provided for @newsCostCut.
  ///
  /// In tr, this message translates to:
  /// **'{company} giderlerini azalttığını açıkladı.'**
  String newsCostCut(String company);

  /// No description provided for @newsExportDeal.
  ///
  /// In tr, this message translates to:
  /// **'{company} yurt dışına yeni bir satış anlaşması imzaladı.'**
  String newsExportDeal(String company);

  /// No description provided for @newsFactoryFire.
  ///
  /// In tr, this message translates to:
  /// **'{company} fabrikasında yangın çıktı, üretim durdu.'**
  String newsFactoryFire(String company);

  /// No description provided for @newsLawsuitLost.
  ///
  /// In tr, this message translates to:
  /// **'{company} açılan davayı kaybetti ve tazminat ödeyecek.'**
  String newsLawsuitLost(String company);

  /// No description provided for @newsRecall.
  ///
  /// In tr, this message translates to:
  /// **'{company} kusurlu ürünleri geri çağırdı.'**
  String newsRecall(String company);

  /// No description provided for @newsSupplierProblem.
  ///
  /// In tr, this message translates to:
  /// **'{company} tedarikçisiyle yaşadığı sorun yüzünden teslimatları geciktirdi.'**
  String newsSupplierProblem(String company);

  /// No description provided for @newsRumorTakeover.
  ///
  /// In tr, this message translates to:
  /// **'Kulislerde konuşuluyor: büyük bir firma {company} şirketini satın almak istiyor.'**
  String newsRumorTakeover(String company);

  /// No description provided for @newsRumorBigOrder.
  ///
  /// In tr, this message translates to:
  /// **'İddia edildi: {company} çok büyük bir sipariş almak üzere.'**
  String newsRumorBigOrder(String company);

  /// No description provided for @newsRumorNewInvention.
  ///
  /// In tr, this message translates to:
  /// **'Duyumlara göre {company} önemli bir buluş yaptı.'**
  String newsRumorNewInvention(String company);

  /// No description provided for @newsRumorRecordSales.
  ///
  /// In tr, this message translates to:
  /// **'İddiaya göre {company} rekor satış yaptı.'**
  String newsRumorRecordSales(String company);

  /// No description provided for @newsRumorCeoLeaving.
  ///
  /// In tr, this message translates to:
  /// **'Kulislerde konuşuluyor: {company} genel müdürü görevden ayrılıyor.'**
  String newsRumorCeoLeaving(String company);

  /// No description provided for @newsRumorDebtTrouble.
  ///
  /// In tr, this message translates to:
  /// **'İddia edildi: {company} borçlarını ödemekte zorlanıyor.'**
  String newsRumorDebtTrouble(String company);

  /// No description provided for @newsRumorFactoryStop.
  ///
  /// In tr, this message translates to:
  /// **'Duyumlara göre {company} bir fabrikasını kapatmayı düşünüyor.'**
  String newsRumorFactoryStop(String company);

  /// No description provided for @newsRumorLostClient.
  ///
  /// In tr, this message translates to:
  /// **'İddiaya göre {company} en büyük müşterisini kaybetti.'**
  String newsRumorLostClient(String company);

  /// No description provided for @newsSectorBoom.
  ///
  /// In tr, this message translates to:
  /// **'{sector} sektöründe talep arttı, şirketler memnun.'**
  String newsSectorBoom(String sector);

  /// No description provided for @newsSectorSupport.
  ///
  /// In tr, this message translates to:
  /// **'{sector} sektörüne yeni destekler geldi.'**
  String newsSectorSupport(String sector);

  /// No description provided for @newsSectorSlump.
  ///
  /// In tr, this message translates to:
  /// **'{sector} sektöründe satışlar yavaşladı.'**
  String newsSectorSlump(String sector);

  /// No description provided for @newsSectorRule.
  ///
  /// In tr, this message translates to:
  /// **'{sector} sektörü için yeni kurallar geldi, maliyetler artacak.'**
  String newsSectorRule(String sector);

  /// No description provided for @newsAccountingScandal.
  ///
  /// In tr, this message translates to:
  /// **'{company} hesaplarında büyük bir usulsüzlük ortaya çıktı.'**
  String newsAccountingScandal(String company);

  /// No description provided for @newsLicenseRevoked.
  ///
  /// In tr, this message translates to:
  /// **'{company} ana ürününün satış iznini kaybetti.'**
  String newsLicenseRevoked(String company);

  /// No description provided for @newsMergerOffer.
  ///
  /// In tr, this message translates to:
  /// **'{company} için resmi satın alma teklifi geldi.'**
  String newsMergerOffer(String company);

  /// No description provided for @newsBreakthrough.
  ///
  /// In tr, this message translates to:
  /// **'{company} sektörü değiştirecek bir buluşu resmen duyurdu.'**
  String newsBreakthrough(String company);

  /// No description provided for @newsNewFactory.
  ///
  /// In tr, this message translates to:
  /// **'{company} yeni bir fabrika kuruyor, üretim aylar içinde artacak.'**
  String newsNewFactory(String company);

  /// No description provided for @newsResearchProgram.
  ///
  /// In tr, this message translates to:
  /// **'{company} uzun soluklu bir araştırma programı başlattı.'**
  String newsResearchProgram(String company);

  /// No description provided for @newsStrongRival.
  ///
  /// In tr, this message translates to:
  /// **'{company} karşısında güçlü bir rakip pazara girdi.'**
  String newsStrongRival(String company);

  /// No description provided for @newsAgingProducts.
  ///
  /// In tr, this message translates to:
  /// **'{company} ürünleri eskiyor, müşteriler yavaş yavaş azalıyor.'**
  String newsAgingProducts(String company);

  /// No description provided for @newsRumorConfirmedCompany.
  ///
  /// In tr, this message translates to:
  /// **'{company} söylentiyi doğruladı.'**
  String newsRumorConfirmedCompany(String company);

  /// No description provided for @newsRumorConfirmedDocuments.
  ///
  /// In tr, this message translates to:
  /// **'{company} hakkındaki söylenti belgelerle doğrulandı.'**
  String newsRumorConfirmedDocuments(String company);

  /// No description provided for @newsRumorDeniedCompany.
  ///
  /// In tr, this message translates to:
  /// **'{company} söylentiyi yalanladı.'**
  String newsRumorDeniedCompany(String company);

  /// No description provided for @newsRumorDeniedSource.
  ///
  /// In tr, this message translates to:
  /// **'{company} hakkındaki söylentinin asılsız olduğu ortaya çıktı.'**
  String newsRumorDeniedSource(String company);

  /// No description provided for @portfolioTotalValue.
  ///
  /// In tr, this message translates to:
  /// **'Toplam değer'**
  String get portfolioTotalValue;

  /// No description provided for @portfolioEmpty.
  ///
  /// In tr, this message translates to:
  /// **'Henüz hissen yok. Piyasa\'dan bir hisse ya da fon seçip ilk alımını yap.'**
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

  /// No description provided for @stockNews.
  ///
  /// In tr, this message translates to:
  /// **'Haber'**
  String get stockNews;

  /// No description provided for @stockToday.
  ///
  /// In tr, this message translates to:
  /// **'bugün'**
  String get stockToday;

  /// No description provided for @stockPeriodDay.
  ///
  /// In tr, this message translates to:
  /// **'1G'**
  String get stockPeriodDay;

  /// No description provided for @stockPeriodWeek.
  ///
  /// In tr, this message translates to:
  /// **'1H'**
  String get stockPeriodWeek;

  /// No description provided for @stockPeriodMonth.
  ///
  /// In tr, this message translates to:
  /// **'1A'**
  String get stockPeriodMonth;

  /// No description provided for @stockPeriodAll.
  ///
  /// In tr, this message translates to:
  /// **'Tümü'**
  String get stockPeriodAll;

  /// No description provided for @stockBuy.
  ///
  /// In tr, this message translates to:
  /// **'AL'**
  String get stockBuy;

  /// No description provided for @stockSell.
  ///
  /// In tr, this message translates to:
  /// **'SAT'**
  String get stockSell;

  /// No description provided for @stockBuySemantics.
  ///
  /// In tr, this message translates to:
  /// **'Al'**
  String get stockBuySemantics;

  /// No description provided for @stockSellSemantics.
  ///
  /// In tr, this message translates to:
  /// **'Sat'**
  String get stockSellSemantics;

  /// No description provided for @stockSellNone.
  ///
  /// In tr, this message translates to:
  /// **'Elinde bu hisseden yok.'**
  String get stockSellNone;

  /// No description provided for @tradeBuyTitle.
  ///
  /// In tr, this message translates to:
  /// **'{company} al'**
  String tradeBuyTitle(String company);

  /// No description provided for @tradeSellTitle.
  ///
  /// In tr, this message translates to:
  /// **'{company} sat'**
  String tradeSellTitle(String company);

  /// No description provided for @tradePriceHeld.
  ///
  /// In tr, this message translates to:
  /// **'Fiyat {price} · Elinde {qty} adet'**
  String tradePriceHeld(String price, String qty);

  /// No description provided for @tradeQty.
  ///
  /// In tr, this message translates to:
  /// **'Adet'**
  String get tradeQty;

  /// No description provided for @tradeQtyLess.
  ///
  /// In tr, this message translates to:
  /// **'Adedi azalt'**
  String get tradeQtyLess;

  /// No description provided for @tradeQtyMore.
  ///
  /// In tr, this message translates to:
  /// **'Adedi artır'**
  String get tradeQtyMore;

  /// No description provided for @tradeQtyLessHint.
  ///
  /// In tr, this message translates to:
  /// **'10 azalt'**
  String get tradeQtyLessHint;

  /// No description provided for @tradeQtyMoreHint.
  ///
  /// In tr, this message translates to:
  /// **'10 artır'**
  String get tradeQtyMoreHint;

  /// No description provided for @tradeMax.
  ///
  /// In tr, this message translates to:
  /// **'En çok'**
  String get tradeMax;

  /// No description provided for @tradeMaxSemantics.
  ///
  /// In tr, this message translates to:
  /// **'En çok, {qty} adet'**
  String tradeMaxSemantics(String qty);

  /// No description provided for @tradeAll.
  ///
  /// In tr, this message translates to:
  /// **'Tümü'**
  String get tradeAll;

  /// No description provided for @tradeAllSemantics.
  ///
  /// In tr, this message translates to:
  /// **'Tümü, {qty} adet'**
  String tradeAllSemantics(String qty);

  /// No description provided for @tradeGross.
  ///
  /// In tr, this message translates to:
  /// **'Tutar'**
  String get tradeGross;

  /// No description provided for @tradeCommission.
  ///
  /// In tr, this message translates to:
  /// **'Komisyon (binde 1)'**
  String get tradeCommission;

  /// No description provided for @tradeTotal.
  ///
  /// In tr, this message translates to:
  /// **'Toplam'**
  String get tradeTotal;

  /// No description provided for @tradeProceeds.
  ///
  /// In tr, this message translates to:
  /// **'Eline geçecek'**
  String get tradeProceeds;

  /// No description provided for @tradeCashAfter.
  ///
  /// In tr, this message translates to:
  /// **'İşlem sonrası nakit'**
  String get tradeCashAfter;

  /// No description provided for @tradeReserved.
  ///
  /// In tr, this message translates to:
  /// **'Fon emrine ayrılan nakit'**
  String get tradeReserved;

  /// No description provided for @tradeAvailableAfter.
  ///
  /// In tr, this message translates to:
  /// **'İşlem sonrası kullanılabilir nakit'**
  String get tradeAvailableAfter;

  /// No description provided for @tradeShare.
  ///
  /// In tr, this message translates to:
  /// **'Portföydeki payı'**
  String get tradeShare;

  /// No description provided for @tradeBought.
  ///
  /// In tr, this message translates to:
  /// **'{qty} adet alındı · fiyat {price} · toplam {total}'**
  String tradeBought(String qty, String price, String total);

  /// No description provided for @tradeSold.
  ///
  /// In tr, this message translates to:
  /// **'{qty} adet satıldı · fiyat {price} · eline geçen {total}'**
  String tradeSold(String qty, String price, String total);

  /// No description provided for @tradeNotDone.
  ///
  /// In tr, this message translates to:
  /// **'İşlem yapılmadı. {reason}'**
  String tradeNotDone(String reason);

  /// No description provided for @concentrationTitle.
  ///
  /// In tr, this message translates to:
  /// **'Emin misin?'**
  String get concentrationTitle;

  /// No description provided for @concentrationBody.
  ///
  /// In tr, this message translates to:
  /// **'{qty} adet alırsan portföyünün {share} kadarı tek hissede olacak: {company}.'**
  String concentrationBody(String qty, String share, String company);

  /// No description provided for @concentrationNote.
  ///
  /// In tr, this message translates to:
  /// **'Bu hisse düşerse portföyünün yarısından fazlası birlikte düşer.'**
  String get concentrationNote;

  /// No description provided for @concentrationCancel.
  ///
  /// In tr, this message translates to:
  /// **'Vazgeç'**
  String get concentrationCancel;

  /// No description provided for @concentrationConfirm.
  ///
  /// In tr, this message translates to:
  /// **'Yine de al'**
  String get concentrationConfirm;

  /// No description provided for @blockLoading.
  ///
  /// In tr, this message translates to:
  /// **'Piyasa ve hesabın hazırlanıyor. Birkaç saniye bekle.'**
  String get blockLoading;

  /// No description provided for @blockClockUnsynced.
  ///
  /// In tr, this message translates to:
  /// **'Doğru saat henüz alınamadı. İnternete bağlanınca işlem açılır.'**
  String get blockClockUnsynced;

  /// No description provided for @blockStorage.
  ///
  /// In tr, this message translates to:
  /// **'Hesap kaydına ulaşılamıyor. Kaydın silinmedi. Telefonunda yer aç, sonra tekrar dene.'**
  String get blockStorage;

  /// No description provided for @blockLedgerDamaged.
  ///
  /// In tr, this message translates to:
  /// **'Hesap kaydın bozulmuş, açılamıyor. Telefonunda yer açmak bunu düzeltmez.'**
  String get blockLedgerDamaged;

  /// No description provided for @startOver.
  ///
  /// In tr, this message translates to:
  /// **'Yeniden başla'**
  String get startOver;

  /// No description provided for @startOverTitle.
  ///
  /// In tr, this message translates to:
  /// **'Baştan başlansın mı?'**
  String get startOverTitle;

  /// No description provided for @startOverBody.
  ///
  /// In tr, this message translates to:
  /// **'{cash} TL ile baştan başlarsın. Eski kayıt telefonunda saklanır, ama oyunda açılmaz.'**
  String startOverBody(String cash);

  /// No description provided for @startOverCancel.
  ///
  /// In tr, this message translates to:
  /// **'Vazgeç'**
  String get startOverCancel;

  /// No description provided for @startOverFailed.
  ///
  /// In tr, this message translates to:
  /// **'Yeniden başlanamadı. Eski kaydın yerinde duruyor. Telefonunda yer azsa biraz yer aç, sonra tekrar dene.'**
  String get startOverFailed;

  /// No description provided for @startOverKept.
  ///
  /// In tr, this message translates to:
  /// **'Hesap kaydın sağlam, kaldığın yerden devam edebilirsin.'**
  String get startOverKept;

  /// No description provided for @blockMarketReset.
  ///
  /// In tr, this message translates to:
  /// **'Piyasa yeniden başladı. Yeni piyasada başlayınca işlem açılır.'**
  String get blockMarketReset;

  /// No description provided for @marketResetTitle.
  ///
  /// In tr, this message translates to:
  /// **'Yeni piyasa'**
  String get marketResetTitle;

  /// No description provided for @marketResetBody.
  ///
  /// In tr, this message translates to:
  /// **'Piyasa yeniden başladı. Yeni piyasada {cash} TL ile başlıyorsun. Unvanın ve derslerin duruyor.'**
  String marketResetBody(String cash);

  /// No description provided for @marketResetStart.
  ///
  /// In tr, this message translates to:
  /// **'Başla'**
  String get marketResetStart;

  /// No description provided for @marketResetFailed.
  ///
  /// In tr, this message translates to:
  /// **'Yeni piyasada başlanamadı. Eski kaydın yerinde duruyor. Telefonunda yer azsa biraz yer aç, sonra tekrar dene.'**
  String get marketResetFailed;

  /// No description provided for @tourOffice.
  ///
  /// In tr, this message translates to:
  /// **'Monitöre dokun: borsa orada.'**
  String get tourOffice;

  /// No description provided for @tourMarket.
  ///
  /// In tr, this message translates to:
  /// **'İstediğin hisseyi seç. Bu bir öneri değildir.'**
  String get tourMarket;

  /// No description provided for @tourStock.
  ///
  /// In tr, this message translates to:
  /// **'Bu hisseden almak için AL\'a dokun.'**
  String get tourStock;

  /// No description provided for @tourBuy.
  ///
  /// In tr, this message translates to:
  /// **'Adet 1 hazır, istersen değiştir. Onaylamak için AL\'a dokun.'**
  String get tourBuy;

  /// No description provided for @tourDone.
  ///
  /// In tr, this message translates to:
  /// **'İlk hisseni aldın. Değeri Portföy\'de.'**
  String get tourDone;

  /// No description provided for @tourSkip.
  ///
  /// In tr, this message translates to:
  /// **'Turu geç'**
  String get tourSkip;

  /// No description provided for @tourOk.
  ///
  /// In tr, this message translates to:
  /// **'Tamam'**
  String get tourOk;

  /// No description provided for @guestTitle.
  ///
  /// In tr, this message translates to:
  /// **'İlerlemen bu telefonda'**
  String get guestTitle;

  /// No description provided for @guestNote.
  ///
  /// In tr, this message translates to:
  /// **'İlerlemen yalnız bu telefonda durur. Uygulamayı silersen ya da telefon değiştirirsen kaybolur.'**
  String get guestNote;

  /// No description provided for @guestOk.
  ///
  /// In tr, this message translates to:
  /// **'Anladım'**
  String get guestOk;

  /// No description provided for @awayTitle.
  ///
  /// In tr, this message translates to:
  /// **'Sen yokken'**
  String get awayTitle;

  /// No description provided for @awayHours.
  ///
  /// In tr, this message translates to:
  /// **'{hours} saattir yoktun'**
  String awayHours(String hours);

  /// No description provided for @awayDays.
  ///
  /// In tr, this message translates to:
  /// **'{days} gündür yoktun'**
  String awayDays(String days);

  /// No description provided for @awaySince.
  ///
  /// In tr, this message translates to:
  /// **'Son girişinden bu yana'**
  String get awaySince;

  /// No description provided for @awayValue.
  ///
  /// In tr, this message translates to:
  /// **'Portföyünün değeri'**
  String get awayValue;

  /// No description provided for @awayRose.
  ///
  /// In tr, this message translates to:
  /// **'{amount} arttı'**
  String awayRose(String amount);

  /// No description provided for @awayFell.
  ///
  /// In tr, this message translates to:
  /// **'{amount} azaldı'**
  String awayFell(String amount);

  /// No description provided for @awayUnchanged.
  ///
  /// In tr, this message translates to:
  /// **'değişmedi'**
  String get awayUnchanged;

  /// No description provided for @awayNewLevel.
  ///
  /// In tr, this message translates to:
  /// **'Yeni unvan: {name}'**
  String awayNewLevel(String name);

  /// No description provided for @awayEvents.
  ///
  /// In tr, this message translates to:
  /// **'Hesabında olanlar'**
  String get awayEvents;

  /// No description provided for @awayNoEvents.
  ///
  /// In tr, this message translates to:
  /// **'Emirlerinde ve temettüde hareket olmadı'**
  String get awayNoEvents;

  /// No description provided for @awayMore.
  ///
  /// In tr, this message translates to:
  /// **'ve {count} hareket daha'**
  String awayMore(String count);

  /// No description provided for @awayOldSales.
  ///
  /// In tr, this message translates to:
  /// **'Eski satışların fiyatı yaklaşıktır.'**
  String get awayOldSales;

  /// No description provided for @awayNews.
  ///
  /// In tr, this message translates to:
  /// **'Şirketlerinden haberler'**
  String get awayNews;

  /// No description provided for @awayOldNews.
  ///
  /// In tr, this message translates to:
  /// **'7 günden eski haberlerin çoğu listede yok.'**
  String get awayOldNews;

  /// No description provided for @awayOpenPortfolio.
  ///
  /// In tr, this message translates to:
  /// **'Portföyü aç'**
  String get awayOpenPortfolio;

  /// No description provided for @awayOk.
  ///
  /// In tr, this message translates to:
  /// **'Tamam'**
  String get awayOk;

  /// No description provided for @eventsMany.
  ///
  /// In tr, this message translates to:
  /// **'Hesabında {count} hareket oldu'**
  String eventsMany(String count);

  /// No description provided for @eventStopSold.
  ///
  /// In tr, this message translates to:
  /// **'Zarar kes çalıştı: {qty} adet {company}, {price} fiyattan satıldı. Hesabına {amount} geçti.'**
  String eventStopSold(String qty, String company, String price, String amount);

  /// No description provided for @eventStopVoided.
  ///
  /// In tr, this message translates to:
  /// **'Zarar kes emrin kapandı: elinde bu hisse kalmamıştı.'**
  String get eventStopVoided;

  /// No description provided for @eventDividend.
  ///
  /// In tr, this message translates to:
  /// **'{company} {qty} adet için {amount} temettü ödedi.'**
  String eventDividend(String company, String qty, String amount);

  /// No description provided for @eventFundFilled.
  ///
  /// In tr, this message translates to:
  /// **'Fon emrin gerçekleşti: {units} pay {fund}.'**
  String eventFundFilled(String units, String fund);

  /// No description provided for @eventFundBuyVoided.
  ///
  /// In tr, this message translates to:
  /// **'Fon emrin gerçekleşmedi, ayrılan para serbest.'**
  String get eventFundBuyVoided;

  /// No description provided for @eventFundSaleVoided.
  ///
  /// In tr, this message translates to:
  /// **'Fon emrin gerçekleşmedi, ayrılan paylar serbest.'**
  String get eventFundSaleVoided;

  /// No description provided for @blockAppOutdated.
  ///
  /// In tr, this message translates to:
  /// **'Hesap kaydın uygulamanın daha yeni bir sürümüne ait. İşlem yapmak için uygulamayı güncelle.'**
  String get blockAppOutdated;

  /// No description provided for @blockClockBehind.
  ///
  /// In tr, this message translates to:
  /// **'Saat düzeltildi ve son işlemlerinin gerisinde kaldı. İşlem, saat yetişince kendiliğinden açılır.'**
  String get blockClockBehind;

  /// No description provided for @blockDataEnded.
  ///
  /// In tr, this message translates to:
  /// **'İndirilen piyasa verisi bitti. İnternete bağlanınca işlem yeniden açılır.'**
  String get blockDataEnded;

  /// No description provided for @blockPricesMissing.
  ///
  /// In tr, this message translates to:
  /// **'Zarar kes emri olan bir hissenin fiyatları eksik. İnternete bağlan; fiyatlar gelince işlem açılır.'**
  String get blockPricesMissing;

  /// No description provided for @errorInsufficientCash.
  ///
  /// In tr, this message translates to:
  /// **'Kullanılabilir nakdin yetmiyor. Daha az adet ya da tutar seç.'**
  String get errorInsufficientCash;

  /// No description provided for @errorInsufficientQty.
  ///
  /// In tr, this message translates to:
  /// **'Elinde bu kadar yok. Daha az adet seç.'**
  String get errorInsufficientQty;

  /// No description provided for @errorInvalidQty.
  ///
  /// In tr, this message translates to:
  /// **'Sıfırdan büyük bir sayı yaz.'**
  String get errorInvalidQty;

  /// No description provided for @errorAmountTooSmall.
  ///
  /// In tr, this message translates to:
  /// **'Bu tutar çok küçük. Daha büyük bir tutar yaz.'**
  String get errorAmountTooSmall;

  /// No description provided for @errorNoPrice.
  ///
  /// In tr, this message translates to:
  /// **'Şu an fiyat yok. Biraz sonra tekrar dene.'**
  String get errorNoPrice;

  /// No description provided for @errorEventsPending.
  ///
  /// In tr, this message translates to:
  /// **'Piyasa hareketleri hesabına işleniyor. Birkaç saniye sonra tekrar dene.'**
  String get errorEventsPending;

  /// No description provided for @errorClockBehind.
  ///
  /// In tr, this message translates to:
  /// **'Saat düzeltiliyor. Birkaç saniye sonra tekrar dene.'**
  String get errorClockBehind;

  /// No description provided for @errorTriggerNotBelowPrice.
  ///
  /// In tr, this message translates to:
  /// **'Zarar kes fiyatı şimdiki fiyattan düşük olmalı. Daha düşük bir fiyat yaz.'**
  String get errorTriggerNotBelowPrice;

  /// No description provided for @errorStopExists.
  ///
  /// In tr, this message translates to:
  /// **'Bu hissede zaten bir zarar kes emri var. Yenisi için önce onu iptal et.'**
  String get errorStopExists;

  /// No description provided for @windowClose.
  ///
  /// In tr, this message translates to:
  /// **'Pencereyi kapat'**
  String get windowClose;

  /// No description provided for @errorAlreadyClosed.
  ///
  /// In tr, this message translates to:
  /// **'Bu emir zaten kapanmış. Yapman gereken bir şey yok.'**
  String get errorAlreadyClosed;

  /// No description provided for @errorOverflow.
  ///
  /// In tr, this message translates to:
  /// **'Bu sayı çok büyük. Daha küçük bir sayı yaz.'**
  String get errorOverflow;

  /// No description provided for @errorStorage.
  ///
  /// In tr, this message translates to:
  /// **'İşlem kaydedilemedi. Telefonunda yer açıp tekrar dene.'**
  String get errorStorage;

  /// No description provided for @errorLevelLocked.
  ///
  /// In tr, this message translates to:
  /// **'Bu işlem daha yüksek bir seviyede açılır. Seviye atlamak için dersleri tamamla ve portföyünü büyüt.'**
  String get errorLevelLocked;

  /// No description provided for @marketStocks.
  ///
  /// In tr, this message translates to:
  /// **'Hisse'**
  String get marketStocks;

  /// No description provided for @marketFunds.
  ///
  /// In tr, this message translates to:
  /// **'Fon'**
  String get marketFunds;

  /// No description provided for @fundRisk.
  ///
  /// In tr, this message translates to:
  /// **'Risk {risk}/7'**
  String fundRisk(String risk);

  /// No description provided for @fundRiskSemantics.
  ///
  /// In tr, this message translates to:
  /// **'risk 7 üzerinden {risk}'**
  String fundRiskSemantics(String risk);

  /// No description provided for @fundDailyNote.
  ///
  /// In tr, this message translates to:
  /// **'Fon fiyatı günde bir kez, saat {time} olunca yenilenir.'**
  String fundDailyNote(String time);

  /// No description provided for @fundLastDay.
  ///
  /// In tr, this message translates to:
  /// **'son gün'**
  String get fundLastDay;

  /// No description provided for @fundLoading.
  ///
  /// In tr, this message translates to:
  /// **'Fon yükleniyor…'**
  String get fundLoading;

  /// No description provided for @fundNotFound.
  ///
  /// In tr, this message translates to:
  /// **'Fon bulunamadı'**
  String get fundNotFound;

  /// No description provided for @fundSellNone.
  ///
  /// In tr, this message translates to:
  /// **'Elinde bu fondan yok.'**
  String get fundSellNone;

  /// No description provided for @fundSellAllPending.
  ///
  /// In tr, this message translates to:
  /// **'Elindeki payların tamamı bekleyen satış emrinde.'**
  String get fundSellAllPending;

  /// No description provided for @fundPendingBuy.
  ///
  /// In tr, this message translates to:
  /// **'Bekleyen alış · {amount}'**
  String fundPendingBuy(String amount);

  /// No description provided for @fundPendingSell.
  ///
  /// In tr, this message translates to:
  /// **'Bekleyen satış · {units} pay'**
  String fundPendingSell(String units);

  /// No description provided for @fundPendingBuyNote.
  ///
  /// In tr, this message translates to:
  /// **'{time} fiyatıyla gerçekleşir. {reserved} ayrıldı.'**
  String fundPendingBuyNote(String time, String reserved);

  /// No description provided for @fundPendingSellNote.
  ///
  /// In tr, this message translates to:
  /// **'{time} fiyatıyla gerçekleşir. Bu paylar o zamana kadar yeniden satılamaz.'**
  String fundPendingSellNote(String time);

  /// No description provided for @fundCancelOrder.
  ///
  /// In tr, this message translates to:
  /// **'Emri iptal et'**
  String get fundCancelOrder;

  /// No description provided for @fundCancelled.
  ///
  /// In tr, this message translates to:
  /// **'Emir iptal edildi.'**
  String get fundCancelled;

  /// No description provided for @fundAlreadyFilled.
  ///
  /// In tr, this message translates to:
  /// **'Bu emir gerçekleşti, artık iptal edilemez.'**
  String get fundAlreadyFilled;

  /// No description provided for @fundPriceHeld.
  ///
  /// In tr, this message translates to:
  /// **'Son fiyat {price} · Elinde {units} pay'**
  String fundPriceHeld(String price, String units);

  /// No description provided for @fundUnits.
  ///
  /// In tr, this message translates to:
  /// **'Pay'**
  String get fundUnits;

  /// No description provided for @fundMaxSemantics.
  ///
  /// In tr, this message translates to:
  /// **'En çok, {amount}'**
  String fundMaxSemantics(String amount);

  /// No description provided for @fundSellAll.
  ///
  /// In tr, this message translates to:
  /// **'Tümünü sat'**
  String get fundSellAll;

  /// No description provided for @fundSellAllSemantics.
  ///
  /// In tr, this message translates to:
  /// **'Tümünü sat, {units} pay'**
  String fundSellAllSemantics(String units);

  /// No description provided for @fundCashToReserve.
  ///
  /// In tr, this message translates to:
  /// **'Ayrılacak nakit'**
  String get fundCashToReserve;

  /// No description provided for @fundApproxUnits.
  ///
  /// In tr, this message translates to:
  /// **'Yaklaşık pay'**
  String get fundApproxUnits;

  /// No description provided for @fundUnitsAvailable.
  ///
  /// In tr, this message translates to:
  /// **'Satılabilir pay'**
  String get fundUnitsAvailable;

  /// No description provided for @fundApproxGross.
  ///
  /// In tr, this message translates to:
  /// **'Yaklaşık tutar'**
  String get fundApproxGross;

  /// No description provided for @fundApproxProceeds.
  ///
  /// In tr, this message translates to:
  /// **'Eline yaklaşık geçecek'**
  String get fundApproxProceeds;

  /// No description provided for @fundNextPrice.
  ///
  /// In tr, this message translates to:
  /// **'Emrin bir sonraki günlük fiyatla gerçekleşir: {time}. O zamana kadar iptal edebilirsin.'**
  String fundNextPrice(String time);

  /// No description provided for @fundRoundedToAll.
  ///
  /// In tr, this message translates to:
  /// **'Kalan pay satılamayacak kadar az olurdu. Bu yüzden {units} payın tamamı satılacak.'**
  String fundRoundedToAll(String units);

  /// No description provided for @fundBuyOrder.
  ///
  /// In tr, this message translates to:
  /// **'Alış emri ver'**
  String get fundBuyOrder;

  /// No description provided for @fundSellOrder.
  ///
  /// In tr, this message translates to:
  /// **'Satış emri ver'**
  String get fundSellOrder;

  /// No description provided for @fundBuyQueued.
  ///
  /// In tr, this message translates to:
  /// **'Alış emrin bekliyor: {amount}. {time} fiyatıyla gerçekleşecek.'**
  String fundBuyQueued(String amount, String time);

  /// No description provided for @fundSellQueued.
  ///
  /// In tr, this message translates to:
  /// **'Satış emrin bekliyor: {units} pay. {time} fiyatıyla gerçekleşecek.'**
  String fundSellQueued(String units, String time);

  /// No description provided for @fundOrderFilled.
  ///
  /// In tr, this message translates to:
  /// **'Emrin gerçekleşti.'**
  String get fundOrderFilled;

  /// No description provided for @fundAmountFormat.
  ///
  /// In tr, this message translates to:
  /// **'Tutarı {example} gibi yaz; kuruş en çok 2 hanedir.'**
  String fundAmountFormat(String example);

  /// No description provided for @fundUnitsFormat.
  ///
  /// In tr, this message translates to:
  /// **'Payı {example} gibi yaz; ondalık kısım en çok 6 hanedir.'**
  String fundUnitsFormat(String example);

  /// No description provided for @fundErrorUnits.
  ///
  /// In tr, this message translates to:
  /// **'En çok {units} pay satabilirsin. Daha az pay yaz.'**
  String fundErrorUnits(String units);

  /// No description provided for @fundErrorSaleTooSmall.
  ///
  /// In tr, this message translates to:
  /// **'Bu kadar az pay satılamaz. Daha çok pay yaz.'**
  String get fundErrorSaleTooSmall;

  /// No description provided for @fundErrorAllTooSmall.
  ///
  /// In tr, this message translates to:
  /// **'Satabileceğin {units} pay, şimdiki fiyattan satılamayacak kadar az.'**
  String fundErrorAllTooSmall(String units);

  /// No description provided for @fundErrorNoPrice.
  ///
  /// In tr, this message translates to:
  /// **'Bu fonun şu an fiyatı yok. Sonraki fiyat: {time}. Emrini ondan sonra verebilirsin.'**
  String fundErrorNoPrice(String time);

  /// No description provided for @monitorCaption.
  ///
  /// In tr, this message translates to:
  /// **'Portföy {change} · Nakit'**
  String monitorCaption(String change);

  /// No description provided for @monitorSummarySemantics.
  ///
  /// In tr, this message translates to:
  /// **'Portföy başlangıçtan beri {change}, nakit {cash}'**
  String monitorSummarySemantics(String change, String cash);

  /// No description provided for @portfolioSinceStart.
  ///
  /// In tr, this message translates to:
  /// **'başlangıçtan beri'**
  String get portfolioSinceStart;

  /// No description provided for @portfolioCash.
  ///
  /// In tr, this message translates to:
  /// **'Nakit {amount}'**
  String portfolioCash(String amount);

  /// No description provided for @portfolioReserved.
  ///
  /// In tr, this message translates to:
  /// **'{amount} fon emrine ayrıldı'**
  String portfolioReserved(String amount);

  /// No description provided for @portfolioAllocation.
  ///
  /// In tr, this message translates to:
  /// **'Dağılım'**
  String get portfolioAllocation;

  /// No description provided for @portfolioHoldings.
  ///
  /// In tr, this message translates to:
  /// **'Varlıkların'**
  String get portfolioHoldings;

  /// No description provided for @portfolioPending.
  ///
  /// In tr, this message translates to:
  /// **'Bekleyen fon emirleri'**
  String get portfolioPending;

  /// No description provided for @portfolioDividendNote.
  ///
  /// In tr, this message translates to:
  /// **'Temettüler nakde eklenir; hissenin kâr/zararına katılmaz.'**
  String get portfolioDividendNote;

  /// No description provided for @portfolioMovements.
  ///
  /// In tr, this message translates to:
  /// **'Son hareketler'**
  String get portfolioMovements;

  /// No description provided for @portfolioNothingHeld.
  ///
  /// In tr, this message translates to:
  /// **'Şu an elinde hisse ya da fon yok.'**
  String get portfolioNothingHeld;

  /// No description provided for @portfolioToMarket.
  ///
  /// In tr, this message translates to:
  /// **'Piyasa\'ya git'**
  String get portfolioToMarket;

  /// No description provided for @portfolioStockQty.
  ///
  /// In tr, this message translates to:
  /// **'{qty} adet · ort. {cost}'**
  String portfolioStockQty(String qty, String cost);

  /// No description provided for @portfolioFundQty.
  ///
  /// In tr, this message translates to:
  /// **'{units} pay · ort. {cost}'**
  String portfolioFundQty(String units, String cost);

  /// No description provided for @portfolioShare.
  ///
  /// In tr, this message translates to:
  /// **'Portföydeki payı {share}'**
  String portfolioShare(String share);

  /// No description provided for @portfolioStockSemantics.
  ///
  /// In tr, this message translates to:
  /// **'{name}, {qty} adet, ortalama maliyet {cost}, değeri {value}, {profit}, portföydeki payı {share}'**
  String portfolioStockSemantics(
    String name,
    String qty,
    String cost,
    String value,
    String profit,
    String share,
  );

  /// No description provided for @portfolioFundSemantics.
  ///
  /// In tr, this message translates to:
  /// **'{name}, {units} pay, ortalama maliyet {cost}, değeri {value}, {profit}, portföydeki payı {share}'**
  String portfolioFundSemantics(
    String name,
    String units,
    String cost,
    String value,
    String profit,
    String share,
  );

  /// No description provided for @profitUp.
  ///
  /// In tr, this message translates to:
  /// **'kâr {amount}, {percent}'**
  String profitUp(String amount, String percent);

  /// No description provided for @profitDown.
  ///
  /// In tr, this message translates to:
  /// **'zarar {amount}, {percent}'**
  String profitDown(String amount, String percent);

  /// No description provided for @profitNone.
  ///
  /// In tr, this message translates to:
  /// **'kâr ya da zarar yok'**
  String get profitNone;

  /// No description provided for @profitUnknown.
  ///
  /// In tr, this message translates to:
  /// **'kâr ya da zarar bilinmiyor'**
  String get profitUnknown;

  /// No description provided for @moveStockBuy.
  ///
  /// In tr, this message translates to:
  /// **'Hisse alışı'**
  String get moveStockBuy;

  /// No description provided for @moveStockSale.
  ///
  /// In tr, this message translates to:
  /// **'Hisse satışı'**
  String get moveStockSale;

  /// No description provided for @moveStopSale.
  ///
  /// In tr, this message translates to:
  /// **'Zarar kes satışı'**
  String get moveStopSale;

  /// No description provided for @moveFundBuy.
  ///
  /// In tr, this message translates to:
  /// **'Fon alışı'**
  String get moveFundBuy;

  /// No description provided for @moveFundSale.
  ///
  /// In tr, this message translates to:
  /// **'Fon satışı'**
  String get moveFundSale;

  /// No description provided for @moveDividend.
  ///
  /// In tr, this message translates to:
  /// **'Temettü'**
  String get moveDividend;

  /// No description provided for @moveShares.
  ///
  /// In tr, this message translates to:
  /// **'{qty} adet'**
  String moveShares(String qty);

  /// No description provided for @moveUnits.
  ///
  /// In tr, this message translates to:
  /// **'{units} pay'**
  String moveUnits(String units);

  /// No description provided for @movePrice.
  ///
  /// In tr, this message translates to:
  /// **'fiyat {price}'**
  String movePrice(String price);

  /// No description provided for @moveCashIn.
  ///
  /// In tr, this message translates to:
  /// **'nakde {amount} girdi'**
  String moveCashIn(String amount);

  /// No description provided for @moveCashOut.
  ///
  /// In tr, this message translates to:
  /// **'nakitten {amount} çıktı'**
  String moveCashOut(String amount);

  /// No description provided for @stopPlace.
  ///
  /// In tr, this message translates to:
  /// **'Zarar kes koy'**
  String get stopPlace;

  /// No description provided for @stopActive.
  ///
  /// In tr, this message translates to:
  /// **'Zarar kes {price} · {qty} adet'**
  String stopActive(String price, String qty);

  /// No description provided for @stopActiveSemantics.
  ///
  /// In tr, this message translates to:
  /// **'Zarar kes {price}, {qty} adet, {name}'**
  String stopActiveSemantics(String price, String qty, String name);

  /// No description provided for @stopTitle.
  ///
  /// In tr, this message translates to:
  /// **'Zarar kes · {company}'**
  String stopTitle(String company);

  /// No description provided for @stopTrigger.
  ///
  /// In tr, this message translates to:
  /// **'Fiyat buraya inince sat'**
  String get stopTrigger;

  /// No description provided for @stopTriggerPrice.
  ///
  /// In tr, this message translates to:
  /// **'Zarar kes fiyatı'**
  String get stopTriggerPrice;

  /// No description provided for @stopPriceLess.
  ///
  /// In tr, this message translates to:
  /// **'Fiyatı azalt'**
  String get stopPriceLess;

  /// No description provided for @stopPriceMore.
  ///
  /// In tr, this message translates to:
  /// **'Fiyatı artır'**
  String get stopPriceMore;

  /// No description provided for @stopPriceLessHint.
  ///
  /// In tr, this message translates to:
  /// **'{amount} azalt'**
  String stopPriceLessHint(String amount);

  /// No description provided for @stopPriceMoreHint.
  ///
  /// In tr, this message translates to:
  /// **'{amount} artır'**
  String stopPriceMoreHint(String amount);

  /// No description provided for @stopPriceFormat.
  ///
  /// In tr, this message translates to:
  /// **'Fiyatı {example} gibi yaz; kuruş en çok 2 hanedir.'**
  String stopPriceFormat(String example);

  /// No description provided for @stopDistance.
  ///
  /// In tr, this message translates to:
  /// **'Şimdiki fiyattan'**
  String get stopDistance;

  /// No description provided for @stopNotePrice.
  ///
  /// In tr, this message translates to:
  /// **'Fiyat bu düzeye ya da altına inince hisseler o anki piyasa fiyatından satılır. Satış fiyatı bu düzeyden düşük olabilir.'**
  String get stopNotePrice;

  /// No description provided for @stopNoteNews.
  ///
  /// In tr, this message translates to:
  /// **'Büyük bir haberde fiyat birden düşerse satış daha düşük fiyattan olabilir.'**
  String get stopNoteNews;

  /// No description provided for @stopNoteClosed.
  ///
  /// In tr, this message translates to:
  /// **'Uygulama kapalıyken de geçerlidir: satış, uygulamayı bir sonraki açışında hesabına işlenir.'**
  String get stopNoteClosed;

  /// No description provided for @stopNoteQty.
  ///
  /// In tr, this message translates to:
  /// **'Emir tetiklenince elindeki hisselerden en çok {qty} adet satılır. Yeni hisse alman bu sayıyı artırmaz.'**
  String stopNoteQty(String qty);

  /// No description provided for @stopReplaceNote.
  ///
  /// In tr, this message translates to:
  /// **'Değiştirmek için bu emri iptal et, sonra yenisini koy. Yenisini koyana kadar bu hissede zarar kes olmaz.'**
  String get stopReplaceNote;

  /// No description provided for @stopReplaceLocked.
  ///
  /// In tr, this message translates to:
  /// **'Bu emri iptal edersen yenisini ancak {level}. seviyede koyabilirsin.'**
  String stopReplaceLocked(String level);

  /// No description provided for @stopCancel.
  ///
  /// In tr, this message translates to:
  /// **'Zarar kesi iptal et'**
  String get stopCancel;

  /// No description provided for @stopPlaced.
  ///
  /// In tr, this message translates to:
  /// **'Zarar kes kondu: {price}, {qty} adet.'**
  String stopPlaced(String price, String qty);

  /// No description provided for @stopCancelled.
  ///
  /// In tr, this message translates to:
  /// **'Zarar kes iptal edildi.'**
  String get stopCancelled;

  /// No description provided for @stopFired.
  ///
  /// In tr, this message translates to:
  /// **'Zarar kes çalıştı ve satış yapıldı. Ayrıntısı Son hareketler\'de.'**
  String get stopFired;

  /// No description provided for @tradeCancelsStop.
  ///
  /// In tr, this message translates to:
  /// **'Elindeki hisselerin tamamını satınca bu hissedeki zarar kes emri iptal olur.'**
  String get tradeCancelsStop;

  /// No description provided for @stockNotFound.
  ///
  /// In tr, this message translates to:
  /// **'Hisse bulunamadı'**
  String get stockNotFound;

  /// No description provided for @stockChartSemantics.
  ///
  /// In tr, this message translates to:
  /// **'Fiyat grafiği, {period}'**
  String stockChartSemantics(String period);

  /// No description provided for @sectorTech.
  ///
  /// In tr, this message translates to:
  /// **'Teknoloji'**
  String get sectorTech;

  /// No description provided for @sectorEnergy.
  ///
  /// In tr, this message translates to:
  /// **'Enerji'**
  String get sectorEnergy;

  /// No description provided for @sectorFood.
  ///
  /// In tr, this message translates to:
  /// **'Gıda'**
  String get sectorFood;

  /// No description provided for @sectorTransport.
  ///
  /// In tr, this message translates to:
  /// **'Ulaşım'**
  String get sectorTransport;

  /// No description provided for @sectorHealth.
  ///
  /// In tr, this message translates to:
  /// **'Sağlık'**
  String get sectorHealth;

  /// No description provided for @profileLevelLabel.
  ///
  /// In tr, this message translates to:
  /// **'Seviye'**
  String get profileLevelLabel;

  /// No description provided for @profileLevelValue.
  ///
  /// In tr, this message translates to:
  /// **'{level} · {name}'**
  String profileLevelValue(String level, String name);

  /// No description provided for @profileLanguageLabel.
  ///
  /// In tr, this message translates to:
  /// **'Dil'**
  String get profileLanguageLabel;

  /// No description provided for @profileLanguageValue.
  ///
  /// In tr, this message translates to:
  /// **'Türkçe'**
  String get profileLanguageValue;

  /// No description provided for @profileDataLabel.
  ///
  /// In tr, this message translates to:
  /// **'Veri'**
  String get profileDataLabel;

  /// No description provided for @profileDataValue.
  ///
  /// In tr, this message translates to:
  /// **'Kurgusal piyasa · yatırım tavsiyesi değildir'**
  String get profileDataValue;

  /// No description provided for @profileVersion.
  ///
  /// In tr, this message translates to:
  /// **'Sürüm {version} ({build})'**
  String profileVersion(String version, String build);

  /// No description provided for @chartLine.
  ///
  /// In tr, this message translates to:
  /// **'Çizgi'**
  String get chartLine;

  /// No description provided for @chartCandles.
  ///
  /// In tr, this message translates to:
  /// **'Mum'**
  String get chartCandles;

  /// No description provided for @chartLocked.
  ///
  /// In tr, this message translates to:
  /// **'Mum grafiği {candleLevel}. seviyede, göstergeler {indicatorLevel}. seviyede açılır.'**
  String chartLocked(String candleLevel, String indicatorLevel);

  /// No description provided for @candleLegend.
  ///
  /// In tr, this message translates to:
  /// **'Yeşil mum yükseliş, kırmızı mum düşüş. Bir mum: {span}.'**
  String candleLegend(String span);

  /// No description provided for @spanMinutes.
  ///
  /// In tr, this message translates to:
  /// **'{count} dakika'**
  String spanMinutes(int count);

  /// No description provided for @spanHours.
  ///
  /// In tr, this message translates to:
  /// **'{count} saat'**
  String spanHours(int count);

  /// No description provided for @spanDays.
  ///
  /// In tr, this message translates to:
  /// **'{count} gün'**
  String spanDays(int count);

  /// No description provided for @spanCandles.
  ///
  /// In tr, this message translates to:
  /// **'{count} mum'**
  String spanCandles(int count);

  /// No description provided for @indicatorsNotDaily.
  ///
  /// In tr, this message translates to:
  /// **'Göstergeler 1G\'de kullanılamaz. 1H, 1A ya da Tümü\'nü seç.'**
  String get indicatorsNotDaily;

  /// No description provided for @indicatorAverage.
  ///
  /// In tr, this message translates to:
  /// **'Ortalama ({span})'**
  String indicatorAverage(String span);

  /// No description provided for @indicatorRsi.
  ///
  /// In tr, this message translates to:
  /// **'RSI ({span})'**
  String indicatorRsi(String span);

  /// No description provided for @indicatorRsiSemantics.
  ///
  /// In tr, this message translates to:
  /// **'RSI 100 üzerinden {value}'**
  String indicatorRsiSemantics(String value);

  /// No description provided for @notCalculable.
  ///
  /// In tr, this message translates to:
  /// **'hesaplanamıyor'**
  String get notCalculable;

  /// No description provided for @candleChartSemantics.
  ///
  /// In tr, this message translates to:
  /// **'Mum grafiği, {period}'**
  String candleChartSemantics(String period);

  /// No description provided for @candleChartSummary.
  ///
  /// In tr, this message translates to:
  /// **'{up} mum yükseliş, {down} mum düşüş, {flat} mum değişmedi. İlk fiyat {open}, son fiyat {close}, en yüksek {high}, en düşük {low}.'**
  String candleChartSummary(
    String up,
    String down,
    String flat,
    String open,
    String close,
    String high,
    String low,
  );

  /// No description provided for @chartAverageCandles.
  ///
  /// In tr, this message translates to:
  /// **'{chart}, {count} mumluk ortalama ile'**
  String chartAverageCandles(String chart, String count);

  /// No description provided for @chartAverageHours.
  ///
  /// In tr, this message translates to:
  /// **'{chart}, {count} saatlik ortalama ile'**
  String chartAverageHours(String chart, String count);

  /// No description provided for @chartAverageDays.
  ///
  /// In tr, this message translates to:
  /// **'{chart}, {count} günlük ortalama ile'**
  String chartAverageDays(String chart, String count);

  /// No description provided for @marketValuation.
  ///
  /// In tr, this message translates to:
  /// **'Değer'**
  String get marketValuation;

  /// No description provided for @valuationLocked.
  ///
  /// In tr, this message translates to:
  /// **'Değer tablosu {level}. seviyede açılır'**
  String valuationLocked(String level);

  /// No description provided for @valuationLockedBody.
  ///
  /// In tr, this message translates to:
  /// **'Hisselerin fiyatını, şirketin kârıyla (F/K) ve defter değeriyle (PD/DD) yan yana gösterir.'**
  String get valuationLockedBody;

  /// No description provided for @valuationNote.
  ///
  /// In tr, this message translates to:
  /// **'— : hesaplanamıyor. Fiyat ya da bilanço eksik, son 4 bilançonun toplamı kâr değil ya da defter değeri yok.'**
  String get valuationNote;

  /// No description provided for @valuationNoteSemantics.
  ///
  /// In tr, this message translates to:
  /// **'Çizgi olan yerde oran hesaplanamıyor: Fiyat ya da bilanço eksik, son 4 bilançonun toplamı kâr değil ya da defter değeri yok.'**
  String get valuationNoteSemantics;

  /// No description provided for @valuationName.
  ///
  /// In tr, this message translates to:
  /// **'Ad'**
  String get valuationName;

  /// No description provided for @valuationPrice.
  ///
  /// In tr, this message translates to:
  /// **'Fiyat'**
  String get valuationPrice;

  /// No description provided for @valuationPe.
  ///
  /// In tr, this message translates to:
  /// **'F/K'**
  String get valuationPe;

  /// No description provided for @valuationPb.
  ///
  /// In tr, this message translates to:
  /// **'PD/DD'**
  String get valuationPb;

  /// No description provided for @valuationAscending.
  ///
  /// In tr, this message translates to:
  /// **'{column}, artan sırada'**
  String valuationAscending(String column);

  /// No description provided for @valuationDescending.
  ///
  /// In tr, this message translates to:
  /// **'{column}, azalan sırada'**
  String valuationDescending(String column);

  /// No description provided for @valuationRowSemantics.
  ///
  /// In tr, this message translates to:
  /// **'{name}, fiyat {price}, F/K {pe}, PD/DD {pb}'**
  String valuationRowSemantics(String name, String price, String pe, String pb);

  /// No description provided for @valuationRowNoPriceSemantics.
  ///
  /// In tr, this message translates to:
  /// **'{name}, fiyat yok, F/K {pe}, PD/DD {pb}'**
  String valuationRowNoPriceSemantics(String name, String pe, String pb);

  /// No description provided for @stockLoading.
  ///
  /// In tr, this message translates to:
  /// **'Hisse yükleniyor…'**
  String get stockLoading;

  /// No description provided for @privacyTitle.
  ///
  /// In tr, this message translates to:
  /// **'Gizlilik'**
  String get privacyTitle;

  /// No description provided for @privacySummaryTitle.
  ///
  /// In tr, this message translates to:
  /// **'Kısaca'**
  String get privacySummaryTitle;

  /// No description provided for @privacySummary.
  ///
  /// In tr, this message translates to:
  /// **'Uygulama kişisel veri toplamaz. Hesap, reklam, izleme ve analiz aracı yok.'**
  String get privacySummary;

  /// No description provided for @privacyRecordTitle.
  ///
  /// In tr, this message translates to:
  /// **'Oyun kaydın'**
  String get privacyRecordTitle;

  /// No description provided for @privacyRecord.
  ///
  /// In tr, this message translates to:
  /// **'Paran, hisselerin, emirlerin, seviyen ve derslerin yalnız telefonunda durur. Kayıtta rastgele üretilmiş bir kurulum numarası da vardır. Uygulama bunların hiçbirini göndermez.'**
  String get privacyRecord;

  /// No description provided for @privacyRecordDeleted.
  ///
  /// In tr, this message translates to:
  /// **'Uygulamayı silersen kayıt da silinir ve geri gelmez.'**
  String get privacyRecordDeleted;

  /// No description provided for @privacyFilesTitle.
  ///
  /// In tr, this message translates to:
  /// **'Piyasa dosyaları'**
  String get privacyFilesTitle;

  /// No description provided for @privacyFiles.
  ///
  /// In tr, this message translates to:
  /// **'Uygulama fiyat ve haber dosyalarını GitHub Pages\'ten indirir. GitHub her indirmede IP adresini görür ve güvenlik için kaydeder. İstekte uygulamanın teknik adı ve sürümü de yazar.'**
  String get privacyFiles;

  /// No description provided for @privacyFilesLog.
  ///
  /// In tr, this message translates to:
  /// **'GitHub\'ın bu kaydını biz göremeyiz. Bu metnin web sayfası da GitHub Pages\'tedir.'**
  String get privacyFilesLog;

  /// No description provided for @privacyCrashTitle.
  ///
  /// In tr, this message translates to:
  /// **'Çökme bilgisi'**
  String get privacyCrashTitle;

  /// No description provided for @privacyCrash.
  ///
  /// In tr, this message translates to:
  /// **'Uygulama çökme bilgisi göndermez. Telefonunda izin verdiysen Google Play, çökme ve donma bilgisini toplar ve bize gösterir.'**
  String get privacyCrash;

  /// No description provided for @privacyTestersTitle.
  ///
  /// In tr, this message translates to:
  /// **'Testçiler'**
  String get privacyTestersTitle;

  /// No description provided for @privacyTesters.
  ///
  /// In tr, this message translates to:
  /// **'Kapalı teste katılırsan e-posta adresin Google Play\'deki testçi listesinde durur. Yalnız test için kullanılır. Test ve mağaza onayı bitince silinir.'**
  String get privacyTesters;

  /// No description provided for @privacyAgeTitle.
  ///
  /// In tr, this message translates to:
  /// **'Yaş'**
  String get privacyAgeTitle;

  /// No description provided for @privacyAge.
  ///
  /// In tr, this message translates to:
  /// **'Oyun 13 yaş ve üstü içindir. Uygulama yaşını sormaz.'**
  String get privacyAge;

  /// No description provided for @privacyNoticeTitle.
  ///
  /// In tr, this message translates to:
  /// **'KVKK aydınlatması'**
  String get privacyNoticeTitle;

  /// No description provided for @privacyNotice.
  ///
  /// In tr, this message translates to:
  /// **'6698 sayılı Kişisel Verilerin Korunması Kanunu\'nun (KVKK) 10. maddesine göre:'**
  String get privacyNotice;

  /// No description provided for @privacyWhoTitle.
  ///
  /// In tr, this message translates to:
  /// **'Kim?'**
  String get privacyWhoTitle;

  /// No description provided for @privacyWho.
  ///
  /// In tr, this message translates to:
  /// **'Veri sorumlusu oyunun geliştiricisidir:'**
  String get privacyWho;

  /// No description provided for @privacyWhoAddress.
  ///
  /// In tr, this message translates to:
  /// **'Adresi aşağıda, İletişim bölümündedir.'**
  String get privacyWhoAddress;

  /// No description provided for @privacyPurposeTitle.
  ///
  /// In tr, this message translates to:
  /// **'Amaç'**
  String get privacyPurposeTitle;

  /// No description provided for @privacyPurpose.
  ///
  /// In tr, this message translates to:
  /// **'IP adresi dosyaların inmesi için gerekir. Çökme bilgisi hataları düzeltmek için, testçi adresi testi yürütmek için kullanılır.'**
  String get privacyPurpose;

  /// No description provided for @privacyPurposeMessages.
  ///
  /// In tr, this message translates to:
  /// **'Bize yazarsan adresin ve iletin yalnız sana yanıt vermek için kullanılır, konu kapanınca silinir.'**
  String get privacyPurposeMessages;

  /// No description provided for @privacyTransferTitle.
  ///
  /// In tr, this message translates to:
  /// **'Aktarım'**
  String get privacyTransferTitle;

  /// No description provided for @privacyTransfer.
  ///
  /// In tr, this message translates to:
  /// **'IP adresini GitHub, testçi adresini ve çökme bilgisini Google işler. Bize yazdığın ileti e-posta hizmetimizde durur. Bu şirketlerin sunucuları yurt dışında olabilir.'**
  String get privacyTransfer;

  /// No description provided for @privacyTransferLimits.
  ///
  /// In tr, this message translates to:
  /// **'Verini satmayız. Kanun zorunlu kılmadıkça başka kimseye vermeyiz.'**
  String get privacyTransferLimits;

  /// No description provided for @privacyBasisTitle.
  ///
  /// In tr, this message translates to:
  /// **'Yöntem ve hukuki sebep'**
  String get privacyBasisTitle;

  /// No description provided for @privacyMethod.
  ///
  /// In tr, this message translates to:
  /// **'IP adresi indirme sırasında kendiliğinden, çökme bilgisi Google Play üzerinden, e-posta adresi senden alınır.'**
  String get privacyMethod;

  /// No description provided for @privacyBasis.
  ///
  /// In tr, this message translates to:
  /// **'Testçi adresi açık rızana (KVKK m. 5/1) dayanır. Diğerleri oyunu sunmak, düzeltmek ve sana yanıt vermek için meşru menfaate (KVKK m. 5/2-f) dayanır.'**
  String get privacyBasis;

  /// No description provided for @privacyRightsTitle.
  ///
  /// In tr, this message translates to:
  /// **'Haklar'**
  String get privacyRightsTitle;

  /// No description provided for @privacyRightsInfo.
  ///
  /// In tr, this message translates to:
  /// **'KVKK\'nın 11. maddesine göre verinin işlenip işlenmediğini, amacını, amacına uygun kullanılıp kullanılmadığını ve kime aktarıldığını öğrenebilirsin. Bilgi isteyebilirsin.'**
  String get privacyRightsInfo;

  /// No description provided for @privacyRightsChange.
  ///
  /// In tr, this message translates to:
  /// **'Verinin düzeltilmesini, silinmesini ve bunun aktarılan yerlere bildirilmesini isteyebilirsin. Yalnız otomatik analizle aleyhine çıkan bir sonuca itiraz edebilir, kanuna aykırı işleme yüzünden uğradığın zararın giderilmesini isteyebilirsin.'**
  String get privacyRightsChange;

  /// No description provided for @privacyRightsHow.
  ///
  /// In tr, this message translates to:
  /// **'İsteğini aşağıdaki adrese yaz. En geç 30 gün içinde yanıt veririz. Yanıtı yetersiz bulursan ya da yanıt gelmezse Kişisel Verileri Koruma Kurulu\'na şikâyet edebilirsin.'**
  String get privacyRightsHow;

  /// No description provided for @privacyContactTitle.
  ///
  /// In tr, this message translates to:
  /// **'İletişim'**
  String get privacyContactTitle;

  /// No description provided for @privacyWebTitle.
  ///
  /// In tr, this message translates to:
  /// **'Bu metin webde'**
  String get privacyWebTitle;

  /// No description provided for @privacyWeb.
  ///
  /// In tr, this message translates to:
  /// **'Aynı metin uygulamada Profil > Gizlilik altında ve şu adreste durur:'**
  String get privacyWeb;

  /// No description provided for @privacyDateTitle.
  ///
  /// In tr, this message translates to:
  /// **'Tarih'**
  String get privacyDateTitle;

  /// No description provided for @privacyPending.
  ///
  /// In tr, this message translates to:
  /// **'Yayından önce doldurulacak'**
  String get privacyPending;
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
