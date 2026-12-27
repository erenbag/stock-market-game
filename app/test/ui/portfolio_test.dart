import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stockgame/account_controller.dart';
import 'package:stockgame/data/market_repository.dart';
import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/ui/fund/fund_screen.dart';
import 'package:stockgame/ui/monitor/holding_card.dart';
import 'package:stockgame/ui/monitor/market_list.dart';
import 'package:stockgame/ui/stock/stock_screen.dart';
import 'package:stockgame/ui/theme.dart';
import 'package:stockgame/ui/trade/sheet_widgets.dart';

import '../support/trading_app.dart';
import '../support/trading_desk.dart' show dividend, nav1, nav2, noon, ticksFrom;

/// C1 is at 42.10 at [noon] and at [price] from the next tick on.
MarketSnapshot _then(int price) => fundMarket(
      c1: {for (var i = 1; i < 36 * 360; i++) i: price},
      dividends: [dividend(noon + 30000, 25)],
    );

const _dividendNote =
    'Temettüler nakde eklenir; hissenin kâr/zararına katılmaz.';

/// [fundMarket] with 20 companies instead of two.
MarketSnapshot _fullMarket() {
  final base = fundMarket();
  final ids = [for (var i = 1; i <= 20; i++) 'C$i'];
  return MarketSnapshot(
    manifest: base.manifest,
    universe: Universe(
      sectors: base.universe.sectors,
      companies: [
        for (final id in ids)
          Company(
              id: id,
              name: 'Bulutkuşu Yazılım $id',
              sectorId: 'tech',
              sharesOutstanding: 120000000),
      ],
      funds: base.universe.funds,
    ),
    windows: [
      ticksFrom(noon, {for (final id in ids) id: List.filled(36 * 360, 4210)}),
    ],
    candles1m: base.candles1m,
    candles1h: base.candles1h,
    candles1d: base.candles1d,
    news: base.news,
    funds: base.funds,
    corporate: base.corporate,
  );
}

Finder _holding(String id) => find.byKey(ValueKey('holding-$id'));
Finder _movement(int i) => find.byKey(ValueKey('movement-$i'));
Finder _in(Finder parent, String text) =>
    find.descendant(of: parent, matching: find.text(text));

void _expectTexts(Finder parent, List<String> texts) {
  for (final text in texts) {
    expect(_in(parent, text), findsOneWidget, reason: text);
  }
}

bool _enabled(WidgetTester tester, Finder button) =>
    tester.widget<ButtonStyleButton>(button).onPressed != null;

Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(target, 200,
      scrollable: find.byType(Scrollable).last);
  await tester.pumpAndSettle();
}

ScrollPosition _position(WidgetTester tester) => tester
    .state<ScrollableState>(find
        .descendant(
            of: find.byKey(const PageStorageKey('portfolio-list')),
            matching: find.byType(Scrollable))
        .first)
    .position;

