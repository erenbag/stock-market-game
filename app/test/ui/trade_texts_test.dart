import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/account_controller.dart';
import 'package:stockgame/config/game_config.g.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/l10n/app_localizations_en.dart';
import 'package:stockgame/l10n/app_localizations_tr.dart';
import 'package:stockgame/ui/trade/trade_texts.dart';

void main() {
  final tr = AppLocalizationsTr();
  final en = AppLocalizationsEn();

  /// Every code has its own text in both languages.
  void complete(List<String> turkish, List<String> english, int codes) {
    for (final texts in [turkish, english]) {
      expect(texts.where((t) => t.trim().isEmpty), isEmpty);
      expect(texts.toSet(), hasLength(codes));
    }
    expect(turkish.toSet().intersection(english.toSet()), isEmpty);
  }

  test('every reason for closed trading has a text', () {
    complete([for (final b in TradeBlock.values) tradeBlockText(tr, b)],
        [for (final b in TradeBlock.values) tradeBlockText(en, b)], 8);
    expect(tradeBlockText(en, TradeBlock.dataEnded),
        'The downloaded market data has run out. Trading opens again when you '
        'connect to the internet.');
  });

  test('every refusal has a text', () {
    complete([for (final e in TradeError.values) tradeErrorText(tr, e)],
        [for (final e in TradeError.values) tradeErrorText(en, e)], 14);
    expect(tradeErrorText(tr, TradeError.stopExists),
        'Bu hissede zaten bir zarar kes emri var. Yenisi için önce onu iptal et.');
    expect(tradeErrorText(tr, TradeError.levelLocked),
        'Bu işlem daha yüksek bir seviyede açılır. Seviye atlamak için dersleri '
        'tamamla ve portföyünü büyüt.');
    expect(tradeErrorText(en, TradeError.levelLocked),
        'This unlocks at a higher level. To level up, complete the lessons and '
        'grow your portfolio.');
  });

  test('the question about starting over names the starting cash', () {
    expect(GameConfig.startingCashKurus, 10000000);
    expect(tr.startOverBody, startsWith('100.000 TL ile '));
    expect(en.startOverBody, contains(' 100,000 TL'));
  });

  test('the texts name the commission of the config', () {
    expect(GameConfig.commissionPpm, 1000);
    expect(tr.tradeCommission, 'Komisyon (binde 1)');
    expect(en.tradeCommission, 'Commission (0.1%)');
  });
}
