// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Turkish (`tr`).
class AppLocalizationsTr extends AppLocalizations {
  AppLocalizationsTr([String locale = 'tr']) : super(locale);

  @override
  String get appTagline => 'Kurgusal borsada oynayarak öğren';

  @override
  String get officeLevelChip => 'Seviye 1 · Stajyer · Ev masası';

  @override
  String get officeMonitorLabel => 'Monitör';

  @override
  String get tabOffice => 'Ofis';

  @override
  String get tabLearn => 'Eğitim';

  @override
  String get tabProfile => 'Profil';

  @override
  String get learnComingSoon => 'Dersler yakında';

  @override
  String get profileTitle => 'Profil';

  @override
  String get monitorBack => '← Ofis';

  @override
  String moneyTl(String amount) {
    return '₺$amount';
  }

  @override
  String get monitorCash => 'Nakit';

  @override
  String get monitorTabMarket => 'Piyasa';

  @override
  String get monitorTabNews => 'Haber';

  @override
  String get monitorTabPortfolio => 'Portföy';

  @override
  String get marketLoadingTitle => 'Piyasa yükleniyor…';

  @override
  String get marketLoadingHint => 'İlk açılışta yaklaşık 1 MB veri indirilir.';

  @override
  String get offlineTitle => 'İnternet bağlantısı yok';

  @override
  String get offlineBody =>
      'Piyasa verisi henüz indirilemedi. Bağlantını kontrol edip tekrar dene.';

  @override
  String get offlineRetry => 'Tekrar dene';

  @override
  String staleBanner(String time) {
    return '⚠ Veri güncel değil · son güncelleme $time';
  }

  @override
  String get newsComingSoon => 'Haberler yakında';

  @override
  String get portfolioTotalValue => 'Toplam değer';

  @override
  String get portfolioEmpty =>
      'Henüz hissen yok. Piyasa sekmesinden bir hisseye bakabilirsin.';

  @override
  String changeUp(String percent) {
    return 'yükseliş $percent';
  }

  @override
  String changeDown(String percent) {
    return 'düşüş $percent';
  }

  @override
  String get changeFlat => 'değişim yok';

  @override
  String get changeUnavailable => 'değişim bilinmiyor';

  @override
  String get priceUnavailable => 'fiyat yok';

  @override
  String get stockNews => 'Haber';

  @override
  String get stockToday => 'bugün';

  @override
  String get stockPeriodDay => '1G';

  @override
  String get stockPeriodWeek => '1H';

  @override
  String get stockPeriodMonth => '1A';

  @override
  String get stockPeriodAll => 'Tümü';

  @override
  String get stockBuy => 'AL';

  @override
  String get stockSell => 'SAT';

  @override
  String get stockBuySemantics => 'Al, yakında';

  @override
  String get stockSellSemantics => 'Sat, yakında';

  @override
  String get stockTradeSoon => 'Alım satım yakında açılacak';

  @override
  String get stockNotFound => 'Hisse bulunamadı';

  @override
  String stockChartSemantics(String period) {
    return 'Fiyat grafiği, $period';
  }

  @override
  String get sectorTech => 'Teknoloji';

  @override
  String get sectorEnergy => 'Enerji';

  @override
  String get sectorFood => 'Gıda';

  @override
  String get sectorTransport => 'Ulaşım';

  @override
  String get sectorHealth => 'Sağlık';

  @override
  String get learnBody =>
      'Borsayı adım adım öğreten dersler üzerinde çalışıyoruz. Şimdilik piyasayı izleyebilirsin.';

  @override
  String get profileLevelLabel => 'Seviye';

  @override
  String get profileLevelValue => '1 · Stajyer';

  @override
  String get profileLanguageLabel => 'Dil';

  @override
  String get profileLanguageValue => 'Türkçe';

  @override
  String get profileDataLabel => 'Veri';

  @override
  String get profileDataValue => 'Kurgusal piyasa · yatırım tavsiyesi değildir';

  @override
  String profileVersion(String version, String build) {
    return 'Sürüm $version ($build)';
  }

  @override
  String get stockLoading => 'Hisse yükleniyor…';
}
