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
  String officeLevelChip(String level, String name, String office) {
    return 'Seviye $level · $name · $office';
  }

  @override
  String get officeMonitorLabel => 'Monitör';

  @override
  String get tabOffice => 'Ofis';

  @override
  String get tabLearn => 'Eğitim';

  @override
  String get tabProfile => 'Profil';

  @override
  String get learnYourLevel => 'Seviyen';

  @override
  String learnLevelName(String level, String name) {
    return 'Seviye $level · $name';
  }

  @override
  String learnNextLevel(String name) {
    return 'Sonraki: $name';
  }

  @override
  String get levelNameIntern => 'Stajyer';

  @override
  String get levelNameInvestor => 'Yatırımcı';

  @override
  String get levelNameExpert => 'Uzman';

  @override
  String get officeLevelUnknown => 'Seviye —';

  @override
  String get officeNameHome => 'Ev masası';

  @override
  String get officeNameSmall => 'Küçük ofis';

  @override
  String get officeNameBig => 'Büyük ofis';

  @override
  String levelNext(String name, String office) {
    return 'Sonraki seviye: $name · $office';
  }

  @override
  String get levelTarget => 'Hedef değer';

  @override
  String levelTargetValue(String value, String target) {
    return '$value / $target';
  }

  @override
  String get levelTargetMet => 'Tamam: toplam değerin hedefin üstünde.';

  @override
  String levelTargetLeft(String amount) {
    return 'Hedefe $amount var.';
  }

  @override
  String get levelTargetUnknown =>
      'Toplam değerin şu an hesaplanamıyor: bir fiyat eksik.';

  @override
  String get levelDays => 'Art arda gün';

  @override
  String levelDaysCount(String held, String days) {
    return '$held/$days gün';
  }

  @override
  String levelDaysNote(String time) {
    return 'Hedefin üstünde kapanan piyasa günleri. Gün, saat $time olunca kapanır.';
  }

  @override
  String get levelShare => 'En büyük hissenin payı';

  @override
  String levelShareMet(String limit) {
    return 'Tamam: en çok $limit olabilir.';
  }

  @override
  String levelShareLimit(String limit) {
    return 'En çok $limit olabilir.';
  }

  @override
  String levelHeld(String days) {
    return 'Tamam: $days gün sağlandı.';
  }

  @override
  String get levelHeldForGood => 'Tamam: portföyün düşse de bu şart kaybolmaz.';

  @override
  String levelLessons(String level) {
    return '$level. seviye dersleri';
  }

  @override
  String get levelLessonsMet => 'Tamam: bütün dersler bitti.';

  @override
  String levelLessonsLeft(String titles) {
    return 'Kalan: $titles';
  }

  @override
  String levelResetNote(String limit) {
    return 'Bir gün hedefin altında ya da tek hissede $limit sınırının üstünde kapanırsa gün sayısı sıfırdan başlar.';
  }

  @override
  String get levelToLessons => 'Derslere git';

  @override
  String get levelHighest => 'Şu an en yüksek seviyedesin.';

  @override
  String get levelForGood => 'Seviyen kalıcıdır; portföyün düşse de değişmez.';

  @override
  String get levelTools => 'Açık araçların';

  @override
  String get levelOk => 'Tamam';

  @override
  String levelUpReached(String level) {
    return '$level. seviyeye geçtin';
  }

  @override
  String levelUpTitle(String name) {
    return 'Yeni unvanın: $name';
  }

  @override
  String get levelUpTools => 'Açılan araçlar';

  @override
  String get levelUpContinue => 'Devam';

  @override
  String get toolStopLoss => 'Zarar kes';

  @override
  String get toolSectorFund => 'Sektör fonları';

  @override
  String get toolCandleChart => 'Mum grafiği';

  @override
  String get toolIndicators => 'Göstergeler';

  @override
  String get toolValuation => 'Değer tablosu';

  @override
  String lockUntil(String level) {
    return '$level. seviyede açılır';
  }

  @override
  String lockNote(String tool, String level) {
    return '$tool $level. seviyede açılır.';
  }

  @override
  String get lockConditions => 'Şartları gör';

  @override
  String lockFundBuy(String level) {
    return 'Sektör fonu alımı $level. seviyede açılır.';
  }

  @override
  String lockFundBuyHeld(String level) {
    return 'Sektör fonu alımı $level. seviyede açılır. Elindeki payı satabilirsin.';
  }

  @override
  String learnLevel(String level) {
    return '$level. seviye';
  }

  @override
  String learnCount(String done, String total) {
    return '$done/$total ders';
  }

  @override
  String learnCountUnknown(String total) {
    return '$total ders';
  }

  @override
  String get lessonDone => 'Tamamlandı';

  @override
  String get lessonNext => 'Sıradaki ders';

  @override
  String get lessonBroken => 'Ders açılamadı';

  @override
  String get lessonBrokenBody =>
      'Bu dersin metni okunamadı. Öbür dersleri okuyabilirsin.';

  @override
  String get lessonNotFound => 'Ders bulunamadı';

  @override
  String get lessonExample => 'Örnek';

  @override
  String get lessonTask => 'Mini görev';

  @override
  String get lessonTaskHint => 'Bir yanıta dokun.';

  @override
  String get lessonTaskAgain => 'Yeniden deneyebilirsin.';

  @override
  String get lessonRight => 'Doğru.';

  @override
  String get lessonWrong => 'Yanlış.';

  @override
  String lessonCompleted(String level, String count) {
    return 'Ders tamamlandı · $level. seviyede $count';
  }

  @override
  String get lessonRealLife => 'Unutma: gerçek hayatta';

  @override
  String get lessonNotSavedNoAccount =>
      'Ders tamamlandı olarak kaydedilemedi: hesabın henüz açılmadı. İnternet bağlantını kontrol edip tekrar dene.';

  @override
  String get lessonNotSavedStorage =>
      'Ders tamamlandı olarak kaydedilemedi. Telefonunda yer açıp tekrar dene.';

  @override
  String get lessonNotSavedOutdated =>
      'Ders tamamlandı olarak kaydedilemedi: hesap kaydın uygulamanın daha yeni bir sürümüne ait. Uygulamayı güncelle.';

  @override
  String get lessonNotSavedDamaged =>
      'Ders tamamlandı olarak kaydedilemedi: hesap kaydın bozulmuş.';

  @override
  String get lessonPopupOpen => 'Dersi aç';

  @override
  String get lessonPopupLater => 'Şimdi değil';

  @override
  String get candleUp => 'yükseliş';

  @override
  String get candleDown => 'düşüş';

  @override
  String get candleFlat => 'değişmedi';

  @override
  String candleOpen(String price) {
    return 'Açılış $price';
  }

  @override
  String candleHigh(String price) {
    return 'En yüksek $price';
  }

  @override
  String candleLow(String price) {
    return 'En düşük $price';
  }

  @override
  String candleClose(String price) {
    return 'Kapanış $price';
  }

  @override
  String lessonCandleSemantics(
    String direction,
    String open,
    String high,
    String low,
    String close,
  ) {
    return 'Örnek mum, $direction: açılış $open, en yüksek $high, en düşük $low, kapanış $close';
  }

  @override
  String lessonChartSemantics(String count) {
    return 'Örnek grafik, $count mum.';
  }

  @override
  String lessonChartCandle(String number, String direction, String close) {
    return '$number. mum $direction, kapanış $close.';
  }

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
  String get newsKindFundamental => 'Açıklama';

  @override
  String get newsKindMajor => 'Büyük haber';

  @override
  String get newsKindLongTerm => 'Uzun vadeli';

  @override
  String get newsKindRumor => 'Söylenti';

  @override
  String get newsKindRumorConfirmed => 'Doğrulandı';

  @override
  String get newsKindRumorDenied => 'Yalanlandı';

  @override
  String get newsKindSector => 'Sektör';

  @override
  String get newsKindEarnings => 'Bilanço';

  @override
  String get newsKindDividend => 'Temettü';

  @override
  String get newsKindUnknown => 'Haber';

  @override
  String get newsNew => 'Yeni';

  @override
  String get newsToday => 'Bugün';

  @override
  String get newsYesterday => 'Dün';

  @override
  String newsTimeToday(String time) {
    return 'bugün $time';
  }

  @override
  String newsTimeYesterday(String time) {
    return 'dün $time';
  }

  @override
  String newsFirstRumor(String time) {
    return 'İlk söylenti · $time';
  }

  @override
  String get newsLaterConfirmed => 'Sonradan doğrulandı';

  @override
  String get newsLaterDenied => 'Sonradan yalanlandı';

  @override
  String get newsListEnd =>
      '7 günden eski haberler gösterilmez; uzun vadeli haberler 21 gün kalır.';

  @override
  String get newsEmptyTitle => 'Şu an haber yok';

  @override
  String get newsEmptyBody =>
      'Şirket ve sektör haberleri çıkınca burada görünür.';

  @override
  String newsOfCompany(String company) {
    return '$company · Haber';
  }

  @override
  String get newsUnreadSemantics => 'Haber, okunmamış haber var';

  @override
  String newsMillionsTl(String amount) {
    return '$amount milyon TL';
  }

  @override
  String newsEarnings(String company, String amount) {
    return '$company bilançosunu açıkladı: haftalık net kâr $amount.';
  }

  @override
  String newsEarningsCompared(String company, String amount, String change) {
    return '$company bilançosunu açıkladı: haftalık net kâr $amount, geçen haftaya göre $change.';
  }

  @override
  String newsEarningsLoss(String company, String amount) {
    return '$company bilançosunu açıkladı: haftalık net zarar $amount.';
  }

  @override
  String newsDividend(String company, String amount, String time) {
    return '$company hisse başına $amount temettü dağıtacak. Hak kazanmak için hisseyi $time öncesinde almış olmak gerekir.';
  }

  @override
  String newsDividendPast(String company, String amount, String time) {
    return '$company hisse başına $amount temettü dağıttı. $time öncesinde hissesi olanlar hak kazandı.';
  }

  @override
  String newsUnknownCompany(String company) {
    return '$company hakkında yeni bir haber var.';
  }

  @override
  String newsUnknownSector(String sector) {
    return '$sector sektörü hakkında yeni bir haber var.';
  }

  @override
  String get newsUnknown => 'Piyasada yeni bir haber var.';

  @override
  String newsContractWin(String company) {
    return '$company büyük bir sipariş aldı.';
  }

  @override
  String newsNewProduct(String company) {
    return '$company yeni ürününü tanıttı, ilk günlerde satışlar iyi gidiyor.';
  }

  @override
  String newsCostCut(String company) {
    return '$company giderlerini azalttığını açıkladı.';
  }

  @override
  String newsExportDeal(String company) {
    return '$company yurt dışına yeni bir satış anlaşması imzaladı.';
  }

  @override
  String newsFactoryFire(String company) {
    return '$company fabrikasında yangın çıktı, üretim durdu.';
  }

  @override
  String newsLawsuitLost(String company) {
    return '$company açılan davayı kaybetti ve tazminat ödeyecek.';
  }

  @override
  String newsRecall(String company) {
    return '$company kusurlu ürünleri geri çağırdı.';
  }

  @override
  String newsSupplierProblem(String company) {
    return '$company tedarikçisiyle yaşadığı sorun yüzünden teslimatları geciktirdi.';
  }

  @override
  String newsRumorTakeover(String company) {
    return 'Kulislerde konuşuluyor: büyük bir firma $company şirketini satın almak istiyor.';
  }

  @override
  String newsRumorBigOrder(String company) {
    return 'İddia edildi: $company çok büyük bir sipariş almak üzere.';
  }

  @override
  String newsRumorNewInvention(String company) {
    return 'Duyumlara göre $company önemli bir buluş yaptı.';
  }

  @override
  String newsRumorRecordSales(String company) {
    return 'İddiaya göre $company rekor satış yaptı.';
  }

  @override
  String newsRumorCeoLeaving(String company) {
    return 'Kulislerde konuşuluyor: $company genel müdürü görevden ayrılıyor.';
  }

  @override
  String newsRumorDebtTrouble(String company) {
    return 'İddia edildi: $company borçlarını ödemekte zorlanıyor.';
  }

  @override
  String newsRumorFactoryStop(String company) {
    return 'Duyumlara göre $company bir fabrikasını kapatmayı düşünüyor.';
  }

  @override
  String newsRumorLostClient(String company) {
    return 'İddiaya göre $company en büyük müşterisini kaybetti.';
  }

  @override
  String newsSectorBoom(String sector) {
    return '$sector sektöründe talep arttı, şirketler memnun.';
  }

  @override
  String newsSectorSupport(String sector) {
    return '$sector sektörüne yeni destekler geldi.';
  }

  @override
  String newsSectorSlump(String sector) {
    return '$sector sektöründe satışlar yavaşladı.';
  }

  @override
  String newsSectorRule(String sector) {
    return '$sector sektörü için yeni kurallar geldi, maliyetler artacak.';
  }

  @override
  String newsAccountingScandal(String company) {
    return '$company hesaplarında büyük bir usulsüzlük ortaya çıktı.';
  }

  @override
  String newsLicenseRevoked(String company) {
    return '$company ana ürününün satış iznini kaybetti.';
  }

  @override
  String newsMergerOffer(String company) {
    return '$company için resmi satın alma teklifi geldi.';
  }

  @override
  String newsBreakthrough(String company) {
    return '$company sektörü değiştirecek bir buluşu resmen duyurdu.';
  }

  @override
  String newsNewFactory(String company) {
    return '$company yeni bir fabrika kuruyor, üretim aylar içinde artacak.';
  }

  @override
  String newsResearchProgram(String company) {
    return '$company uzun soluklu bir araştırma programı başlattı.';
  }

  @override
  String newsStrongRival(String company) {
    return '$company karşısında güçlü bir rakip pazara girdi.';
  }

  @override
  String newsAgingProducts(String company) {
    return '$company ürünleri eskiyor, müşteriler yavaş yavaş azalıyor.';
  }

  @override
  String newsRumorConfirmedCompany(String company) {
    return '$company söylentiyi doğruladı.';
  }

  @override
  String newsRumorConfirmedDocuments(String company) {
    return '$company hakkındaki söylenti belgelerle doğrulandı.';
  }

  @override
  String newsRumorDeniedCompany(String company) {
    return '$company söylentiyi yalanladı.';
  }

  @override
  String newsRumorDeniedSource(String company) {
    return '$company hakkındaki söylentinin asılsız olduğu ortaya çıktı.';
  }

  @override
  String get portfolioTotalValue => 'Toplam değer';

  @override
  String get portfolioEmpty =>
      'Henüz hissen yok. Piyasa\'dan bir hisse ya da fon seçip ilk alımını yap.';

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
      'Hesap kaydına ulaşılamıyor. Kaydın silinmedi. Telefonunda yer aç, sonra tekrar dene.';

  @override
  String get blockLedgerDamaged =>
      'Hesap kaydın bozulmuş, açılamıyor. Telefonunda yer açmak bunu düzeltmez.';

  @override
  String get startOver => 'Yeniden başla';

  @override
  String get startOverTitle => 'Baştan başlansın mı?';

  @override
  String startOverBody(String cash) {
    return '$cash TL ile baştan başlarsın. Eski kayıt telefonunda saklanır, ama oyunda açılmaz.';
  }

  @override
  String get startOverCancel => 'Vazgeç';

  @override
  String get startOverFailed =>
      'Yeniden başlanamadı. Eski kaydın yerinde duruyor. Telefonunda yer azsa biraz yer aç, sonra tekrar dene.';

  @override
  String get startOverKept =>
      'Hesap kaydın sağlam, kaldığın yerden devam edebilirsin.';

  @override
  String get blockMarketReset =>
      'Piyasa yeniden başladı. Yeni piyasada başlayınca işlem açılır.';

  @override
  String get marketResetTitle => 'Yeni piyasa';

  @override
  String marketResetBody(String cash) {
    return 'Piyasa yeniden başladı. Yeni piyasada $cash TL ile başlıyorsun. Unvanın ve derslerin duruyor.';
  }

  @override
  String get marketResetStart => 'Başla';

  @override
  String get marketResetFailed =>
      'Yeni piyasada başlanamadı. Eski kaydın yerinde duruyor. Telefonunda yer azsa biraz yer aç, sonra tekrar dene.';

  @override
  String get tourOffice => 'Monitöre dokun: borsa orada.';

  @override
  String get tourMarket => 'İstediğin hisseyi seç. Bu bir öneri değildir.';

  @override
  String get tourStock => 'Bu hisseden almak için AL\'a dokun.';

  @override
  String get tourBuy =>
      'Adet 1 hazır, istersen değiştir. Onaylamak için AL\'a dokun.';

  @override
  String get tourDone => 'İlk hisseni aldın. Değeri Portföy\'de.';

  @override
  String get tourSkip => 'Turu geç';

  @override
  String get tourOk => 'Tamam';

  @override
  String get guestTitle => 'İlerlemen bu telefonda';

  @override
  String get guestNote =>
      'İlerlemen yalnız bu telefonda durur. Uygulamayı silersen ya da telefon değiştirirsen kaybolur.';

  @override
  String get guestOk => 'Anladım';

  @override
  String get awayTitle => 'Sen yokken';

  @override
  String awayHours(String hours) {
    return '$hours saattir yoktun';
  }

  @override
  String awayDays(String days) {
    return '$days gündür yoktun';
  }

  @override
  String get awaySince => 'Son girişinden bu yana';

  @override
  String get awayValue => 'Portföyünün değeri';

  @override
  String awayRose(String amount) {
    return '$amount arttı';
  }

  @override
  String awayFell(String amount) {
    return '$amount azaldı';
  }

  @override
  String get awayUnchanged => 'değişmedi';

  @override
  String awayNewLevel(String name) {
    return 'Yeni unvan: $name';
  }

  @override
  String get awayEvents => 'Hesabında olanlar';

  @override
  String get awayNoEvents => 'Emirlerinde ve temettüde hareket olmadı';

  @override
  String awayMore(String count) {
    return 've $count hareket daha';
  }

  @override
  String get awayOldSales => 'Eski satışların fiyatı yaklaşıktır.';

  @override
  String get awayNews => 'Şirketlerinden haberler';

  @override
  String get awayOldNews => '7 günden eski haberlerin çoğu listede yok.';

  @override
  String get awayOpenPortfolio => 'Portföyü aç';

  @override
  String get awayOk => 'Tamam';

  @override
  String eventsMany(String count) {
    return 'Hesabında $count hareket oldu';
  }

  @override
  String eventStopSold(
    String qty,
    String company,
    String price,
    String amount,
  ) {
    return 'Zarar kes çalıştı: $qty adet $company, $price fiyattan satıldı. Hesabına $amount geçti.';
  }

  @override
  String get eventStopVoided =>
      'Zarar kes emrin kapandı: elinde bu hisse kalmamıştı.';

  @override
  String eventDividend(String company, String qty, String amount) {
    return '$company $qty adet için $amount temettü ödedi.';
  }

  @override
  String eventFundFilled(String units, String fund) {
    return 'Fon emrin gerçekleşti: $units pay $fund.';
  }

  @override
  String get eventFundBuyVoided =>
      'Fon emrin gerçekleşmedi, ayrılan para serbest.';

  @override
  String get eventFundSaleVoided =>
      'Fon emrin gerçekleşmedi, ayrılan paylar serbest.';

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
  String get windowClose => 'Pencereyi kapat';

  @override
  String get errorAlreadyClosed =>
      'Bu emir zaten kapanmış. Yapman gereken bir şey yok.';

  @override
  String get errorOverflow => 'Bu sayı çok büyük. Daha küçük bir sayı yaz.';

  @override
  String get errorStorage =>
      'İşlem kaydedilemedi. Telefonunda yer açıp tekrar dene.';

  @override
  String get errorLevelLocked =>
      'Bu işlem daha yüksek bir seviyede açılır. Seviye atlamak için dersleri tamamla ve portföyünü büyüt.';

  @override
  String get marketStocks => 'Hisse';

  @override
  String get marketFunds => 'Fon';

  @override
  String fundRisk(String risk) {
    return 'Risk $risk/7';
  }

  @override
  String fundRiskSemantics(String risk) {
    return 'risk 7 üzerinden $risk';
  }

  @override
  String fundDailyNote(String time) {
    return 'Fon fiyatı günde bir kez, saat $time olunca yenilenir.';
  }

  @override
  String get fundLastDay => 'son gün';

  @override
  String get fundLoading => 'Fon yükleniyor…';

  @override
  String get fundNotFound => 'Fon bulunamadı';

  @override
  String get fundSellNone => 'Elinde bu fondan yok.';

  @override
  String get fundSellAllPending =>
      'Elindeki payların tamamı bekleyen satış emrinde.';

  @override
  String fundPendingBuy(String amount) {
    return 'Bekleyen alış · $amount';
  }

  @override
  String fundPendingSell(String units) {
    return 'Bekleyen satış · $units pay';
  }

  @override
  String fundPendingBuyNote(String time, String reserved) {
    return '$time fiyatıyla gerçekleşir. $reserved ayrıldı.';
  }

  @override
  String fundPendingSellNote(String time) {
    return '$time fiyatıyla gerçekleşir. Bu paylar o zamana kadar yeniden satılamaz.';
  }

  @override
  String get fundCancelOrder => 'Emri iptal et';

  @override
  String get fundCancelled => 'Emir iptal edildi.';

  @override
  String get fundAlreadyFilled => 'Bu emir gerçekleşti, artık iptal edilemez.';

  @override
  String fundPriceHeld(String price, String units) {
    return 'Son fiyat $price · Elinde $units pay';
  }

  @override
  String get fundUnits => 'Pay';

  @override
  String fundMaxSemantics(String amount) {
    return 'En çok, $amount';
  }

  @override
  String get fundSellAll => 'Tümünü sat';

  @override
  String fundSellAllSemantics(String units) {
    return 'Tümünü sat, $units pay';
  }

  @override
  String get fundCashToReserve => 'Ayrılacak nakit';

  @override
  String get fundApproxUnits => 'Yaklaşık pay';

  @override
  String get fundUnitsAvailable => 'Satılabilir pay';

  @override
  String get fundApproxGross => 'Yaklaşık tutar';

  @override
  String get fundApproxProceeds => 'Eline yaklaşık geçecek';

  @override
  String fundNextPrice(String time) {
    return 'Emrin bir sonraki günlük fiyatla gerçekleşir: $time. O zamana kadar iptal edebilirsin.';
  }

  @override
  String fundRoundedToAll(String units) {
    return 'Kalan pay satılamayacak kadar az olurdu. Bu yüzden $units payın tamamı satılacak.';
  }

  @override
  String get fundBuyOrder => 'Alış emri ver';

  @override
  String get fundSellOrder => 'Satış emri ver';

  @override
  String fundBuyQueued(String amount, String time) {
    return 'Alış emrin bekliyor: $amount. $time fiyatıyla gerçekleşecek.';
  }

  @override
  String fundSellQueued(String units, String time) {
    return 'Satış emrin bekliyor: $units pay. $time fiyatıyla gerçekleşecek.';
  }

  @override
  String get fundOrderFilled => 'Emrin gerçekleşti.';

  @override
  String fundAmountFormat(String example) {
    return 'Tutarı $example gibi yaz; kuruş en çok 2 hanedir.';
  }

  @override
  String fundUnitsFormat(String example) {
    return 'Payı $example gibi yaz; ondalık kısım en çok 6 hanedir.';
  }

  @override
  String fundErrorUnits(String units) {
    return 'En çok $units pay satabilirsin. Daha az pay yaz.';
  }

  @override
  String get fundErrorSaleTooSmall =>
      'Bu kadar az pay satılamaz. Daha çok pay yaz.';

  @override
  String fundErrorAllTooSmall(String units) {
    return 'Satabileceğin $units pay, şimdiki fiyattan satılamayacak kadar az.';
  }

  @override
  String fundErrorNoPrice(String time) {
    return 'Bu fonun şu an fiyatı yok. Sonraki fiyat: $time. Emrini ondan sonra verebilirsin.';
  }

  @override
  String monitorCaption(String change) {
    return 'Portföy $change · Nakit';
  }

  @override
  String monitorSummarySemantics(String change, String cash) {
    return 'Portföy başlangıçtan beri $change, nakit $cash';
  }

  @override
  String get portfolioSinceStart => 'başlangıçtan beri';

  @override
  String portfolioCash(String amount) {
    return 'Nakit $amount';
  }

  @override
  String portfolioReserved(String amount) {
    return '$amount fon emrine ayrıldı';
  }

  @override
  String get portfolioAllocation => 'Dağılım';

  @override
  String get portfolioHoldings => 'Varlıkların';

  @override
  String get portfolioPending => 'Bekleyen fon emirleri';

  @override
  String get portfolioDividendNote =>
      'Temettüler nakde eklenir; hissenin kâr/zararına katılmaz.';

  @override
  String get portfolioMovements => 'Son hareketler';

  @override
  String get portfolioNothingHeld => 'Şu an elinde hisse ya da fon yok.';

  @override
  String get portfolioToMarket => 'Piyasa\'ya git';

  @override
  String portfolioStockQty(String qty, String cost) {
    return '$qty adet · ort. $cost';
  }

  @override
  String portfolioFundQty(String units, String cost) {
    return '$units pay · ort. $cost';
  }

  @override
  String portfolioShare(String share) {
    return 'Portföydeki payı $share';
  }

  @override
  String portfolioStockSemantics(
    String name,
    String qty,
    String cost,
    String value,
    String profit,
    String share,
  ) {
    return '$name, $qty adet, ortalama maliyet $cost, değeri $value, $profit, portföydeki payı $share';
  }

  @override
  String portfolioFundSemantics(
    String name,
    String units,
    String cost,
    String value,
    String profit,
    String share,
  ) {
    return '$name, $units pay, ortalama maliyet $cost, değeri $value, $profit, portföydeki payı $share';
  }

  @override
  String profitUp(String amount, String percent) {
    return 'kâr $amount, $percent';
  }

  @override
  String profitDown(String amount, String percent) {
    return 'zarar $amount, $percent';
  }

  @override
  String get profitNone => 'kâr ya da zarar yok';

  @override
  String get profitUnknown => 'kâr ya da zarar bilinmiyor';

  @override
  String get moveStockBuy => 'Hisse alışı';

  @override
  String get moveStockSale => 'Hisse satışı';

  @override
  String get moveStopSale => 'Zarar kes satışı';

  @override
  String get moveFundBuy => 'Fon alışı';

  @override
  String get moveFundSale => 'Fon satışı';

  @override
  String get moveDividend => 'Temettü';

  @override
  String moveShares(String qty) {
    return '$qty adet';
  }

  @override
  String moveUnits(String units) {
    return '$units pay';
  }

  @override
  String movePrice(String price) {
    return 'fiyat $price';
  }

  @override
  String moveCashIn(String amount) {
    return 'nakde $amount girdi';
  }

  @override
  String moveCashOut(String amount) {
    return 'nakitten $amount çıktı';
  }

  @override
  String get stopPlace => 'Zarar kes koy';

  @override
  String stopActive(String price, String qty) {
    return 'Zarar kes $price · $qty adet';
  }

  @override
  String stopActiveSemantics(String price, String qty, String name) {
    return 'Zarar kes $price, $qty adet, $name';
  }

  @override
  String stopTitle(String company) {
    return 'Zarar kes · $company';
  }

  @override
  String get stopTrigger => 'Fiyat buraya inince sat';

  @override
  String get stopTriggerPrice => 'Zarar kes fiyatı';

  @override
  String get stopPriceLess => 'Fiyatı azalt';

  @override
  String get stopPriceMore => 'Fiyatı artır';

  @override
  String stopPriceLessHint(String amount) {
    return '$amount azalt';
  }

  @override
  String stopPriceMoreHint(String amount) {
    return '$amount artır';
  }

  @override
  String stopPriceFormat(String example) {
    return 'Fiyatı $example gibi yaz; kuruş en çok 2 hanedir.';
  }

  @override
  String get stopDistance => 'Şimdiki fiyattan';

  @override
  String get stopNotePrice =>
      'Fiyat bu düzeye ya da altına inince hisseler o anki piyasa fiyatından satılır. Satış fiyatı bu düzeyden düşük olabilir.';

  @override
  String get stopNoteNews =>
      'Büyük bir haberde fiyat birden düşerse satış daha düşük fiyattan olabilir.';

  @override
  String get stopNoteClosed =>
      'Uygulama kapalıyken de geçerlidir: satış, uygulamayı bir sonraki açışında hesabına işlenir.';

  @override
  String stopNoteQty(String qty) {
    return 'Emir tetiklenince elindeki hisselerden en çok $qty adet satılır. Yeni hisse alman bu sayıyı artırmaz.';
  }

  @override
  String get stopReplaceNote =>
      'Değiştirmek için bu emri iptal et, sonra yenisini koy. Yenisini koyana kadar bu hissede zarar kes olmaz.';

  @override
  String stopReplaceLocked(String level) {
    return 'Bu emri iptal edersen yenisini ancak $level. seviyede koyabilirsin.';
  }

  @override
  String get stopCancel => 'Zarar kesi iptal et';

  @override
  String stopPlaced(String price, String qty) {
    return 'Zarar kes kondu: $price, $qty adet.';
  }

  @override
  String get stopCancelled => 'Zarar kes iptal edildi.';

  @override
  String get stopFired =>
      'Zarar kes çalıştı ve satış yapıldı. Ayrıntısı Son hareketler\'de.';

  @override
  String get tradeCancelsStop =>
      'Elindeki hisselerin tamamını satınca bu hissedeki zarar kes emri iptal olur.';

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
  String get profileLevelLabel => 'Seviye';

  @override
  String profileLevelValue(String level, String name) {
    return '$level · $name';
  }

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
  String get chartLine => 'Çizgi';

  @override
  String get chartCandles => 'Mum';

  @override
  String chartLocked(String candleLevel, String indicatorLevel) {
    return 'Mum grafiği $candleLevel. seviyede, göstergeler $indicatorLevel. seviyede açılır.';
  }

  @override
  String candleLegend(String span) {
    return 'Yeşil mum yükseliş, kırmızı mum düşüş. Bir mum: $span.';
  }

  @override
  String spanMinutes(int count) {
    return '$count dakika';
  }

  @override
  String spanHours(int count) {
    return '$count saat';
  }

  @override
  String spanDays(int count) {
    return '$count gün';
  }

  @override
  String spanCandles(int count) {
    return '$count mum';
  }

  @override
  String get indicatorsNotDaily =>
      'Göstergeler 1G\'de kullanılamaz. 1H, 1A ya da Tümü\'nü seç.';

  @override
  String indicatorAverage(String span) {
    return 'Ortalama ($span)';
  }

  @override
  String indicatorRsi(String span) {
    return 'RSI ($span)';
  }

  @override
  String indicatorRsiSemantics(String value) {
    return 'RSI 100 üzerinden $value';
  }

  @override
  String get notCalculable => 'hesaplanamıyor';

  @override
  String candleChartSemantics(String period) {
    return 'Mum grafiği, $period';
  }

  @override
  String candleChartSummary(
    String up,
    String down,
    String flat,
    String open,
    String close,
    String high,
    String low,
  ) {
    return '$up mum yükseliş, $down mum düşüş, $flat mum değişmedi. İlk fiyat $open, son fiyat $close, en yüksek $high, en düşük $low.';
  }

  @override
  String chartAverageCandles(String chart, String count) {
    return '$chart, $count mumluk ortalama ile';
  }

  @override
  String chartAverageHours(String chart, String count) {
    return '$chart, $count saatlik ortalama ile';
  }

  @override
  String chartAverageDays(String chart, String count) {
    return '$chart, $count günlük ortalama ile';
  }

  @override
  String get marketValuation => 'Değer';

  @override
  String valuationLocked(String level) {
    return 'Değer tablosu $level. seviyede açılır';
  }

  @override
  String get valuationLockedBody =>
      'Hisselerin fiyatını, şirketin kârıyla (F/K) ve defter değeriyle (PD/DD) yan yana gösterir.';

  @override
  String get valuationNote =>
      '— : hesaplanamıyor. Fiyat ya da bilanço eksik, son 4 bilançonun toplamı kâr değil ya da defter değeri yok.';

  @override
  String get valuationNoteSemantics =>
      'Çizgi olan yerde oran hesaplanamıyor: Fiyat ya da bilanço eksik, son 4 bilançonun toplamı kâr değil ya da defter değeri yok.';

  @override
  String get valuationName => 'Ad';

  @override
  String get valuationPrice => 'Fiyat';

  @override
  String get valuationPe => 'F/K';

  @override
  String get valuationPb => 'PD/DD';

  @override
  String valuationAscending(String column) {
    return '$column, artan sırada';
  }

  @override
  String valuationDescending(String column) {
    return '$column, azalan sırada';
  }

  @override
  String valuationRowSemantics(
    String name,
    String price,
    String pe,
    String pb,
  ) {
    return '$name, fiyat $price, F/K $pe, PD/DD $pb';
  }

  @override
  String valuationRowNoPriceSemantics(String name, String pe, String pb) {
    return '$name, fiyat yok, F/K $pe, PD/DD $pb';
  }

  @override
  String get stockLoading => 'Hisse yükleniyor…';

  @override
  String get privacyTitle => 'Gizlilik';

  @override
  String get privacySummaryTitle => 'Kısaca';

  @override
  String get privacySummary =>
      'Uygulama kişisel veri toplamaz. Hesap, reklam, izleme ve analiz aracı yok.';

  @override
  String get privacyRecordTitle => 'Oyun kaydın';

  @override
  String get privacyRecord =>
      'Paran, hisselerin, emirlerin, seviyen ve derslerin yalnız telefonunda durur. Kayıtta rastgele üretilmiş bir kurulum numarası da vardır. Uygulama bunların hiçbirini göndermez.';

  @override
  String get privacyRecordDeleted =>
      'Uygulamayı silersen kayıt da silinir ve geri gelmez.';

  @override
  String get privacyFilesTitle => 'Piyasa dosyaları';

  @override
  String get privacyFiles =>
      'Uygulama fiyat ve haber dosyalarını GitHub Pages\'ten indirir. GitHub her indirmede IP adresini görür ve güvenlik için kaydeder. İstekte uygulamanın teknik adı ve sürümü de yazar.';

  @override
  String get privacyFilesLog =>
      'GitHub\'ın bu kaydını biz göremeyiz. Bu metnin web sayfası da GitHub Pages\'tedir.';

  @override
  String get privacyCrashTitle => 'Çökme bilgisi';

  @override
  String get privacyCrash =>
      'Uygulama çökme bilgisi göndermez. Telefonunda izin verdiysen Google Play, çökme ve donma bilgisini toplar ve bize gösterir.';

  @override
  String get privacyTestersTitle => 'Testçiler';

  @override
  String get privacyTesters =>
      'Kapalı teste katılırsan e-posta adresin Google Play\'deki testçi listesinde durur. Yalnız test için kullanılır. Test ve mağaza onayı bitince silinir.';

  @override
  String get privacyAgeTitle => 'Yaş';

  @override
  String get privacyAge =>
      'Oyun 13 yaş ve üstü içindir. Uygulama yaşını sormaz.';

  @override
  String get privacyNoticeTitle => 'KVKK aydınlatması';

  @override
  String get privacyNotice =>
      '6698 sayılı Kişisel Verilerin Korunması Kanunu\'nun (KVKK) 10. maddesine göre:';

  @override
  String get privacyWhoTitle => 'Kim?';

  @override
  String get privacyWho => 'Veri sorumlusu oyunun geliştiricisidir:';

  @override
  String get privacyWhoAddress => 'Adresi aşağıda, İletişim bölümündedir.';

  @override
  String get privacyPurposeTitle => 'Amaç';

  @override
  String get privacyPurpose =>
      'IP adresi dosyaların inmesi için gerekir. Çökme bilgisi hataları düzeltmek için, testçi adresi testi yürütmek için kullanılır.';

  @override
  String get privacyPurposeMessages =>
      'Bize yazarsan adresin ve iletin yalnız sana yanıt vermek için kullanılır, konu kapanınca silinir.';

  @override
  String get privacyTransferTitle => 'Aktarım';

  @override
  String get privacyTransfer =>
      'IP adresini GitHub, testçi adresini ve çökme bilgisini Google işler. Bize yazdığın ileti e-posta hizmetimizde durur. Bu şirketlerin sunucuları yurt dışında olabilir.';

  @override
  String get privacyTransferLimits =>
      'Verini satmayız. Kanun zorunlu kılmadıkça başka kimseye vermeyiz.';

  @override
  String get privacyBasisTitle => 'Yöntem ve hukuki sebep';

  @override
  String get privacyMethod =>
      'IP adresi indirme sırasında kendiliğinden, çökme bilgisi Google Play üzerinden, e-posta adresi senden alınır.';

  @override
  String get privacyBasis =>
      'Testçi adresi açık rızana (KVKK m. 5/1) dayanır. Diğerleri oyunu sunmak, düzeltmek ve sana yanıt vermek için meşru menfaate (KVKK m. 5/2-f) dayanır.';

  @override
  String get privacyRightsTitle => 'Haklar';

  @override
  String get privacyRightsInfo =>
      'KVKK\'nın 11. maddesine göre verinin işlenip işlenmediğini, amacını, amacına uygun kullanılıp kullanılmadığını ve kime aktarıldığını öğrenebilirsin. Bilgi isteyebilirsin.';

  @override
  String get privacyRightsChange =>
      'Verinin düzeltilmesini, silinmesini ve bunun aktarılan yerlere bildirilmesini isteyebilirsin. Yalnız otomatik analizle aleyhine çıkan bir sonuca itiraz edebilir, kanuna aykırı işleme yüzünden uğradığın zararın giderilmesini isteyebilirsin.';

  @override
  String get privacyRightsHow =>
      'İsteğini aşağıdaki adrese yaz. En geç 30 gün içinde yanıt veririz. Yanıtı yetersiz bulursan ya da yanıt gelmezse Kişisel Verileri Koruma Kurulu\'na şikâyet edebilirsin.';

  @override
  String get privacyContactTitle => 'İletişim';

  @override
  String get privacyWebTitle => 'Bu metin webde';

  @override
  String get privacyWeb =>
      'Aynı metin uygulamada Profil > Gizlilik altında ve şu adreste durur:';

  @override
  String get privacyDateTitle => 'Tarih';

  @override
  String get privacyPending => 'Yayından önce doldurulacak';
}
