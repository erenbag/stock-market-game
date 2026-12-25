import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:stockgame/domain/news_feed.dart';
import 'package:stockgame/l10n/app_localizations.dart';
import 'package:stockgame/l10n/app_localizations_en.dart';
import 'package:stockgame/l10n/app_localizations_tr.dart';
import 'package:stockgame/ui/news/news_texts.dart';

import '../support/news_market.dart';
import '../support/trading_app.dart' show istanbulTime;
import '../support/trading_desk.dart' show noon, nav1;

final _tr = AppLocalizationsTr();
final _en = AppLocalizationsEn();

String _text(FeedItem item,
        {AppLocalizations? l10n, int nowMs = noon, bool spoken = false}) =>
    newsText(l10n ?? _tr, newsUniverse, item,
        l10n == null ? 'tr' : l10n.localeName, istanbulTime,
        nowMs: nowMs, spoken: spoken);

FeedItem _news(String? templateId,
        {FeedKind kind = FeedKind.fundamental,
        String? company,
        String? sector}) =>
    FeedItem(
        id: 'n',
        timeMs: noon,
        kind: kind,
        templateId: templateId,
        companyId: company,
        sectorId: sector);

FeedItem _earnings(int net, [int? previous]) => FeedItem(
    id: 'e',
    timeMs: noon,
    kind: FeedKind.earnings,
    companyId: 'BLKS',
    netIncomeKurus: net,
    previousNetIncomeKurus: previous);

void main() {
  setUpAll(initializeDateFormatting);

  test('a company and a sector template', () {
    expect(_text(_news('contract_win', company: 'BLKS')),
        'Bulutkuşu Yazılım büyük bir sipariş aldı.');
    expect(
        _text(_news('sector_slump', kind: FeedKind.sector, sector: 'food')),
        'Gıda sektöründe satışlar yavaşladı.');
    expect(_text(_news('contract_win', company: 'BLKS'), l10n: _en),
        'Bulutkuşu Yazılım won a large order.');
  });

  test('every template of the engine has the text of its file', () {
    final templates = jsonDecode(
        File('../engine/market_engine/news_templates_v2.json')
            .readAsStringSync()) as List;
    expect(templates, hasLength(32));
    for (final t in templates.cast<Map<String, dynamic>>()) {
      final isSector = t['kind'] == 'sector';
      final item = _news(t['id'] as String,
          company: isSector ? null : 'BLKS', sector: isSector ? 'food' : null);
      expect(
          _text(item),
          (t['text_tr'] as String)
              .replaceAll('{company}', 'Bulutkuşu Yazılım')
              .replaceAll('{sector}', 'Gıda'));
      expect(_text(item, l10n: _en), isNot(contains('new item of news')),
          reason: '${t['id']}');
    }
  });

  test('what the app does not know gets a general text', () {
    const company = 'Bulutkuşu Yazılım hakkında yeni bir haber var.';
    const generic = 'Piyasada yeni bir haber var.';
    expect(_text(_news('alien_landing', company: 'BLKS')), company);
    expect(_text(_news('alien_landing', company: 'XXXX')),
        'XXXX hakkında yeni bir haber var.');
    expect(_text(_news('contract_win', company: 'XXXX')),
        'XXXX hakkında yeni bir haber var.');
    expect(_text(_news('alien_landing', sector: 'food')),
        'Gıda sektörü hakkında yeni bir haber var.');
    expect(_text(_news('sector_boom', sector: 'space')),
        'space sektörü hakkında yeni bir haber var.');
    expect(_text(_news('alien_landing')), generic);
    // A template without what it speaks about.
    expect(_text(_news('contract_win')), generic);
    expect(_text(_news('sector_boom', company: 'BLKS')), company);
    // The kind does not matter to the text.
    expect(_text(_news('contract_win', kind: FeedKind.unknown, company: 'BLKS')),
        'Bulutkuşu Yazılım büyük bir sipariş aldı.');
  });

  test('earnings, compared only when a percentage means something', () {
    const start = 'Bulutkuşu Yazılım bilançosunu açıkladı: haftalık net';
    expect(_text(_earnings(1130000000)), '$start kâr 11,3 milyon TL.');
    expect(_text(_earnings(1130000000, 1090000000)),
        '$start kâr 11,3 milyon TL, geçen haftaya göre ▲ %3,67.');
    expect(_text(_earnings(1090000000, 1130000000)),
        '$start kâr 10,9 milyon TL, geçen haftaya göre ▼ %3,54.');
    expect(_text(_earnings(1130000000, 1090000000), spoken: true),
        '$start kâr 11,3 milyon TL, geçen haftaya göre yükseliş %3,67.');
    expect(_text(_earnings(1130000000, 0)), '$start kâr 11,3 milyon TL.');
    expect(
        _text(_earnings(1130000000, -1090000000)), '$start kâr 11,3 milyon TL.');
    expect(
        _text(_earnings(-120000000, 1090000000)), '$start zarar 1,2 milyon TL.');
    expect(_text(_earnings(1130000000, 1090000000), l10n: _en),
        'Bulutkuşu Yazılım published its results: weekly net profit '
        'TL 11.3 million, ▲ 3.67% on last week.');
  });

  test('a dividend before and after the day of the right', () {
    const item = FeedItem(
        id: 'd',
        timeMs: noon,
        kind: FeedKind.dividend,
        companyId: 'BLKS',
        amountPerShareKurus: 85,
        exMs: nav1);
    expect(
        _text(item, nowMs: nav1 - 1),
        'Bulutkuşu Yazılım hisse başına ₺0,85 temettü dağıtacak. Hak kazanmak '
        'için hisseyi 2 Oca Cmt 00.00 öncesinde almış olmak gerekir.');
    expect(
        _text(item, nowMs: nav1),
        'Bulutkuşu Yazılım hisse başına ₺0,85 temettü dağıttı. 2 Oca Cmt 00.00 '
        'öncesinde hissesi olanlar hak kazandı.');
  });

  test('labels', () {
    expect([for (final k in FeedKind.values) newsLabel(_tr, k)], [
      'Açıklama', 'Büyük haber', 'Uzun vadeli', 'Söylenti', 'Doğrulandı', //
      'Yalanlandı', 'Sektör', 'Bilanço', 'Temettü', 'Haber',
    ]);
  });
}
