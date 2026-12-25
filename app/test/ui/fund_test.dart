import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stockgame/account_controller.dart';
import 'package:stockgame/data/market_repository.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/ui/fund/fund_screen.dart';
import 'package:stockgame/ui/monitor/fund_list.dart';
import 'package:stockgame/ui/monitor/market_list.dart';
import 'package:stockgame/ui/stock/price_chart.dart';
import 'package:stockgame/ui/theme.dart';
import 'package:stockgame/ui/trade/sheet_widgets.dart';

import '../support/trading_app.dart';
import '../support/trading_desk.dart' show nav1, nav2, noon;

Finder get _confirm => find.byKey(const ValueKey('fund-confirm'));
Finder get _field => find.byType(TextField);
Finder _inSheet(Finder f) =>
    find.descendant(of: find.byType(BottomSheet), matching: f);

bool _enabled(WidgetTester tester, Finder button) =>
    tester.widget<ButtonStyleButton>(button).onPressed != null;

String _text(WidgetTester tester) =>
    tester.widget<TextField>(_field).controller!.text;

Future<void> _enter(WidgetTester tester, String text) async {
  await tester.enterText(_field, text);
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.ensureVisible(find.text(label));
  await tester.tap(find.text(label));
  await tester.pump();
}

Future<void> _tapConfirm(WidgetTester tester) async {
  await tester.tap(_confirm);
  await tester.pumpAndSettle();
}

