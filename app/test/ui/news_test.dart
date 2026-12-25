import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stockgame/account_controller.dart';
import 'package:stockgame/data/market_repository.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/ui/news/news_list.dart';
import 'package:stockgame/ui/stock/stock_screen.dart';

import '../support/news_market.dart';
import '../support/trading_app.dart';
import '../support/trading_desk.dart' show noon, nav1;

const _tabDot = ValueKey('news-tab-dot');
const _stockDot = ValueKey('stock-news-dot');

final _sheet = find.byType(BottomSheet);
Finder _inSheet(String text) =>
    find.descendant(of: _sheet, matching: find.text(text));

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _openMonitor(WidgetTester tester) =>
    _tap(tester, find.bySemanticsLabel('Monitör'));

Finder _tab(int index) => find.byType(Tab).at(index);

Future<void> _openNews(WidgetTester tester) async {
  await _openMonitor(tester);
  await _tap(tester, _tab(1));
}

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

/// The list texts from top to bottom, without what is above the list.
List<String> _texts(WidgetTester tester) => [
      for (final text in tester.widgetList<Text>(find.descendant(
          of: find.byType(ListView), matching: find.byType(Text))))
        text.data!,
    ];

const _end = '7 günden eski haberler gösterilmez; uzun vadeli haberler 21 gün '
    'kalır.';

