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
  String get stockBuySemantics => 'Al';

  @override
  String get stockSellSemantics => 'Sat';

  @override
  String get stockSellNone => 'Elinde bu hisseden yok.';

  @override
  String tradeBuyTitle(String company) {
    return '$company al';
  }

  @override
  String tradeSellTitle(String company) {
    return '$company sat';
  }

  @override
  String tradePriceHeld(String price, String qty) {
    return 'Fiyat $price · Elinde $qty adet';
  }

  @override
  String get tradeQty => 'Adet';

  @override
  String get tradeQtyLess => 'Adedi azalt';

  @override
  String get tradeQtyMore => 'Adedi artır';

  @override
  String get tradeQtyLessHint => '10 azalt';

  @override
  String get tradeQtyMoreHint => '10 artır';

  @override
  String get tradeMax => 'En çok';

  @override
  String tradeMaxSemantics(String qty) {
    return 'En çok, $qty adet';
  }

  @override
  String get tradeAll => 'Tümü';

  @override
  String tradeAllSemantics(String qty) {
    return 'Tümü, $qty adet';
  }

  @override
  String get tradeGross => 'Tutar';

  @override
  String get tradeCommission => 'Komisyon (binde 1)';

  @override
  String get tradeTotal => 'Toplam';

  @override
  String get tradeProceeds => 'Eline geçecek';

  @override
  String get tradeCashAfter => 'İşlem sonrası nakit';

  @override
  String get tradeReserved => 'Fon emrine ayrılan nakit';

  @override
  String get tradeAvailableAfter => 'İşlem sonrası kullanılabilir nakit';

  @override
  String get tradeShare => 'Portföydeki payı';

  @override
  String tradeBought(String qty, String price, String total) {
    return '$qty adet alındı · fiyat $price · toplam $total';
  }

  @override
  String tradeSold(String qty, String price, String total) {
    return '$qty adet satıldı · fiyat $price · eline geçen $total';
  }

  @override
  String tradeNotDone(String reason) {
    return 'İşlem yapılmadı. $reason';
  }

  @override
  String get concentrationTitle => 'Emin misin?';

  @override
  String concentrationBody(String qty, String share, String company) {
    return '$qty adet alırsan portföyünün $share kadarı tek hissede olacak: $company.';
  }

  @override
  String get concentrationNote =>
      'Bu hisse düşerse portföyünün yarısından fazlası birlikte düşer.';

  @override
  String get concentrationCancel => 'Vazgeç';

  @override
  String get concentrationConfirm => 'Yine de al';

  @override
  String get blockLoading =>
      'Piyasa ve hesabın hazırlanıyor. Birkaç saniye bekle.';

  @override
  String get blockClockUnsynced =>
      'Doğru saat henüz alınamadı. İnternete bağlanınca işlem açılır.';

  @override
  String get blockStorage =>
      'Hesap kaydına ulaşılamıyor. Kaydın silinmedi. Telefonunda yer aç, sonra uygulamayı kapatıp yeniden aç.';

  @override
  String get blockAppOutdated =>
      'Hesap kaydın uygulamanın daha yeni bir sürümüne ait. İşlem yapmak için uygulamayı güncelle.';

  @override
  String get blockClockBehind =>
      'Saat düzeltildi ve son işlemlerinin gerisinde kaldı. İşlem, saat yetişince kendiliğinden açılır.';

  @override
  String get blockDataEnded =>
      'İndirilen piyasa verisi bitti. İnternete bağlanınca işlem yeniden açılır.';

  @override
  String get blockPricesMissing =>
      'Zarar kes emri olan bir hissenin fiyatları eksik. İnternete bağlan; fiyatlar gelince işlem açılır.';

  @override
  String get errorInsufficientCash =>
      'Kullanılabilir nakdin yetmiyor. Daha az adet ya da tutar seç.';

  @override
  String get errorInsufficientQty => 'Elinde bu kadar yok. Daha az adet seç.';

  @override
  String get errorInvalidQty => 'Sıfırdan büyük bir sayı yaz.';

  @override
  String get errorAmountTooSmall =>
      'Bu tutar çok küçük. Daha büyük bir tutar yaz.';

  @override
  String get errorNoPrice => 'Şu an fiyat yok. Biraz sonra tekrar dene.';

  @override
  String get errorEventsPending =>
      'Piyasa hareketleri hesabına işleniyor. Birkaç saniye sonra tekrar dene.';

  @override
  String get errorClockBehind =>
      'Saat düzeltiliyor. Birkaç saniye sonra tekrar dene.';

  @override
  String get errorTriggerNotBelowPrice =>
      'Zarar kes fiyatı şimdiki fiyattan düşük olmalı. Daha düşük bir fiyat yaz.';

  @override
  String get errorStopExists =>
      'Bu hissede zaten bir zarar kes emri var. Yenisi için önce onu iptal et.';

  @override
  String get errorAlreadyClosed =>
      'Bu emir zaten kapanmış. Yapman gereken bir şey yok.';

  @override
  String get errorOverflow => 'Bu sayı çok büyük. Daha küçük bir sayı yaz.';

  @override
  String get errorStorage =>
      'İşlem kaydedilemedi. Telefonunda yer açıp tekrar dene.';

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