void main() {
  void test(String name, Future<void> Function(WidgetTester, TradingApp) body,
          {int then = 4500, double height = 1600, bool onFile = false}) =>
      tradingTest(name, body,
          market: () => _then(then), height: height, onFile: onFile);

  group('values', () {
    test('10 shares bought at 42.10, now at 45.00', (tester, app) async {
      await app.buy(10);
      await app.openPortfolio();
      await app.tickAt(noon + 10000);
      expect(find.text('Toplam değer'), findsOneWidget);
      expect(find.text(_dividendNote), findsNothing);
      expect(find.text('₺100.028,58'), findsOneWidget);
      expect(find.text('▲ %0,03'), findsOneWidget);
      expect(find.text('başlangıçtan beri'), findsOneWidget);
      expect(find.text('Nakit ₺99.578,58'), findsOneWidget);
      expect(find.text('Portföy ▲ %0,03 · Nakit'), findsOneWidget);
      _expectTexts(_holding('C1'), [
        'Bulutkuşu Yazılım', '10 adet · ort. ₺42,14', '₺450,00', //
        '▲ ₺28,58 · %6,78', 'Portföydeki payı %0,45', 'Zarar kes koy',
      ]);
      for (final text in ['Nakit %99,55', 'Hisse %0,45', 'Fon %0,00']) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
    });

    test('a loss has its own arrow and colour', then: 4000,
        (tester, app) async {
      await app.buy(10);
      await app.openPortfolio();
      await app.tickAt(noon + 10000);
      // 400.00 - 421.42 = -21.42; -21.42 of 100 000 is 2.142 bp
      final loss = find.text('▼ ₺21,42 · %5,08');
      expect(loss, findsOneWidget);
      expect(tester.widget<Text>(loss).style!.color, AppColors.down);
      expect(find.text('▼ %0,02'), findsOneWidget);
      expect(find.text('Portföy ▼ %0,02 · Nakit'), findsOneWidget);
    });

    test('waiting fund orders change nothing', (tester, app) async {
      await app.holdFund(); // 97.560975 units for 100.10
      await app.openPortfolio();
      _expectTexts(_holding('DNGE'), [
        'Denge Karma Fon', '97,56 pay · ort. ₺1,0260', '₺100,00', //
        '▼ ₺0,10 · %0,10',
      ]);
      expect(find.text('₺99.999,90'), findsOneWidget);
      expect(find.textContaining('fon emrine ayrıldı'), findsNothing);
      await app.orderFund(amountKurus: 50000);
      await app.orderFund(units: 90000000);
      expect(find.text('₺99.999,90'), findsOneWidget);
      expect(find.text('Nakit ₺99.899,90'), findsOneWidget);
      expect(find.text('₺500,50 fon emrine ayrıldı'), findsOneWidget);
      _expectTexts(_holding('DNGE'), ['97,56 pay · ort. ₺1,0260', '₺100,00']);
      expect(_in(_holding('DNGE'), 'Zarar kes koy'), findsNothing);
    });

    tradingTest('an unknown price: dashes, never a partial total',
        market: () => fundMarket(c1: {for (var i = 1; i < 9; i++) i: 0}),
        height: 1600, (tester, app) async {
      await app.buy(10);
      await app.buy(1, companyId: 'C2');
      await app.openPortfolio();
      await app.tickAt(noon + 10000);
      expect(find.text('Portföy — · Nakit'), findsOneWidget);
      expect(find.textContaining('₺99.6'), findsNothing); // C2 and the cash
      _expectTexts(_holding('C1'),
          ['10 adet · ort. ₺42,14', '—', 'Portföydeki payı —']);
      _expectTexts(_holding('C2'), ['₺50,00', 'Portföydeki payı —']);
      for (final text in ['Nakit —', 'Hisse —', 'Fon —']) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
    });

    test('rows are read out as sentences', (tester, app) async {
      final handle = tester.ensureSemantics();
      await app.buy(10);
      await app.stop(10, 4000);
      await app.openPortfolio();
      await app.tickAt(noon + 10000);
      for (final label in [
        'Portföy başlangıçtan beri yükseliş %0,03, nakit ₺99.578,58',
        'Bulutkuşu Yazılım, 10 adet, ortalama maliyet ₺42,14, '
            'değeri ₺450,00, kâr ₺28,58, %6,78, portföydeki payı %0,45',
        'Zarar kes ₺40,00, 10 adet, Bulutkuşu Yazılım',
        'Hisse alışı, Bulutkuşu Yazılım, 1 Oca Cum 15.00, 10 adet, '
            'fiyat ₺42,10, nakitten ₺421,42 çıktı',
      ]) {
        expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
      }
      handle.dispose();
    });

    test('rows open the stock and the fund', (tester, app) async {
      await app.holdFund();
      await app.buy(1);
      await app.openPortfolio();
      await tester.tap(find.text('Bulutkuşu Yazılım').first);
      await tester.pumpAndSettle();
      expect(find.byType(StockScreen), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Denge Karma Fon').first);
      await tester.pumpAndSettle();
      expect(find.byType(FundScreen), findsOneWidget);
    });
  });

  group('empty', () {
    test('leads to the market', (tester, app) async {
      await app.openPortfolio();
      expect(find.text('₺100.000,00'), findsNWidgets(2)); // header and total
      expect(find.text('%0,00'), findsOneWidget);
      expect(
          find.text("Henüz hissen yok. Piyasa'dan bir hisse ya da fon seçip "
              'ilk alımını yap.'),
          findsOneWidget);
      for (final text in ['Dağılım', 'Varlıkların', 'Son hareketler']) {
        expect(find.text(text), findsNothing, reason: text);
      }
      await tester.tap(find.text("Piyasa'ya git"));
      await tester.pumpAndSettle();
      expect(find.byType(MarketList), findsOneWidget);
    });

    test('after everything was sold it is no longer the first purchase',
        (tester, app) async {
      await app.buy(1);
      await app.account.tradeStock(
          clientOrderId: 's', companyId: 'C1', side: TradeSide.sell, qty: 1);
      await app.openPortfolio();
      expect(find.text('Şu an elinde hisse ya da fon yok.'), findsOneWidget);
      expect(find.textContaining('ilk alımını'), findsNothing);
      expect(_movement(1), findsOneWidget);
    });
  });

  group('waiting fund orders', () {
    test('of every fund, with cancel', (tester, app) async {
      await app.orderFund(amountKurus: 10000);
      await app.account
          .buyFund(clientOrderId: 'k', fundId: 'KMBR', amountKurus: 20000);
      await app.openPortfolio();
      expect(find.text('Bekleyen fon emirleri'), findsOneWidget);
      expect(find.text('Denge Karma Fon'), findsOneWidget);
      expect(find.text('Kumbara Para Piyasası Fonu'), findsOneWidget);
      expect(
          find.text('2 Oca Cmt 00.00 fiyatıyla gerçekleşir. ₺200,20 ayrıldı.'),
          findsOneWidget);
      final cancel = find.widgetWithText(TextButton, 'Emri iptal et');
      await tester.tap(cancel.last);
      await tester.tap(cancel.last);
      await tester.pumpAndSettle();
      expect(find.text('Emir iptal edildi.'), findsOneWidget);
      expect(find.text('Kumbara Para Piyasası Fonu'), findsNothing);
      expect(find.text('Denge Karma Fon'), findsOneWidget);
    });
  });

  group('movements', () {
    test('a stop placed, fired and what it left', then: 3950,
        (tester, app) async {
      await app.buy(10);
      await app.stop(10, 4000);
      await app.openPortfolio();
      expect(find.text('Zarar kes ₺40,00 · 10 adet'), findsOneWidget);
      expect(_movement(1), findsNothing); // placing is not a movement
      await app.tickAt(noon + 10000);
      expect(_holding('C1'), findsNothing);
      _expectTexts(_movement(0), [
        'Zarar kes satışı · Bulutkuşu Yazılım', //
        '1 Oca Cum 15.00 · 10 adet · ₺39,50', '+₺394,60',
      ]);
      _expectTexts(_movement(1), [
        'Hisse alışı · Bulutkuşu Yazılım', //
        '1 Oca Cum 15.00 · 10 adet · ₺42,10', '−₺421,42',
      ]);
    });

    test('dividends and funds that came while away', (tester, app) async {
      await app.buy(10);
      await app.orderFund(amountKurus: 10000);
      await app.jumpTo(nav1);
      await app.orderFund(units: 97560975);
      await app.jumpTo(nav2 - 10000);
      await app.openPortfolio();
      _expectTexts(_movement(0), [
        'Fon alışı · Denge Karma Fon', //
        '2 Oca Cmt 00.00 · 97,56 pay · ₺1,0250', '−₺100,10',
      ]);
      _expectTexts(_movement(1), [
        'Temettü · Bulutkuşu Yazılım', //
        '1 Oca Cum 15.00 · 10 adet', '+₺2,50',
      ]);
      expect(_movement(2), findsOneWidget);
      expect(_movement(3), findsNothing);
      expect(find.text(_dividendNote), findsOneWidget);
    });

    test('the last 20 of 21', height: 800, (tester, app) async {
      for (var qty = 1; qty <= 21; qty++) {
        await app.buy(qty);
      }
      await app.openPortfolio();
      await _scrollTo(tester, _movement(19));
      expect(_in(_movement(19), '1 Oca Cum 15.00 · 2 adet · ₺42,10'),
          findsOneWidget);
      await tester.drag(_movement(19), const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(find.textContaining('· 1 adet ·'), findsNothing);
    });
  });

  group('live', () {
    test('a tick changes the values, not the history or the place',
        height: 800, (tester, app) async {
      for (var qty = 1; qty <= 21; qty++) {
        await app.buy(qty);
      }
      await app.openPortfolio();
      final movement = tester.widget(_movement(0));
      await tester.drag(_holding('C1'), const Offset(0, -150));
      await tester.pumpAndSettle();
      final place = _position(tester).pixels;
      expect(place, greaterThan(100));
      expect(find.text('₺9.725,10'), findsOneWidget); // 231 x 42.10
      await app.tickAt(noon + 10000);
      expect(find.text('₺10.395,00'), findsOneWidget); // 231 x 45.00
      expect(tester.widget(_movement(0)), same(movement));
      expect(_position(tester).pixels, place);

      await tester.tap(find.text('Haber'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Tab).first);
      await tester.pumpAndSettle();
      expect(_holding('C1'), findsNothing);
      await tester.tap(find.byType(Tab).last);
      await tester.pumpAndSettle();
      expect(_position(tester).pixels, place);
    });
  });

  group('after a resume', () {
    void state(AppLifecycleState s) =>
        TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(s);

    test('nothing moves while the clock is checked', height: 640,
        (tester, app) async {
      await app.buy(10);
      await app.buy(5, companyId: 'C2');
      await app.openPortfolio();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -150));
      await tester.pumpAndSettle();
      final place = _position(tester).pixels;
      final top = tester.getTopLeft(_holding('C1')).dy;
      expect(place, greaterThan(100));

      state(AppLifecycleState.paused);
      await app.account.idle;
      final gate = app.source.refreshGate = Completer<RefreshResult>();
      state(AppLifecycleState.resumed);
      await tester.pump();
      expect(app.account.tradeBlock(app.now), TradeBlock.loading);
      expect(find.byType(ReasonBox), findsNothing);
      expect(_position(tester).pixels, place);
      expect(tester.getTopLeft(_holding('C1')).dy, top);

      gate.complete(RefreshResult.unchanged);
      await tester.pumpAndSettle();
      expect(app.account.tradeBlock(app.now), isNull);
      expect(_position(tester).pixels, place);
      expect(tester.getTopLeft(_holding('C1')).dy, top);
    });

    test('a reason that was there stays until it is known again',
        (tester, app) async {
      await app.buy(10);
      await app.openPortfolio();
      app.account.closeTrading(TradeBlock.dataEnded);
      await tester.pumpAndSettle();
      final reason = find.textContaining('İndirilen piyasa verisi bitti.');
      expect(reason, findsOneWidget);
      app.account.closeTrading(TradeBlock.loading);
      await tester.pumpAndSettle();
      expect(reason, findsOneWidget);
      app.account.closeTrading(null);
      await tester.pumpAndSettle();
      expect(find.byType(ReasonBox), findsNothing);
      app.account.closeTrading(TradeBlock.loading);
      await tester.pumpAndSettle();
      expect(find.byType(ReasonBox), findsNothing);
    });
  });

  for (final scale in [1.0, 2.0]) {
    tradingTest('20 stocks and 7 funds at text scale $scale',
        market: _fullMarket, height: 640, textScale: scale,
        (tester, app) async {
      for (var i = 1; i <= 20; i++) {
        await app.buy(i, companyId: 'C$i');
      }
      for (final id in [
        'TKFN', 'ENFN', 'GDFN', 'ULFN', 'SGFN', 'KMBR', 'DNGE', //
      ]) {
        expect(
            await app.account
                .buyFund(clientOrderId: id, fundId: id, amountKurus: 10000),
            isA<OrderQueued>());
      }
      await app.jumpTo(nav1);
      await app.passNotices();
      await app.openPortfolio();
      final cards = <String>{};
      final last = _movement(19);
      for (var i = 0; i < 100 && last.hitTestable().evaluate().isEmpty; i++) {
        for (final card
            in tester.widgetList<HoldingCard>(find.byType(HoldingCard))) {
          cards.add(card.line.position.instrumentId);
        }
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
        await tester.pump();
        expect(tester.takeException(), isNull);
      }
      expect(last.hitTestable(), findsOneWidget);
      expect(cards, hasLength(27));
    });
  }

  test('FR-08: the same screen after a restart', onFile: true,
      (tester, app) async {
    await app.buy(10);
    await app.stop(10, 3000);
    await app.orderFund(amountKurus: 10000);
    await app.jumpTo(nav1);
    await app.passNotices();
    await app.orderFund(units: 90000000);
    await app.orderFund(amountKurus: 50000);
    await app.openPortfolio();
    List<String?> texts() => [
          for (final t in tester.widgetList<Text>(find.byType(Text))) t.data,
        ];
    final before = texts();
    for (final text in [
      '₺100.030,98', // cash 99 480.98, shares 450.00, fund 100.00
      'Zarar kes ₺30,00 · 10 adet',
      'Bekleyen alış · ₺500,00',
      'Bekleyen satış · 90 pay',
      '+₺2,50',
    ]) {
      expect(before, contains(text));
    }
    await app.restart();
    await app.openPortfolio();
    expect(texts(), before);
  });

  group('storage failure', () {
    const reason = 'Hesap kaydına ulaşılamıyor. Kaydın silinmedi. '
        'Telefonunda yer aç, sonra tekrar dene.';

    test('can be tried again from the portfolio', (tester, app) async {
      await app.buy(10);
      await app.openPortfolio();
      app.account.closeTrading(TradeBlock.storage);
      await tester.pumpAndSettle();
      expect(find.text(reason), findsOneWidget);
      expect(find.text('Toplam değer'), findsOneWidget);
      final hold = app.account.hold = Completer<void>();
      final button = find.widgetWithText(TextButton, 'Tekrar dene');
      await tester.tap(button);
      await tester.pump();
      expect(_enabled(tester, button), isFalse);
      await tester.tap(button);
      expect(app.account.retries, 1);
      hold.complete();
      await tester.pumpAndSettle();
      expect(_enabled(tester, button), isTrue);
      app.account.closeTrading(null);
      await tester.pumpAndSettle();
      expect(find.text(reason), findsNothing);
    });

    test('and from the trade sheet', (tester, app) async {
      await app.openStock();
      await app.openSheet('AL');
      app.account.closeTrading(TradeBlock.storage);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tekrar dene'));
      await tester.pumpAndSettle();
      expect(app.account.retries, 1);
    });

    test('an outdated app has no such button', (tester, app) async {
      await app.openPortfolio();
      app.account.closeTrading(TradeBlock.appOutdated);
      await tester.pumpAndSettle();
      expect(find.textContaining('uygulamayı güncelle'), findsOneWidget);
      expect(find.text('Tekrar dene'), findsNothing);
    });
  });

  tradingTest('English', market: () => _then(4500), height: 1600,
      locale: const Locale('en'), (tester, app) async {
    final handle = tester.ensureSemantics();
    await app.buy(10);
    await app.openPortfolio();
    await app.tickAt(noon + 10000);
    for (final text in [
      'Portfolio ▲ 0.03% · Cash', 'since the start', 'Cash ₺99,578.58', //
      'Allocation', 'Cash 99.55%', 'Your holdings', '10 shares · avg. ₺42.14',
      '▲ ₺28.58 · 6.78%', '0.45% of your portfolio', 'Set a stop-loss',
      'Recent activity', 'Stock purchase · Bulutkuşu Yazılım',
      'Fri, Jan 1 15:00 · 10 shares · ₺42.10',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(
        find.bySemanticsLabel('Bulutkuşu Yazılım, 10 shares, average cost '
            '₺42.14, value ₺450.00, profit ₺28.58, 6.78%, '
            '0.45% of your portfolio'),
        findsOneWidget);
    handle.dispose();
  });
}