void main() {
  group('list', () {
    tradingTest('days, labels, times and texts, the newest first',
        market: () => newsMarket([
              newsAt(-3600, 'fundamental', 'contract_win'),
              newsAt(-7200, 'major', 'breakthrough'),
              newsAt(-75600, 'sector', 'sector_slump', sector: 'food'),
              // 2026-12-20 14:20 in Turkey, a Sunday.
              newsAt(-1039200, 'long_term', 'new_factory', company: 'SFBT'),
              newsAt(-1039200, 'fundamental', 'recall'),
            ]), (tester, app) async {
      await _openNews(tester);
      expect(_texts(tester), [
        'Bugün',
        'Açıklama', '14.00', 'Yeni', //
        'Bulutkuşu Yazılım büyük bir sipariş aldı.',
        'Büyük haber', '13.00', 'Yeni',
        'Bulutkuşu Yazılım sektörü değiştirecek bir buluşu resmen duyurdu.',
        'Dün',
        'Sektör', '18.00', 'Yeni', 'Gıda sektöründe satışlar yavaşladı.',
        '20 Aralık Pazar',
        'Uzun vadeli', '14.20',
        'Şifalı Bitki İlaç yeni bir fabrika kuruyor, üretim aylar içinde '
            'artacak.',
        _end,
      ]);
    });

    tradingTest('the days are those of the phone', toLocal: indiaTime,
        // 18:29:50 and 18:30 UTC of the day before: midnight in India.
        market: () => newsMarket([
              newsAt(-63010, 'fundamental', 'recall'),
              newsAt(-63000, 'fundamental', 'contract_win'),
            ]), (tester, app) async {
      await _openNews(tester);
      expect(_texts(tester), [
        'Bugün', 'Açıklama', '00.00', 'Yeni', //
        'Bulutkuşu Yazılım büyük bir sipariş aldı.',
        'Dün', 'Açıklama', '23.59', 'Yeni',
        'Bulutkuşu Yazılım kusurlu ürünleri geri çağırdı.', _end,
      ]);
    });

    tradingTest('a denial comes with its rumour, and nothing tells before',
        market: () => newsMarket(deniedRumor), (tester, app) async {
      await _openNews(tester);
      const rumor = 'İddia edildi: Şifalı Bitki İlaç borçlarını ödemekte '
          'zorlanıyor.';
      await app.tickAt(noon + 10000);
      expect(_texts(tester), ['Dün', 'Söylenti', '21.15', 'Yeni', rumor, _end]);
      expect(find.textContaining('bekleniyor'), findsNothing);
      await app.tickAt(noon + 20000);
      expect(_texts(tester), [
        'Bugün', 'Yalanlandı', '15.00', 'Yeni', //
        'Şifalı Bitki İlaç söylentiyi yalanladı.',
        'İlk söylenti · dün 21.15', rumor,
        'Dün', 'Söylenti', '21.15', 'Yeni', rumor, 'Sonradan yalanlandı', _end,
      ]);
    });

    tradingTest('a confirmation; its rumour is older than yesterday',
        market: () => newsMarket([
              newsAt(-259200, 'rumor', 'rumor_lost_client', id: 'r1'),
              newsAt(-60, 'rumor_confirmed', 'rumor_confirmed_documents',
                  followUpOf: 'r1'),
              newsAt(-120, 'rumor_confirmed', 'rumor_confirmed_company',
                  followUpOf: 'gone'),
            ]), (tester, app) async {
      await _openNews(tester);
      expect(find.text('Doğrulandı'), findsNWidgets(2));
      expect(find.text('İlk söylenti · 29 Aralık 15.00'), findsOneWidget);
      expect(find.text('Sonradan doğrulandı'), findsOneWidget);
      expect(find.text('Bulutkuşu Yazılım söylentiyi doğruladı.'),
          findsOneWidget);
    });

    tradingTest('unknown templates, companies, sectors and kinds',
        market: () => newsMarket([
              newsAt(-10, 'fundamental', 'alien_landing'),
              newsAt(-20, 'fundamental', 'contract_win', company: 'XXXX'),
              newsAt(-30, 'sector', 'sector_boom', sector: 'space'),
              newsAt(-40, 'weather', 'rain', company: null),
            ]), (tester, app) async {
      await _openNews(tester);
      expect(_texts(tester), [
        'Bugün',
        'Açıklama', '14.59', 'Yeni', //
        'Bulutkuşu Yazılım hakkında yeni bir haber var.',
        'Açıklama', '14.59', 'Yeni', 'XXXX hakkında yeni bir haber var.',
        'Sektör', '14.59', 'Yeni', 'space sektörü hakkında yeni bir haber var.',
        'Haber', '14.59', 'Yeni', 'Piyasada yeni bir haber var.', _end,
      ]);
      // There is no screen of XXXX.
      await _tap(tester, find.text('XXXX hakkında yeni bir haber var.'));
      expect(find.byType(StockScreen), findsNothing);
    });

    tradingTest('earnings and dividends',
        market: () => newsMarket(const [], earnings: const [
              EarningsRecord(
                  companyId: 'BLKS',
                  timeMs: noon - 604800000 - 1000,
                  netIncomeKurus: 1090000000,
                  bookValuePerShareKurus: 2400),
              EarningsRecord(
                  companyId: 'BLKS',
                  timeMs: noon - 1000,
                  netIncomeKurus: 1130000000,
                  bookValuePerShareKurus: 2400),
            ], dividends: const [
              DividendRecord(
                  companyId: 'SFBT',
                  announceMs: noon - 2000,
                  exMs: nav1,
                  amountPerShareKurus: 85),
            ]), (tester, app) async {
      final h = tester.ensureSemantics();
      await _openNews(tester);
      expect(_texts(tester), [
        'Bugün', 'Bilanço', '14.59', 'Yeni', //
        'Bulutkuşu Yazılım bilançosunu açıkladı: haftalık net kâr 11,3 milyon '
            'TL, geçen haftaya göre ▲ %3,67.',
        'Temettü', '14.59', 'Yeni',
        'Şifalı Bitki İlaç hisse başına ₺0,85 temettü dağıtacak. Hak kazanmak '
            'için hisseyi 2 Oca Cmt 00.00 öncesinde almış olmak gerekir.',
        _end,
      ]);
      expect(
          find.bySemanticsLabel('Bilanço, bugün 14.59, Yeni, Bulutkuşu Yazılım '
              'bilançosunu açıkladı: haftalık net kâr 11,3 milyon TL, geçen '
              'haftaya göre yükseliş %3,67.'),
          findsOneWidget);
      h.dispose();
    });

    tradingTest('no news', market: () => newsMarket(const []),
        (tester, app) async {
      await _openNews(tester);
      expect(find.text('Şu an haber yok'), findsOneWidget);
      expect(find.text('Şirket ve sektör haberleri çıkınca burada görünür.'),
          findsOneWidget);
      expect(find.text(_end), findsNothing);
    });

    tradingTest('old news stays under the banner when the data has run out',
        market: () => newsMarket(
            [newsAt(-10, 'fundamental', 'contract_win')],
            hours: 1), (tester, app) async {
      await _openNews(tester);
      expect(find.textContaining('Veri güncel değil'), findsNothing);
      await app.jumpTo(noon + 3600000);
      expect(find.textContaining('Veri güncel değil'), findsOneWidget);
      expect(find.text('Bulutkuşu Yazılım büyük bir sipariş aldı.'),
          findsOneWidget);
    });

    tradingTest('without data the tab says so', offline: true,
        (tester, app) async {
      await _openNews(tester);
      expect(find.text('İnternet bağlantısı yok'), findsOneWidget);
      app.connect();
      await app.market.refreshNow();
      await tester.pumpAndSettle();
      expect(find.text('Şu an haber yok'), findsOneWidget);
    });

    tradingTest('news of a company opens it, that of a sector does nothing',
        market: () => newsMarket([
              newsAt(-10, 'fundamental', 'contract_win', company: 'SFBT'),
              newsAt(-20, 'sector', 'sector_boom', sector: 'tech'),
            ]), (tester, app) async {
      final h = tester.ensureSemantics();
      await _openNews(tester);
      SemanticsData node(String text) => tester
          .getSemantics(find.bySemanticsLabel(RegExp(text)))
          .getSemanticsData();
      expect(node('sipariş').flagsCollection.isButton, isTrue);
      expect(node('sipariş').hasAction(SemanticsAction.tap), isTrue);
      expect(node('talep').flagsCollection.isButton, isFalse);
      expect(node('talep').hasAction(SemanticsAction.tap), isFalse);
      await _tap(tester,
          find.text('Teknoloji sektöründe talep arttı, şirketler memnun.'));
      expect(find.byType(StockScreen), findsNothing);
      await _tap(tester, find.text('Şifalı Bitki İlaç büyük bir sipariş aldı.'));
      expect(find.byType(StockScreen), findsOneWidget);
      expect(find.text('SFBT · Sağlık'), findsOneWidget);
      h.dispose();
    });
  });

  tradingTest('a tick rebuilds the list once, not the tab around it too',
      market: () => newsMarket([newsAt(20, 'fundamental', 'recall')]),
      (tester, app) async {
    await _openNews(tester);
    NewsList list() => tester.widget(find.byType(NewsList));
    final before = list();
    await app.tickAt(noon + 10000);
    await app.tickAt(noon + 20000);
    expect(find.text('Açıklama'), findsOneWidget);
    expect(list(), same(before));
  });

  group('unread in the tab', () {
    tradingTest('the dot waits for the news and goes for good', onFile: true,
        market: () => newsMarket([newsAt(20, 'fundamental', 'contract_win')]),
        (tester, app) async {
      final h = tester.ensureSemantics();
      await _openMonitor(tester);
      expect(find.byKey(_tabDot), findsNothing);
      await app.tickAt(noon + 10000);
      expect(find.byKey(_tabDot), findsNothing);
      await app.tickAt(noon + 20000);
      expect(find.byKey(_tabDot), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^Haber, okunmamış haber var')),
          findsOneWidget);
      await app.tickAt(noon + 30000);
      await _tap(tester, _tab(1));
      expect(find.byKey(_tabDot), findsNothing);
      await _tap(tester, _tab(0));
      expect(find.byKey(_tabDot), findsNothing);
      // The time of the news, not of the look.
      expect(app.account.progress!.newsSeenMs, noon + 20000);
      await app.restart();
      await _openMonitor(tester);
      expect(find.byKey(_tabDot), findsNothing);
      h.dispose();
    });

    tradingTest('older news than a day before the start is not unread',
        market: () => newsMarket([newsAt(-86400, 'fundamental', 'recall')]),
        (tester, app) async {
      await _openMonitor(tester);
      expect(find.byKey(_tabDot), findsNothing);
      await _tap(tester, _tab(1));
      expect(find.text('Açıklama'), findsOneWidget);
      expect(find.text('Yeni'), findsNothing);
    });

    tradingTest('"Yeni" stays until the player leaves the tab',
        market: () => newsMarket([
              newsAt(-10, 'fundamental', 'contract_win'),
              newsAt(20, 'fundamental', 'recall'),
            ]), (tester, app) async {
      await _openNews(tester);
      expect(find.text('Yeni'), findsOneWidget);
      await app.tickAt(noon + 10000);
      expect(find.text('Yeni'), findsOneWidget);
      // What comes while the tab is open is seen.
      await app.tickAt(noon + 20000);
      expect(find.text('Yeni'), findsNWidgets(2));
      expect(app.account.progress!.newsSeenMs, noon + 20000);
      await _tap(tester, _tab(0));
      expect(find.byKey(_tabDot), findsNothing);
      await _tap(tester, _tab(1));
      expect(find.text('Açıklama'), findsNWidgets(2));
      expect(find.text('Yeni'), findsNothing);
    });

    tradingTest('a peek at the tab does not count',
        market: () => newsMarket([newsAt(-10, 'fundamental', 'recall')]),
        (tester, app) async {
      await _openMonitor(tester);
      final drag = await tester.startGesture(const Offset(300, 500));
      await drag.moveBy(const Offset(-40, 0));
      await drag.moveBy(const Offset(-80, 0));
      await tester.pump();
      expect(find.text('Yeni'), findsOneWidget);
      await drag.moveBy(const Offset(100, 0));
      await tester.pump(const Duration(seconds: 1));
      await drag.up();
      await tester.pumpAndSettle();
      expect(app.account.progress!.newsSeenMs, isNull);
      expect(find.byKey(_tabDot), findsOneWidget);
      await tester.fling(find.byType(TabBarView), const Offset(-200, 0), 1000);
      await tester.pumpAndSettle();
      expect(app.account.progress!.newsSeenMs, noon - 10000);
    });

    tradingTest('news behind another screen is not seen before it is back',
        market: () => newsMarket([
              newsAt(-10, 'fundamental', 'contract_win'),
              newsAt(20, 'fundamental', 'recall', company: 'SFBT'),
            ]), (tester, app) async {
      await _openNews(tester);
      await _tap(tester, find.textContaining('sipariş'));
      await app.tickAt(noon + 20000);
      expect(app.account.progress!.newsSeenMs, noon - 10000);
      await _back(tester);
      await app.account.idle;
      expect(app.account.progress!.newsSeenMs, noon + 20000);
      expect(find.text('Yeni'), findsNWidgets(2));
    });

    tradingTest('nor while the app is in the background',
        market: () => newsMarket([newsAt(20, 'fundamental', 'recall')]),
        (tester, app) async {
      void state(AppLifecycleState s) =>
          tester.binding.handleAppLifecycleStateChanged(s);
      await _openNews(tester);
      for (final s in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        state(s);
      }
      await app.tickAt(noon + 20000);
      expect(app.account.progress!.newsSeenMs, isNull);
      for (final s in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        state(s);
      }
      await tester.pumpAndSettle();
      await app.account.idle;
      await tester.pump();
      expect(find.text('Yeni'), findsOneWidget);
      expect(app.account.progress!.newsSeenMs, noon + 20000);
    });

    group('a phone clock that was moved two hours ahead during a pause', () {
      /// Resumes; the refresh after that waits for the result.
      Future<Completer<RefreshResult>> pauseAndResume(TradingApp app) async {
        final gate = app.source.refreshGate = Completer<RefreshResult>();
        app.tester.binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
          ..handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await app.account.idle;
        app.now = noon + 7200000;
        app.tester.binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await app.tester.pump(const Duration(seconds: 10));
        await app.tester.pump();
        return gate;
      }

      Future<void> finish(TradingApp app, Completer<RefreshResult> gate,
          RefreshResult result) async {
        app.source.refreshGate = null;
        gate.complete(result);
        await app.tester.pumpAndSettle();
        await app.account.idle;
        await app.tester.pump();
      }

      final market = newsMarket([
        newsAt(-10, 'fundamental', 'contract_win'),
        newsAt(7200, 'fundamental', 'recall'),
      ]);
      final future = find.textContaining('geri çağırdı');

      tradingTest('the news stands still until the server time is there',
          market: () => market, (tester, app) async {
        await _openNews(tester);
        final gate = await pauseAndResume(app);
        expect(find.textContaining('sipariş'), findsOneWidget);
        expect(future, findsNothing);
        expect(find.text('Bugün'), findsOneWidget);
        // A list that is opened only now does not know the future either.
        await app.openStock('BLKS');
        await _tap(tester, find.text('Haber'));
        expect(_inSheet('Açıklama'), findsOneWidget);
        expect(future, findsNothing);
        app.now = noon + 20000; // what the server says
        await finish(app, gate, RefreshResult.unchanged);
        expect(app.account.status, AccountStatus.ready);
        expect(future, findsNothing);
        expect(app.account.progress!.newsSeenMs, noon - 10000);
        expect(app.account.progress!.companyNewsSeenMs, isEmpty);
      });

      tradingTest('without a server the clock counts, but nothing is marked',
          market: () => market, (tester, app) async {
        await _openNews(tester);
        final gate = await pauseAndResume(app);
        await finish(app, gate, const RefreshResult.failed('offline'));
        expect(future, findsOneWidget);
        await app.tickAt(noon + 7210000);
        expect(app.account.progress!.newsSeenMs, noon - 10000);
        // Back online: it was not out yet.
        app.now = noon + 30000;
        await app.market.refreshNow();
        await app.account.idle;
        await tester.pump();
        expect(future, findsNothing);
        expect(app.account.progress!.newsSeenMs, noon - 10000);
        await app.jumpTo(noon + 7200000);
        expect(future, findsOneWidget);
        expect(app.account.progress!.newsSeenMs, noon + 7200000);
      });
    });
  });

  group('of a stock', () {
    tradingTest('its own news and that of its sector',
        market: () => newsMarket([
              ...deniedRumor,
              newsAt(-300, 'sector', 'sector_support', sector: 'health'),
              newsAt(-200, 'sector', 'sector_boom', sector: 'tech'),
              newsAt(-100, 'fundamental', 'recall'),
            ]), (tester, app) async {
      await app.openStock('SFBT');
      await app.tickAt(noon + 20000);
      await _tap(tester, find.text('Haber'));
      expect(_inSheet('Şifalı Bitki İlaç · Haber'), findsOneWidget);
      expect(_texts(tester), [
        'Bugün', 'Yalanlandı', '15.00', 'Yeni', //
        'Şifalı Bitki İlaç söylentiyi yalanladı.', 'İlk söylenti · dün 21.15',
        'İddia edildi: Şifalı Bitki İlaç borçlarını ödemekte zorlanıyor.',
        'Sektör', '14.55', 'Yeni', 'Sağlık sektörüne yeni destekler geldi.',
        'Dün', 'Söylenti', '21.15', 'Yeni',
        'İddia edildi: Şifalı Bitki İlaç borçlarını ödemekte zorlanıyor.',
        'Sonradan yalanlandı', _end,
      ]);
      // The screen of the stock is already open.
      await _tap(tester, _inSheet('Şifalı Bitki İlaç söylentiyi yalanladı.'));
      expect(_sheet, findsOneWidget);
      await _tap(tester, find.byType(CloseButton));
      expect(_sheet, findsNothing);
    });

    tradingTest('the dot waits for the news and goes for good', onFile: true,
        market: () => newsMarket([
              newsAt(10, 'fundamental', 'recall', company: 'SFBT'),
              newsAt(20, 'fundamental', 'contract_win'),
              newsAt(40, 'fundamental', 'cost_cut'),
            ]), (tester, app) async {
      final h = tester.ensureSemantics();
      await app.openStock('BLKS');
      await app.tickAt(noon + 10000);
      expect(find.byKey(_stockDot), findsNothing);
      await app.tickAt(noon + 20000);
      expect(find.byKey(_stockDot), findsOneWidget);
      expect(find.bySemanticsLabel('Haber, okunmamış haber var'),
          findsOneWidget);
      // On the outline, not on the word.
      expect(tester.getRect(find.byKey(_stockDot)).left,
          greaterThan(tester.getRect(find.text('Haber')).right));
      expect(tester.getCenter(find.text('Haber')).dy,
          tester.getCenter(find.byType(OutlinedButton)).dy);
      await _tap(tester, find.text('Haber'));
      expect(_inSheet('Yeni'), findsOneWidget);
      // News that comes while the list is open is seen.
      await app.tickAt(noon + 40000);
      expect(_inSheet('Yeni'), findsNWidgets(2));
      await _back(tester);
      expect(find.byKey(_stockDot), findsNothing);
      expect(app.account.progress!.companyNewsSeenMs, {'BLKS': noon + 40000});
      // That was only the list of BLKS.
      expect(app.account.progress!.newsSeenMs, isNull);
      await app.restart();
      await app.openStock('BLKS');
      expect(find.byKey(_stockDot), findsNothing);
      await _tap(tester, find.text('Haber'));
      expect(_inSheet('Açıklama'), findsNWidgets(2));
      expect(_inSheet('Yeni'), findsNothing);
      h.dispose();
    });

    group('without the debug banner, which covers the dot,', () {
      setUp(() => WidgetsApp.debugAllowBannerOverride = false);
      tearDown(() => WidgetsApp.debugAllowBannerOverride = true);

      tradingTest('the whole dot is drawn',
          market: () => newsMarket([newsAt(-10, 'fundamental', 'recall')]),
          (tester, app) async {
        await app.openStock('BLKS');
        final dot = tester.getRect(find.byKey(_stockDot));
        final layer = tester.binding.renderViews.single.debugLayer!
            as OffsetLayer;
        final (width, bytes) = (await tester.runAsync(() async {
          final image = await layer.toImage(
              const Rect.fromLTWH(0, 0, 360, 800), pixelRatio: 4);
          final data = await image.toByteData();
          final width = image.width;
          image.dispose();
          return (width, data!);
        }))!;
        for (final step in const [
          Offset.zero, Offset(3, 0), Offset(-3, 0), Offset(0, 3), Offset(0, -3),
          Offset(2, 2), Offset(2, -2), Offset(-2, 2), Offset(-2, -2), //
        ]) {
          final at = (dot.center + step) * 4;
          final pixel = bytes.getUint32(
              (at.dy.floor() * width + at.dx.floor()) * 4);
          expect(pixel.toRadixString(16), 'fbbf24ff', reason: '$step');
        }
        // Neither the button nor its tap target grows with it.
        final button = tester.getRect(find.byType(OutlinedButton));
        expect(button.height, 48);
        expect(button.expandToInclude(dot), button);
      });
    });

    tradingTest('what the news tab has shown is seen here too',
        market: () => newsMarket([newsAt(-10, 'fundamental', 'recall')]),
        (tester, app) async {
      await app.openStock('BLKS');
      expect(find.byKey(_stockDot), findsOneWidget);
      await _back(tester);
      await _openNews(tester);
      await _tap(tester, find.textContaining('geri çağırdı'));
      expect(find.byType(StockScreen), findsOneWidget);
      expect(find.byKey(_stockDot), findsNothing);
    });

    tradingTest('no news', market: () => newsMarket(const []),
        (tester, app) async {
      await app.openStock('BLKS');
      await _tap(tester, find.text('Haber'));
      expect(_inSheet('Şu an haber yok'), findsOneWidget);
    });

    tradingTest('no news, above the navigation bar',
        market: () => newsMarket(const []), (tester, app) async {
      const bar = FakeViewPadding(bottom: 48);
      tester.view
        ..padding = bar
        ..viewPadding = bar;
      await app.openStock('BLKS');
      await _tap(tester, find.text('Haber'));
      // 24 below the text, then the bar.
      expect(
          tester
              .getRect(_inSheet(
                  'Şirket ve sektör haberleri çıkınca burada görünür.'))
              .bottom,
          800 - 48 - 24);
    });
  });

  group('lessons', () {
    final popup = find.byType(AlertDialog);
    Finder title(String text) =>
        find.descendant(of: popup, matching: find.text(text));

    tradingTest('the tab offers haber, the next time tuzak-soylenti',
        lessonPopups: true,
        market: () => newsMarket([deniedRumor.first]), (tester, app) async {
      await _openMonitor(tester);
      expect(popup, findsNothing);
      await _tap(tester, _tab(1));
      expect(popup, findsOneWidget);
      await _tap(tester, find.text('Şimdi değil'));
      expect(app.account.progress!.popupsSeen, {'haber'});
      // One for each opening of the monitor.
      await _tap(tester, _tab(0));
      await _tap(tester, _tab(1));
      expect(popup, findsNothing);
      await _back(tester);
      await _openNews(tester);
      expect(popup, findsOneWidget);
      await _tap(tester, find.text('Şimdi değil'));
      expect(app.account.progress!.popupsSeen, {'haber', 'tuzak-soylenti'});
    });

    tradingTest('a rumour that comes while the tab is open offers it',
        lessonPopups: true,
        market: () => newsMarket([newsAt(20, 'rumor', 'rumor_takeover')]),
        (tester, app) async {
      expect(await app.account.markPopupSeen('haber'), isTrue);
      await _openNews(tester);
      expect(popup, findsNothing);
      await app.tickAt(noon + 20000);
      await tester.pumpAndSettle();
      expect(popup, findsOneWidget);
      await _tap(tester, find.text('Şimdi değil'));
      expect(app.account.progress!.popupsSeen, {'haber', 'tuzak-soylenti'});
    });

    tradingTest('the tab waits with it for the account', lessonPopups: true,
        offline: true, market: () => newsMarket([deniedRumor.first]),
        (tester, app) async {
      // News, but no server time yet: the ledger stays closed.
      app.connect();
      app.source.clock.synced = false;
      await app.market.refreshNow();
      await app.account.idle;
      await _openNews(tester);
      expect(find.text('Söylenti'), findsOneWidget);
      expect(app.account.progress, isNull);
      expect(popup, findsNothing);
      app.source.clock.synced = true;
      await app.market.refreshNow();
      await app.account.idle;
      await tester.pumpAndSettle();
      expect(popup, findsOneWidget);
      await _tap(tester, find.text('Şimdi değil'));
      expect(app.account.progress!.popupsSeen, {'haber'});
    });

    tradingTest('a rumour in the list of a stock offers it after the list',
        lessonPopups: true,
        market: () => newsMarket([deniedRumor.first]), (tester, app) async {
      expect(await app.account.markPopupSeen('al-sat'), isTrue);
      await app.openStock('SFBT');
      await _tap(tester, find.text('Haber'));
      expect(popup, findsNothing);
      await _back(tester);
      expect(popup, findsOneWidget);
      expect(title('Dersi aç'), findsOneWidget);
      await _tap(tester, find.text('Şimdi değil'));
      expect(app.account.progress!.popupsSeen, {'al-sat', 'tuzak-soylenti'});
    });
  });
}
