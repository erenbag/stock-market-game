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
  String get monitorCash => 'Nakit';

  @override
  String get monitorTabMarket => 'Piyasa';

  @override
  String get monitorTabNews => 'Haber';

  @override
  String get monitorTabPortfolio => 'Portföy';

  @override
  String get marketPlaceholder => 'Piyasa listesi hazırlanıyor';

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
}