Future<void> _openList(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('Monitör'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Fon'));
  await tester.pumpAndSettle();
}

const _nextNav = 'Emrin bir sonraki günlük fiyatla gerçekleşir: '
    '2 Oca Cmt 00.00. O zamana kadar iptal edebilirsin.';
const _navAfterThat = 'Emrin bir sonraki günlük fiyatla gerçekleşir: '
    '3 Oca Paz 00.00. O zamana kadar iptal edebilirsin.';

void main() {
  void test(String name, Future<void> Function(WidgetTester, TradingApp) body,
          {double height = 800}) =>
      tradingTest(name, body, market: fundMarket, height: height);

  group('list', () {
    test('seven funds with risk, NAV and last change', (tester, app) async {
      await _openList(tester);
      for (final (name, caption, nav, change) in [
        ('Teknoloji Sektör Fonu', 'TKFN · Risk 6/7', '1,1820', '—'),
        ('Enerji Sektör Fonu', 'ENFN · Risk 6/7', '0,9615', '▼ %0,85'),
        ('Gıda Sektör Fonu', 'GDFN · Risk 4/7', '1,0312', '▲ %0,30'),
        ('Ulaşım Sektör Fonu', 'ULFN · Risk 5/7', '0,9904', '%0,00'),
        ('Sağlık Sektör Fonu', 'SGFN · Risk 4/7', '1,0077', '▲ %0,45'),
        ('Kumbara Para Piyasası Fonu', 'KMBR · Risk 1/7', '1,0250', '▲ %0,01'),
        ('Denge Karma Fon', 'DNGE · Risk 3/7', '1,0250', '▲ %0,22'),
      ]) {
        final id = caption.substring(0, 4);
        for (final text in [name, caption, nav, change]) {
          expect(
              find.descendant(
                  of: find.byKey(ValueKey('row-$id')),
                  matching: find.text(text)),
              findsOneWidget,
              reason: '$id $text');
        }
      }
      expect(find.byType(MarketList), findsNothing);
      expect(
          find.text('Fon fiyatı günde bir kez, saat 00.00 olunca yenilenir.'),
          findsOneWidget);
    });

    test('a row is read out as one sentence', (tester, app) async {
      final handle = tester.ensureSemantics();
      await _openList(tester);
      expect(
          find.bySemanticsLabel('Denge Karma Fon, risk 7 üzerinden 3, 1,0250, '
              'yükseliş %0,22'),
          findsOneWidget);
      handle.dispose();
    });

    test('the next NAV shows only when its time has come', (tester, app) async {
      await _openList(tester);
      await app.jumpTo(nav1 - 10000);
      expect(find.text('9,9999'), findsNothing);
      expect(find.text('1,1820'), findsOneWidget);
      await app.tickAt(nav1);
      expect(find.text('9,9999'), findsNWidgets(6));
      expect(find.text('1,1820'), findsNothing);
    });

    test('the choice survives another tab', (tester, app) async {
      await _openList(tester);
      await tester.tap(find.text('Haber'));
      await tester.pumpAndSettle();
      expect(find.byType(FundList), findsNothing);
      await tester.tap(find.text('Piyasa'));
      await tester.pumpAndSettle();
      expect(find.byType(FundList), findsOneWidget);
      await tester.tap(find.text('Hisse'));
      await tester.pumpAndSettle();
      expect(find.byType(MarketList), findsOneWidget);
      expect(find.byType(FundList), findsNothing);
    });

    test('a row opens the fund', (tester, app) async {
      await _openList(tester);
      await tester.tap(find.text('Denge Karma Fon'));
      await tester.pumpAndSettle();
      expect(find.byType(FundScreen), findsOneWidget);
      expect(find.text('₺1,0250'), findsOneWidget);
    });

    tradingTest('the time is that of the phone', market: fundMarket,
        toLocal: indiaTime, (tester, app) async {
      await _openList(tester);
      expect(
          find.text('Fon fiyatı günde bir kez, saat 02.30 olunca yenilenir.'),
          findsOneWidget);
    });
  });

  group('screen', () {
    test('price, change, chart; no 1G and no news', (tester, app) async {
      await app.openFund();
      for (final text in [
        'Denge Karma Fon', 'DNGE · Risk 3/7', '₺1,0250', '▲ %0,22', //
        'son gün', '1H', '1A', 'Tümü', 'Elinde bu fondan yok.',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(find.text('1G'), findsNothing);
      expect(find.text('Haber'), findsNothing);
      expect(_enabled(tester, find.widgetWithText(FilledButton, 'SAT')),
          isFalse);

      List<int> chart() =>
          tester.widget<PriceChart>(find.byType(PriceChart)).closes;
      expect(chart(), hasLength(30)); // 1A
      expect(chart().last, 10250);
      await _tap(tester, '1H');
      expect(chart(), [10196, 10205, 10214, 10223, 10232, 10228, 10250]);
      await _tap(tester, 'Tümü');
      expect(chart(), hasLength(31));
    });

    test('the first NAV has no change', (tester, app) async {
      await app.openFund('TKFN');
      expect(find.text('₺1,1820'), findsOneWidget);
      expect(find.text('—'), findsOneWidget);
    });

    test('an unknown fund', (tester, app) async {
      await app.openFund('XXXX');
      expect(find.text('Fon bulunamadı'), findsOneWidget);
    });

    test('a pending buy is shown until it is filled', (tester, app) async {
      await app.orderFund(amountKurus: 10000);
      await app.openFund();
      expect(find.text('Bekleyen alış · ₺100,00'), findsOneWidget);
      expect(
          find.text('2 Oca Cmt 00.00 fiyatıyla gerçekleşir. ₺100,10 ayrıldı.'),
          findsOneWidget);
      await app.jumpTo(nav1 - 10000);
      expect(find.text('Bekleyen alış · ₺100,00'), findsOneWidget);
      await app.tickAt(nav1);
      expect(find.textContaining('Bekleyen'), findsNothing);
      expect(_enabled(tester, find.widgetWithText(FilledButton, 'SAT')),
          isTrue);
    });

    test('a pending sale; its units cannot be sold again', (tester, app) async {
      await app.holdFund();
      await app.orderFund(units: 97560975);
      await app.openFund();
      expect(find.text('Bekleyen satış · 97,560975 pay'), findsOneWidget);
      expect(find.textContaining('3 Oca Paz 00.00 fiyatıyla gerçekleşir.'),
          findsOneWidget);
      expect(
          find.text('Elindeki payların tamamı bekleyen satış emrinde.'),
          findsOneWidget);
      expect(_enabled(tester, find.widgetWithText(FilledButton, 'SAT')),
          isFalse);
    });

    test('orders of another fund are not shown', (tester, app) async {
      await app.orderFund(amountKurus: 10000);
      await app.openFund('KMBR');
      expect(find.textContaining('Bekleyen'), findsNothing);
    });
  });

  group('cancel', () {
    Finder button() => find.widgetWithText(TextButton, 'Emri iptal et');

    test('gives the cash back', (tester, app) async {
      await app.orderFund(amountKurus: 10000);
      expect(app.account.account!.availableKurus, 9989990);
      await app.openFund();
      await tester.tap(button());
      await tester.tap(button()); // a double tap is one cancellation
      await tester.pumpAndSettle();
      expect(find.text('Emir iptal edildi.'), findsOneWidget);
      expect(find.textContaining('Bekleyen'), findsNothing);
      expect(app.account.account!.availableKurus, 10000000);
    });

    test('too late: it was filled', (tester, app) async {
      await app.orderFund(amountKurus: 10000);
      await app.openFund();
      app.now = nav1; // the screen has not noticed yet
      await tester.tap(button());
      await tester.pumpAndSettle();
      expect(find.text('Bu emir gerçekleşti, artık iptal edilemez.'),
          findsOneWidget);
      expect(find.textContaining('Bekleyen'), findsNothing);
      expect(app.trades, 1);
    });

    test('is off, with the reason, while trading is closed',
        (tester, app) async {
      await app.orderFund(amountKurus: 10000);
      await app.openFund();
      expect(_enabled(tester, button()), isTrue);
      app.account.closeTrading(TradeBlock.dataEnded);
      await tester.pump();
      expect(_enabled(tester, button()), isFalse);
      expect(find.textContaining('İndirilen piyasa verisi bitti.'),
          findsOneWidget);
    });

    test('can be tried again after a failure', (tester, app) async {
      await app.orderFund(amountKurus: 10000);
      await app.openFund();
      app.account.refuseNext = TradeError.storage;
      await tester.tap(button());
      await tester.pumpAndSettle();
      expect(find.textContaining('kaydedilemedi'), findsOneWidget);
      await tester.tap(button());
      await tester.pumpAndSettle();
      expect(find.text('Emir iptal edildi.'), findsOneWidget);
    });
  });

  group('after a resume', () {
    void state(AppLifecycleState s) =>
        TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(s);

    test('nothing moves while the clock is checked', height: 640,
        (tester, app) async {
      await app.orderFund(amountKurus: 10000);
      await app.openFund();
      ScrollPosition position() => tester
          .state<ScrollableState>(find
              .descendant(
                  of: find.byType(SingleChildScrollView),
                  matching: find.byType(Scrollable))
              .first)
          .position;
      final cancel = find.widgetWithText(TextButton, 'Emri iptal et');
      await tester.drag(
          find.byType(SingleChildScrollView), const Offset(0, -60));
      await tester.pumpAndSettle();
      final place = position().pixels;
      final top = tester.getTopLeft(cancel).dy;
      expect(place, greaterThan(20));

      state(AppLifecycleState.paused);
      await app.account.idle;
      final gate = app.source.refreshGate = Completer<RefreshResult>();
      state(AppLifecycleState.resumed);
      await tester.pump();
      expect(app.account.tradeBlock(app.now), TradeBlock.loading);
      expect(find.byType(ReasonBox), findsNothing);
      expect(position().pixels, place);
      expect(tester.getTopLeft(cancel).dy, top);
      expect(_enabled(tester, cancel), isFalse);

      gate.complete(RefreshResult.unchanged);
      await tester.pumpAndSettle();
      expect(app.account.tradeBlock(app.now), isNull);
      expect(position().pixels, place);
      expect(tester.getTopLeft(cancel).dy, top);
      expect(_enabled(tester, cancel), isTrue);
    });

    test('a reason that was there stays until it is known again',
        (tester, app) async {
      await app.orderFund(amountKurus: 10000);
      await app.openFund();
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

  group('buy', () {
    test('shows what is set aside and when it is filled', (tester, app) async {
      await app.openFund();
      await app.openSheet('AL');
      expect(_text(tester), '100');
      for (final text in [
        'Denge Karma Fon al', 'Son fiyat ₺1,0250 · Elinde 0 pay', //
        'Komisyon (binde 1)', '₺0,10', 'Ayrılacak nakit', '₺100,10',
        'Yaklaşık pay', '97,56', _nextNav,
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      await _tapConfirm(tester);
      expect(_confirm, findsNothing);
      expect(app.account.sentFundValues, [10000]);
      expect(
          find.text('Alış emrin bekliyor: ₺100,00. '
              '2 Oca Cmt 00.00 fiyatıyla gerçekleşecek.'),
          findsOneWidget);
      expect(find.text('Bekleyen alış · ₺100,00'), findsOneWidget);
      expect(app.account.account!.cashKurus, 10000000);
    });

    test('quick amounts and the most that fits', (tester, app) async {
      await app.openFund();
      await app.openSheet('AL');
      for (final (label, text, reserved) in [
        ('₺1.000', '1000', '₺1.001,00'),
        ('₺10.000', '10000', '₺10.010,00'),
        ('₺100', '100', '₺100,10'),
        ('En çok', '99900,10', '₺100.000,00'),
      ]) {
        await _tap(tester, label);
        expect(_text(tester), text);
        expect(_inSheet(find.text(reserved)), findsOneWidget);
        expect(_enabled(tester, _confirm), isTrue);
      }
      await _enter(tester, '99900,11');
      expect(find.textContaining('Kullanılabilir nakdin yetmiyor'),
          findsOneWidget);
      expect(_enabled(tester, _confirm), isFalse);
      await _tap(tester, 'En çok');
      await _tapConfirm(tester);
      expect(app.account.sentFundValues, [9990010]);
      expect(app.account.account!.availableKurus, 0);
    });

    test('the most is what a waiting order leaves', (tester, app) async {
      await app.orderFund(amountKurus: 5000000);
      await app.openFund();
      await app.openSheet('AL');
      await _tap(tester, 'En çok');
      expect(_text(tester), '49900,10'); // 49 950.00 with 49.90
      expect(_inSheet(find.text('₺49.950,00')), findsOneWidget);
      expect(_enabled(tester, _confirm), isTrue);
    });

    test('reads both decimal separators', (tester, app) async {
      await app.openFund();
      await app.openSheet('AL');
      for (final text in ['1.000,50', '1,000.50', '1000.5', '1000,50']) {
        await _enter(tester, text);
        expect(find.text('₺1.001,50'), findsOneWidget, reason: text);
      }
      await _tapConfirm(tester);
      expect(app.account.sentFundValues, [100050]);
    });

    test('what is not an amount is refused', (tester, app) async {
      await app.openFund();
      await app.openSheet('AL');
      for (final (text, reason) in [
        ('', 'Sıfırdan büyük bir sayı yaz.'),
        ('0', 'Sıfırdan büyük bir sayı yaz.'),
        ('1,005', 'Tutarı 1000,50 gibi yaz; kuruş en çok 2 hanedir.'),
        ('1,2,3', 'Tutarı 1000,50 gibi yaz; kuruş en çok 2 hanedir.'),
        ('9' * 20, 'Bu sayı çok büyük. Daha küçük bir sayı yaz.'),
      ]) {
        await _enter(tester, text);
        expect(find.text(reason), findsOneWidget, reason: '"$text"');
        expect(_enabled(tester, _confirm), isFalse);
      }
      await _enter(tester, 'abc');
      expect(_text(tester), '');
      expect(tester.takeException(), isNull);
    });

    test('there is no concentration warning', (tester, app) async {
      await app.openFund();
      await app.openSheet('AL');
      await _tap(tester, 'En çok');
      await _tapConfirm(tester);
      expect(find.text('Emin misin?'), findsNothing);
      expect(app.fundOrders, 1);
    });
  });

  group('time of the fill', () {
    test('moves on when the NAV passes under the open sheet',
        (tester, app) async {
      await app.openFund();
      await app.jumpTo(nav1 - 10000);
      await app.openSheet('AL');
      expect(find.text(_nextNav), findsOneWidget);
      await app.tickAt(nav1);
      expect(find.text(_navAfterThat), findsOneWidget);
      await _tapConfirm(tester);
      expect(find.textContaining('3 Oca Paz 00.00 fiyatıyla gerçekleşecek.'),
          findsOneWidget);
    });

    test('is that of the order, not of the screen', (tester, app) async {
      await app.openFund();
      await app.jumpTo(nav1 - 10000);
      await app.openSheet('AL');
      app.now = nav1; // placed exactly at the NAV: the next day
      await _tapConfirm(tester);
      expect(find.textContaining('3 Oca Paz 00.00 fiyatıyla gerçekleşecek.'),
          findsOneWidget);
      expect(app.trades, 0);
      await app.jumpTo(nav2);
      expect(app.trades, 1);
    });

    test('a price that arrives under the open sheet is used',
        (tester, app) async {
      await app.openFund('KMBR');
      await app.jumpTo(nav1 - 10000);
      await app.openSheet('AL');
      expect(find.text('97,56'), findsOneWidget);
      await app.tickAt(nav1);
      expect(find.text('Son fiyat ₺9,9999 · Elinde 0 pay'), findsOneWidget);
      expect(find.text('10,00'), findsOneWidget);
    });

    tradingTest('is in the time zone of the phone', market: fundMarket,
        toLocal: indiaTime, (tester, app) async {
      await app.openFund();
      await app.openSheet('AL');
      expect(find.textContaining('2 Oca Cmt 02.30.'), findsOneWidget);
    });
  });

  test('the result can be scrolled clear of AL and SAT', height: 640,
      (tester, app) async {
    await app.orderFund(amountKurus: 10000);
    await app.openFund();
    await app.openSheet('AL');
    await _enter(tester, '100');
    await _tapConfirm(tester);
    expect(find.textContaining('Bekleyen alış'), findsNWidgets(2));
    await tester.drag(
        find.byType(SingleChildScrollView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    final message = tester.getRect(find
        .descendant(
            of: find.byType(SnackBar), matching: find.byType(Material))
        .first);
    for (final label in ['AL', 'SAT']) {
      expect(tester.getRect(find.widgetWithText(FilledButton, label)).bottom,
          lessThanOrEqualTo(message.top),
          reason: label);
    }
  });

  group('sell', () {
    test('all sends exactly the units held', (tester, app) async {
      await app.holdFund();
      await app.openFund();
      await app.openSheet('SAT');
      expect(_text(tester), '1');
      expect(find.text('Son fiyat ₺1,0250 · Elinde 97,560975 pay'),
          findsOneWidget);
      await _tap(tester, 'Tümünü sat');
      expect(_text(tester), '97,560975');
      for (final text in [
        'Yaklaşık tutar', '₺100,00', '₺0,10', //
        'Eline yaklaşık geçecek', '₺99,90', _navAfterThat,
      ]) {
        expect(_inSheet(find.text(text)), findsOneWidget, reason: text);
      }
      expect(find.textContaining('tamamı satılacak'), findsNothing);
      await _tapConfirm(tester);
      expect(app.account.sentFundValues, [97560975]);
      expect(
          find.text('Satış emrin bekliyor: 97,560975 pay. '
              '3 Oca Paz 00.00 fiyatıyla gerçekleşecek.'),
          findsOneWidget);
      await app.jumpTo(nav2);
      expect(app.account.account!.position('DNGE'), isNull);
    });

    test('a rest that could never be sold goes too, and it says so',
        (tester, app) async {
      await app.holdFund();
      await app.openFund();
      await app.openSheet('SAT');
      const note = 'Kalan pay satılamayacak kadar az olurdu. '
          'Bu yüzden 97,560975 payın tamamı satılacak.';
      await _enter(tester, '97,556096');
      expect(find.text(note), findsNothing);
      await _enter(tester, '97,556097');
      expect(find.text(note), findsOneWidget);
      await _tapConfirm(tester);
      expect(app.account.sentFundValues, [97560975]);
    });

    test('part of it, less what waits in another sale', (tester, app) async {
      await app.holdFund();
      await app.orderFund(units: 90000000);
      await app.openFund();
      await app.openSheet('SAT');
      expect(_inSheet(find.text('Satılabilir pay')), findsOneWidget);
      expect(_inSheet(find.text('7,560975')), findsOneWidget);
      await _enter(tester, '7,560976');
      expect(find.text('En çok 7,560975 pay satabilirsin. Daha az pay yaz.'),
          findsOneWidget);
      expect(_enabled(tester, _confirm), isFalse);
      await _enter(tester, '2.5');
      await _tapConfirm(tester);
      expect(app.account.sentFundValues, [2500000]);
    });

    test('nothing, too little and too many decimals are refused',
        (tester, app) async {
      await app.holdFund();
      await app.openFund();
      await app.openSheet('SAT');
      for (final (text, reason) in [
        ('', 'Sıfırdan büyük bir sayı yaz.'),
        ('0,000', 'Sıfırdan büyük bir sayı yaz.'),
        ('0,000001', 'Bu kadar az pay satılamaz. Daha çok pay yaz.'),
        ('1,1234567',
            'Payı 12,345678 gibi yaz; ondalık kısım en çok 6 hanedir.'),
      ]) {
        await _enter(tester, text);
        expect(find.text(reason), findsOneWidget, reason: '"$text"');
        expect(_enabled(tester, _confirm), isFalse);
      }
    });
  });

  group('the sheet explains', () {
    const note = 'Kalan pay satılamayacak kadar az olurdu. '
        'Bu yüzden 97,560975 payın tamamı satılacak.';

    test('a full sale, in sight above the keyboard', height: 640,
        (tester, app) async {
      await app.holdFund();
      await app.openFund();
      await app.openSheet('SAT');
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await _enter(tester, '97,5609');
      await tester.pumpAndSettle();
      final rect = tester.getRect(find.text(note));
      expect(rect.bottom, lessThan(tester.getRect(_confirm).top));
      expect(find.text(note).hitTestable(), findsOneWidget);
    });

    tradingTest('and with large text before the amounts', market: fundMarket,
        textScale: 2, (tester, app) async {
      await app.holdFund();
      await app.openFund();
      await app.openSheet('SAT');
      await _enter(tester, '97,5609');
      await tester.pumpAndSettle();
      expect(tester.getRect(find.text(note)).bottom,
          lessThan(tester.getRect(find.text('Yaklaşık tutar')).top));
    });

    test('cash that another order has set aside', (tester, app) async {
      await app.openFund('KMBR');
      await app.openSheet('AL');
      expect(find.text('Fon emrine ayrılan nakit'), findsNothing);
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      await app.orderFund(amountKurus: 5000000); // DNGE
      await app.openSheet('AL');
      expect(find.text('Fon emrine ayrılan nakit'), findsOneWidget);
      expect(_inSheet(find.text('₺50.050,00')), findsOneWidget);
    });

    tradingTest('a fund without a price: when it comes',
        market: () => fundMarket(tkfnIsNew: true), (tester, app) async {
      await app.openFund('TKFN');
      await app.openSheet('AL');
      const reason = 'Bu fonun şu an fiyatı yok. Sonraki fiyat: '
          '2 Oca Cmt 00.00. Emrini ondan sonra verebilirsin.';
      expect(find.text(reason), findsOneWidget);
      expect(find.textContaining('günlük fiyatla gerçekleşir'), findsNothing);
      expect(_enabled(tester, _confirm), isFalse);
      await _enter(tester, '1,2,3');
      expect(find.text(reason), findsOneWidget);
      await _enter(tester, '100');
      await app.jumpTo(nav1);
      expect(find.text(reason), findsNothing);
      expect(find.text(_navAfterThat), findsOneWidget);
      expect(_enabled(tester, _confirm), isTrue);
    });

    test('that what is left is too little, not to enter more',
        (tester, app) async {
      await app.holdFund();
      await app.orderFund(units: 97560974);
      await app.openFund();
      await app.openSheet('SAT');
      expect(_text(tester), '0,000001');
      expect(
          find.text('Satabileceğin 0,000001 pay, şimdiki fiyattan '
              'satılamayacak kadar az.'),
          findsOneWidget);
      expect(find.textContaining('Daha çok pay yaz'), findsNothing);
      expect(_enabled(tester, _confirm), isFalse);
    });
  });

  group('order', () {
    test('a double tap is one order', (tester, app) async {
      await app.openFund();
      await app.openSheet('AL');
      await tester.tap(_confirm);
      await tester.tap(_confirm);
      await tester.pumpAndSettle();
      expect(app.fundOrders, 1);
      expect(app.account.sentIds, hasLength(1));
      expect(find.byType(FundScreen), findsOneWidget);
    });

    test('that was written but not confirmed is not repeated',
        (tester, app) async {
      await app.openFund();
      await app.openSheet('AL');
      app.account.loseNextResult = true;
      await _tapConfirm(tester);
      expect(find.textContaining('kaydedilemedi'), findsOneWidget);
      await _enter(tester, '200');
      await _tapConfirm(tester);
      expect(app.fundOrders, 1);
      expect(app.account.sentIds.toSet(), hasLength(1));
      // The order as it is, not as it was asked for the second time.
      expect(find.textContaining('Alış emrin bekliyor: ₺100,00.'),
          findsOneWidget);
    });

    test('and filled before the second try: it says that', (tester, app) async {
      await app.openFund();
      await app.openSheet('AL');
      app.account.loseNextResult = true;
      await _tapConfirm(tester);
      app.now = nav1;
      await _tapConfirm(tester);
      expect(find.text('Emrin gerçekleşti.'), findsOneWidget);
      expect(app.trades, 1);
    });

    test('a passing refusal goes at the next tick', (tester, app) async {
      await app.openFund();
      await app.openSheet('AL');
      app.account.refuseNext = TradeError.eventsPending;
      await _tapConfirm(tester);
      expect(find.textContaining('tekrar dene'), findsOneWidget);
      await app.tickAt(noon + 10000);
      expect(find.textContaining('tekrar dene'), findsNothing);
      expect(_enabled(tester, _confirm), isTrue);
    });

    test('dismissed while it runs: the result is still shown',
        (tester, app) async {
      await app.openFund();
      await app.openSheet('AL');
      final hold = app.account.hold = Completer<void>();
      await tester.tap(_confirm);
      await tester.pump();
      expect(_enabled(tester, _confirm), isFalse);
      await tester.tapAt(const Offset(180, 20));
      await tester.pumpAndSettle();
      expect(_confirm, findsNothing);
      hold.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('Alış emrin bekliyor'), findsOneWidget);
      expect(find.byType(FundScreen), findsOneWidget);
    });

    test('closed trading says why and hides the estimate', (tester, app) async {
      await app.openFund();
      await app.openSheet('AL');
      app.account.closeTrading(TradeBlock.dataEnded);
      await tester.pump();
      expect(find.textContaining('İndirilen piyasa verisi bitti.'),
          findsOneWidget);
      expect(find.text(_nextNav), findsNothing);
      expect(_enabled(tester, _confirm), isFalse);
    });
  });

  test('the button stays above the bar and the keyboard', height: 640,
      (tester, app) async {
    tester.view.padding = const FakeViewPadding(bottom: 48);
    tester.view.viewPadding = const FakeViewPadding(bottom: 48);
    await app.openFund();
    await app.openSheet('AL');
    expect(tester.getRect(_confirm).bottom, 576); // 640 - 48 - 16
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    tester.view.padding = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    expect(tester.getRect(_confirm).bottom, 324); // 640 - 300 - 16
    expect(tester.takeException(), isNull);
  });

  test('a rise is green, a fall red', (tester, app) async {
    await _openList(tester);
    Color colorOf(String text) =>
        tester.widget<Text>(find.text(text)).style!.color!;
    expect(colorOf('▲ %0,22'), AppColors.up);
    expect(colorOf('▼ %0,85'), AppColors.down);
  });

  tradingTest('English', market: fundMarket, locale: const Locale('en'),
      (tester, app) async {
    await app.openFund();
    expect(find.text('DNGE · Risk 3/7'), findsOneWidget);
    await app.openSheet('BUY');
    expect(find.text('Buy Denge Karma Fon'), findsOneWidget);
    await _enter(tester, '1000.50');
    expect(find.text('₺1,001.50'), findsOneWidget);
    expect(
        find.text('Your order goes through at the next daily price: '
            'Sat, Jan 2 00:00. You can cancel it until then.'),
        findsOneWidget);
    await _tapConfirm(tester);
    expect(app.account.sentFundValues, [100050]);
    expect(
        find.text('Your buy order is waiting: ₺1,000.50. '
            'It goes through at the price of Sat, Jan 2 00:00.'),
        findsOneWidget);
  });
}
