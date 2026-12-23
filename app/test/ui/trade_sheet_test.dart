import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stockgame/account_controller.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/ui/stock/stock_screen.dart';

import '../support/trading_app.dart';
import '../support/trading_desk.dart' show noon;

const _dataEnded = 'İndirilen piyasa verisi bitti. '
    'İnternete bağlanınca işlem yeniden açılır.';

Finder get _confirm => find.byKey(const ValueKey('trade-confirm'));
Finder get _qtyField => find.byType(TextField);

bool _enabled(WidgetTester tester, Finder button) =>
    tester.widget<ButtonStyleButton>(button).onPressed != null;

String _qty(WidgetTester tester) =>
    tester.widget<TextField>(_qtyField).controller!.text;

Future<void> _enter(WidgetTester tester, String qty) async {
  await tester.enterText(_qtyField, qty);
  await tester.pump();
}

/// Taps the confirm button and waits until the sheet or a message is there.
Future<void> _tapConfirm(WidgetTester tester) async {
  await tester.tap(_confirm);
  await tester.pumpAndSettle();
}

void main() {
  group('buy', () {
    tradingTest('shows the cost before the order', (tester, app) async {
      await app.openStock();
      await app.openSheet('AL');
      expect(find.text('Bulutkuşu Yazılım al'), findsOneWidget);
      expect(find.text('Fiyat ₺42,10 · Elinde 0 adet'), findsOneWidget);
      expect(_qty(tester), '1');
      await _enter(tester, '10');
      for (final text in [
        'Tutar', '₺421,00', //
        'Komisyon (binde 1)', '₺0,42',
        'Toplam', '₺421,42',
        'İşlem sonrası nakit', '₺99.578,58',
        'Portföydeki payı', '%0,4',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }

      await _tapConfirm(tester);
      expect(_confirm, findsNothing);
      expect(find.text('10 adet alındı · fiyat ₺42,10 · toplam ₺421,42'),
          findsOneWidget);
      expect(app.account.account!.cashKurus, 9957858);
      expect(app.account.account!.position('C1')!.qty, 10);

      await app.openSheet('AL');
      expect(find.text('Fiyat ₺42,10 · Elinde 10 adet'), findsOneWidget);
    });

    tradingTest('a double tap is one trade', (tester, app) async {
      await app.openStock();
      await app.openSheet('AL');
      await tester.tap(_confirm);
      await tester.tap(_confirm);
      await tester.pumpAndSettle();
      expect(app.trades, 1);
      expect(app.account.sentIds, hasLength(1));
      expect(find.byType(StockScreen), findsOneWidget);
    });

    tradingTest('the button is off while the order runs', (tester, app) async {
      await app.openStock();
      await app.openSheet('AL');
      final hold = app.account.hold = Completer<void>();
      await tester.tap(_confirm);
      await tester.pump();
      expect(_enabled(tester, _confirm), isFalse);
      expect(tester.widget<TextField>(_qtyField).enabled, isFalse);
      hold.complete();
      await tester.pumpAndSettle();
      expect(_confirm, findsNothing);
      expect(app.trades, 1);
    });

    tradingTest('the message has the price of the trade, not of the preview',
        market: () => tradingMarket(c1: {1: 4230}), (tester, app) async {
      await app.openStock();
      await app.openSheet('AL');
      await _enter(tester, '10');
      expect(find.text('₺421,42'), findsOneWidget);
      // The clock passes a tick that the screen has not drawn yet.
      app.now = noon + 10000;
      await _tapConfirm(tester);
      expect(find.text('10 adet alındı · fiyat ₺42,30 · toplam ₺423,42'),
          findsOneWidget);
    });

    tradingTest('the amounts follow the price while the sheet is open',
        market: () => tradingMarket(c1: {1: 4230}), (tester, app) async {
      await app.openStock();
      await app.openSheet('AL');
      await _enter(tester, '10');
      await app.tickAt(noon + 10000);
      expect(find.text('Fiyat ₺42,30 · Elinde 0 adet'), findsOneWidget);
      expect(find.text('₺42,30'), findsOneWidget); // the stock screen
      expect(find.text('₺423,42'), findsOneWidget);
      expect(find.text('₺99.576,58'), findsOneWidget);
    });

    tradingTest('Max is the most that the cash and the commission allow',
        (tester, app) async {
      await app.openStock();
      await app.openSheet('AL');
      await tester.tap(find.text('En çok'));
      await tester.pump();
      expect(_qty(tester), '2372');
      expect(find.text('₺38,94'), findsOneWidget);
      expect(_enabled(tester, _confirm), isTrue);
      await _enter(tester, '2373');
      expect(
          find.text(
              'Kullanılabilir nakdin yetmiyor. Daha az adet ya da tutar seç.'),
          findsOneWidget);
      expect(_enabled(tester, _confirm), isFalse);
    });

    tradingTest('a price rise can make the quantity too expensive',
        market: () => tradingMarket(c1: {1: 4230}), (tester, app) async {
      await app.openStock();
      await app.openSheet('AL');
      await tester.tap(find.text('En çok'));
      await tester.pump();
      await app.tickAt(noon + 10000);
      expect(_qty(tester), '2372');
      expect(find.textContaining('Kullanılabilir nakdin yetmiyor'),
          findsOneWidget);
      expect(_enabled(tester, _confirm), isFalse);
    });

    tradingTest('cash set aside for a fund order is not spent',
        (tester, app) async {
      expect(
          await app.account.buyFund(
              clientOrderId: 'f', fundId: 'F1', amountKurus: 5000000),
          isA<OrderQueued>());
      await app.openStock();
      await app.openSheet('AL');
      expect(find.text('Fon emrine ayrılan nakit'), findsOneWidget);
      expect(find.text('₺50.050,00'), findsOneWidget);
      await _enter(tester, '10');
      expect(find.text('İşlem sonrası kullanılabilir nakit'), findsOneWidget);
      expect(find.text('₺49.528,58'), findsOneWidget);
      await tester.tap(find.text('En çok'));
      await tester.pump();
      expect(_qty(tester), '1185');
    });
  });

  group('sell', () {
    tradingTest('shows what comes in and sells', (tester, app) async {
      await app.buy(10);
      await app.openStock();
      await app.openSheet('SAT');
      expect(find.text('Bulutkuşu Yazılım sat'), findsOneWidget);
      expect(find.text('Portföydeki payı'), findsNothing);
      await _enter(tester, '3');
      // 126.30 - 0.13
      expect(find.text('Eline geçecek'), findsOneWidget);
      expect(find.text('₺126,17'), findsOneWidget);
      expect(find.text('₺99.704,75'), findsOneWidget);
      await _tapConfirm(tester);
      expect(
          find.text('3 adet satıldı · fiyat ₺42,10 · eline geçen ₺126,17'),
          findsOneWidget);
      expect(app.account.account!.position('C1')!.qty, 7);
    });

    tradingTest('a sheet that closes does not judge the finished order',
        (tester, app) async {
      await app.buy(10);
      await app.openStock();
      await app.openSheet('SAT');
      await tester.tap(find.text('Tümü').last);
      await tester.pump();
      await tester.tap(_confirm);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(app.trades, 2);
      expect(_confirm, findsOneWidget);
      expect(find.text('Elinde bu kadar yok. Daha az adet seç.'), findsNothing);
      expect(find.text('Fiyat ₺42,10 · Elinde 10 adet'), findsOneWidget);
    });

    tradingTest('All is the whole position; then there is nothing to sell',
        (tester, app) async {
      await app.buy(1300);
      await app.openStock();
      expect(find.text('Elinde bu hisseden yok.'), findsNothing);
      await app.openSheet('SAT');
      await tester.tap(find.text('Tümü').last);
      await tester.pump();
      expect(_qty(tester), '1300');
      await _enter(tester, '1301');
      expect(find.text('Elinde bu kadar yok. Daha az adet seç.'),
          findsOneWidget);
      expect(_enabled(tester, _confirm), isFalse);
      await tester.tap(find.text('Tümü').last);
      await tester.pump();
      await _tapConfirm(tester);
      expect(find.textContaining('1.300 adet satıldı'), findsOneWidget);
      expect(find.text('Elinde bu hisseden yok.'), findsOneWidget);
      expect(_enabled(tester, find.widgetWithText(FilledButton, 'SAT')),
          isFalse);
      expect(
          _enabled(tester, find.widgetWithText(FilledButton, 'AL')), isTrue);
    });
  });

  group('concentration', () {
    tradingTest('1 200 shares ask first; no means no', (tester, app) async {
      await app.openStock();
      await app.openSheet('AL');
      await _enter(tester, '1200');
      expect(find.text('%50,5'), findsOneWidget);
      await _tapConfirm(tester);
      expect(find.text('Emin misin?'), findsOneWidget);
      expect(
          find.text('1.200 adet alırsan portföyünün %50,5 kadarı tek hissede '
              'olacak: Bulutkuşu Yazılım.'),
          findsOneWidget);
      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      expect(app.account.sentIds, isEmpty);
      expect(_enabled(tester, _confirm), isTrue);

      await _tapConfirm(tester);
      await tester.tap(find.text('Yine de al'));
      await tester.pumpAndSettle();
      expect(_confirm, findsNothing);
      expect(find.textContaining('1.200 adet alındı'), findsOneWidget);
      expect(app.trades, 1);
    });

    tradingTest('1 100 shares do not', (tester, app) async {
      await app.openStock();
      await app.openSheet('AL');
      await _enter(tester, '1100');
      expect(find.text('%46,3'), findsOneWidget);
      await _tapConfirm(tester);
      expect(find.text('Emin misin?'), findsNothing);
      expect(app.trades, 1);
    });

    tradingTest('nor does a sale', (tester, app) async {
      await app.buy(2000);
      await app.openStock();
      await app.openSheet('SAT');
      await _tapConfirm(tester);
      expect(find.text('Emin misin?'), findsNothing);
      expect(app.trades, 2);
    });
  });

  group('the open warning', () {
    Finder inDialog(Finder f) =>
        find.descendant(of: find.byType(AlertDialog), matching: f);
    Finder goOn() => inDialog(find.widgetWithText(FilledButton, 'Yine de al'));
    const note = 'Bu hisse düşerse portföyünün yarısından fazlası birlikte '
        'düşer.';

    Future<void> ask(WidgetTester tester, TradingApp app, String qty) async {
      await app.openStock();
      await app.openSheet('AL');
      await _enter(tester, qty);
      await _tapConfirm(tester);
      expect(inDialog(find.text(note)), findsOneWidget);
      expect(_enabled(tester, goOn()), isTrue);
    }

    tradingTest('follows the price, also below the limit',
        market: () => tradingMarket(c1: {1: 4300, 2: 4100}),
        (tester, app) async {
      await ask(tester, app, '1200');
      await app.tickAt(noon + 10000);
      // 5 160 000 of 9 994 840
      expect(inDialog(find.textContaining('%51,6')), findsOneWidget);
      expect(inDialog(find.text(note)), findsOneWidget);
      await app.tickAt(noon + 20000);
      // 4 920 000 of 9 995 080
      expect(inDialog(find.textContaining('%49,2')), findsOneWidget);
      expect(inDialog(find.text(note)), findsNothing);
      await tester.tap(goOn());
      await tester.pumpAndSettle();
      expect(app.trades, 1);
    });

    tradingTest('is off with the reason while trading is closed',
        (tester, app) async {
      await ask(tester, app, '1200');
      app.account.closeTrading(TradeBlock.pricesMissing);
      await tester.pump();
      expect(inDialog(find.textContaining('Zarar kes emri olan')),
          findsOneWidget);
      expect(_enabled(tester, goOn()), isFalse);
      app.account.closeTrading(null);
      await tester.pump();
      expect(_enabled(tester, goOn()), isTrue);
      app.account.closeTrading(TradeBlock.dataEnded);
      await tester.pump();
      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(app.trades, 0);
    });

    tradingTest('and when the cash no longer covers the buy',
        market: () => tradingMarket(c1: {1: 4230}), (tester, app) async {
      await ask(tester, app, '2372');
      await app.tickAt(noon + 10000);
      expect(inDialog(find.textContaining('Kullanılabilir nakdin yetmiyor')),
          findsOneWidget);
      expect(_enabled(tester, goOn()), isFalse);
    });
  });

  group('navigation bar of 48 dp', () {
    void bar(WidgetTester tester) {
      tester.view.padding = const FakeViewPadding(bottom: 48);
      tester.view.viewPadding = const FakeViewPadding(bottom: 48);
    }

    tradingTest('sheet, with and without the keyboard', (tester, app) async {
      bar(tester);
      await app.openStock();
      await app.openSheet('AL');
      expect(tester.getRect(_confirm).bottom, 736); // 800 - 48 - 16
      // The keyboard covers the bar; the engine then reports no padding.
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      tester.view.padding = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      expect(tester.getRect(_confirm).bottom, 484); // 800 - 300 - 16
    });

    tradingTest('result message', (tester, app) async {
      bar(tester);
      await app.openStock();
      await app.openSheet('AL');
      await _tapConfirm(tester);
      final box = find.descendant(
          of: find.byType(SnackBar), matching: find.byType(Material));
      expect(tester.getRect(box.first).bottom, lessThanOrEqualTo(752));
    });

    tradingTest('warning', textScale: 2, height: 560, (tester, app) async {
      bar(tester);
      await app.openStock();
      await app.openSheet('AL');
      await _enter(tester, '1200');
      await _tapConfirm(tester);
      final box = find.descendant(
          of: find.byType(AlertDialog), matching: find.byType(Material));
      expect(tester.getRect(box.first).bottom, lessThanOrEqualTo(512));
    });

    tradingTest('AL and SAT', height: 560, (tester, app) async {
      bar(tester);
      await app.openStock();
      await tester.drag(
          find.byType(SingleChildScrollView), const Offset(0, -2000));
      await tester.pumpAndSettle();
      for (final label in ['AL', 'SAT']) {
        expect(
            tester
                .getRect(find.widgetWithText(FilledButton, label))
                .bottom,
            lessThanOrEqualTo(512));
      }
    });
  });

  group('closed', () {
    tradingTest('when the data runs out under the open sheet',
        market: () => tradingMarket(hours: 1), (tester, app) async {
      await app.tickAt(noon + 3590000);
      await app.openStock();
      await app.openSheet('AL');
      expect(_enabled(tester, _confirm), isTrue);
      await app.tickAt(noon + 3600000);
      expect(find.text(_dataEnded), findsOneWidget);
      expect(_enabled(tester, _confirm), isFalse);
    });

    tradingTest('and opens again without a new sheet', (tester, app) async {
      await app.openStock();
      await app.openSheet('AL');
      app.account.closeTrading(TradeBlock.pricesMissing);
      await tester.pump();
      expect(find.textContaining('Zarar kes emri olan'), findsOneWidget);
      expect(_enabled(tester, _confirm), isFalse);
      app.account.closeTrading(null);
      await tester.pump();
      expect(find.textContaining('Zarar kes emri olan'), findsNothing);
      expect(_enabled(tester, _confirm), isTrue);
    });
  });

  group('refused', () {
    for (final error in [
      TradeError.eventsPending,
      TradeError.storage,
      TradeError.clockBehind,
      TradeError.noPrice,
    ]) {
      tradingTest('${error.name}: the same order can be tried again',
          (tester, app) async {
        await app.openStock();
        await app.openSheet('AL');
        app.account.refuseNext = error;
        await _tapConfirm(tester);
        expect(find.textContaining('tekrar dene'), findsOneWidget);
        expect(_enabled(tester, _confirm), isTrue);
        await _tapConfirm(tester);
        expect(_confirm, findsNothing);
        expect(app.trades, 1);
        expect(app.account.sentIds, hasLength(2));
        expect(app.account.sentIds.toSet(), hasLength(1));
      });
    }

    for (final error in [
      TradeError.eventsPending,
      TradeError.clockBehind,
      TradeError.noPrice,
    ]) {
      tradingTest('${error.name}: the reason goes at the next open tick',
          (tester, app) async {
        await app.openStock();
        await app.openSheet('AL');
        app.account.refuseNext = error;
        await _tapConfirm(tester);
        app.account.closeTrading(TradeBlock.pricesMissing);
        await app.tickAt(noon + 10000);
        app.account.closeTrading(null);
        await tester.pump();
        expect(find.textContaining('tekrar dene'), findsOneWidget);
        await app.tickAt(noon + 20000);
        expect(find.textContaining('tekrar dene'), findsNothing);
        expect(_enabled(tester, _confirm), isTrue);
      });
    }

    tradingTest('a failed save stays until the player acts',
        (tester, app) async {
      await app.openStock();
      await app.openSheet('AL');
      app.account.refuseNext = TradeError.storage;
      await _tapConfirm(tester);
      await app.tickAt(noon + 10000);
      expect(find.textContaining('kaydedilemedi'), findsOneWidget);
    });

    tradingTest('a trade that was written but not confirmed is not repeated',
        (tester, app) async {
      await app.openStock();
      await app.openSheet('AL');
      await _enter(tester, '10');
      app.account.loseNextResult = true;
      await _tapConfirm(tester);
      expect(find.textContaining('kaydedilemedi'), findsOneWidget);
      await _enter(tester, '20');
      await _tapConfirm(tester);
      expect(app.trades, 1);
      expect(find.text('10 adet alındı · fiyat ₺42,10 · toplam ₺421,42'),
          findsOneWidget);
    });

    tradingTest('after a changed quantity the same sheet still buys',
        market: () => tradingMarket(c1: {1: 4230}), (tester, app) async {
      await app.openStock();
      await app.openSheet('AL');
      await _enter(tester, '2372');
      await _tapConfirm(tester);
      app.now = noon + 10000; // 2 372 are too expensive by now
      await tester.tap(find.text('Yine de al'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Kullanılabilir nakdin yetmiyor'),
          findsOneWidget);
      expect(app.trades, 0);
      expect(app.account.sentIds, hasLength(1));
      await _enter(tester, '100');
      expect(find.textContaining('Kullanılabilir nakdin yetmiyor'),
          findsNothing);
      await _tapConfirm(tester);
      expect(find.text('100 adet alındı · fiyat ₺42,30 · toplam ₺4.234,23'),
          findsOneWidget);
      expect(app.trades, 1);
    });

    tradingTest('the next sheet is a new order', (tester, app) async {
      await app.openStock();
      for (var i = 0; i < 2; i++) {
        await app.openSheet('AL');
        await _tapConfirm(tester);
      }
      expect(app.trades, 2);
      expect(app.account.sentIds.toSet(), hasLength(2));
    });
  });

  group('dismissed while the order runs', () {
    tradingTest('the result is still shown', (tester, app) async {
      await app.openStock();
      await app.openSheet('AL');
      final hold = app.account.hold = Completer<void>();
      await tester.tap(_confirm);
      await tester.pump();
      await tester.tapAt(const Offset(180, 20));
      await tester.pumpAndSettle();
      expect(_confirm, findsNothing);
      hold.complete();
      await tester.pumpAndSettle();
      expect(find.text('1 adet alındı · fiyat ₺42,10 · toplam ₺42,14'),
          findsOneWidget);
      expect(find.byType(StockScreen), findsOneWidget);
    });

    tradingTest('also when it ends while the sheet slides away',
        (tester, app) async {
      await app.openStock();
      await app.openSheet('AL');
      final hold = app.account.hold = Completer<void>();
      await tester.tap(_confirm);
      await tester.pump();
      await tester.tapAt(const Offset(180, 20));
      await tester.pump(const Duration(milliseconds: 20));
      expect(_confirm, findsOneWidget);
      hold.complete();
      await tester.pumpAndSettle();
      expect(find.byType(StockScreen), findsOneWidget);
      expect(find.textContaining('1 adet alındı'), findsOneWidget);
    });

    tradingTest('and so is a refusal, after leaving the stock',
        (tester, app) async {
      await app.openStock();
      await app.openSheet('AL');
      final hold = app.account.hold = Completer<void>();
      app.account.refuseNext = TradeError.noPrice;
      await tester.tap(_confirm);
      await tester.pump();
      await tester.tapAt(const Offset(180, 20));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(StockScreen), findsNothing);
      hold.complete();
      await tester.pumpAndSettle();
      expect(
          find.text('İşlem yapılmadı. '
              'Şu an fiyat yok. Biraz sonra tekrar dene.'),
          findsOneWidget);
    });
  });

  group('quantity', () {
    tradingTest('the buttons step by one, held by ten', (tester, app) async {
      await app.openStock();
      await app.openSheet('AL');
      final less = find.byKey(const ValueKey('qty-less'));
      final more = find.byKey(const ValueKey('qty-more'));
      Future<void> step(Future<void> action) async {
        await action;
        await tester.pump();
      }

      await step(tester.tap(less)); // off at 1
      expect(_qty(tester), '1');
      await step(tester.tap(more));
      expect(_qty(tester), '2');
      await step(tester.longPress(more));
      expect(_qty(tester), '12');
      await step(tester.tap(less));
      expect(_qty(tester), '11');
      await step(tester.longPress(less));
      expect(_qty(tester), '1');
      await _enter(tester, '2370');
      await step(tester.longPress(more));
      expect(_qty(tester), '2372');
      await step(tester.tap(more));
      expect(_qty(tester), '2372');
    });

    tradingTest('only whole numbers, and none is not an order',
        (tester, app) async {
      await app.openStock();
      await app.openSheet('AL');
      expect(tester.widget<TextField>(_qtyField).keyboardType,
          TextInputType.number);
      await _enter(tester, '-1,5x');
      expect(_qty(tester), '15');
      for (final none in ['', '0']) {
        await _enter(tester, none);
        expect(find.text('Sıfırdan büyük bir sayı yaz.'), findsOneWidget);
        expect(_enabled(tester, _confirm), isFalse);
      }
    });

    tradingTest('a huge number is refused, not a crash',
        market: () => tradingMarket(c1: {0: 100000000}), (tester, app) async {
      await app.openStock();
      await app.openSheet('AL');
      await _enter(tester, '9' * 30);
      expect(find.text('Bu sayı çok büyük. Daha küçük bir sayı yaz.'),
          findsOneWidget);
      expect(_enabled(tester, _confirm), isFalse);
      expect(tester.takeException(), isNull);
    });

    tradingTest('the keyboard does not cover the button', height: 640,
        (tester, app) async {
      await app.openStock();
      await app.openSheet('AL');
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      expect(tester.getRect(_confirm).bottom, lessThanOrEqualTo(340));
      expect(tester.getRect(_confirm).top, greaterThan(0));
      expect(tester.takeException(), isNull);
      await _tapConfirm(tester);
      expect(app.trades, 1);
    });
  });

  tradingTest('English', locale: const Locale('en'), (tester, app) async {
    await app.openStock();
    await app.openSheet('BUY');
    expect(find.text('Buy Bulutkuşu Yazılım'), findsOneWidget);
    await _enter(tester, '1200');
    expect(find.text('Price ₺42.10 · You own 0'), findsOneWidget);
    expect(find.text('₺50,570.52'), findsOneWidget);
    expect(find.text('50.5%'), findsOneWidget);
    await _tapConfirm(tester);
    expect(
        find.text('If you buy 1,200, 50.5% of your portfolio will be in one '
            'stock: Bulutkuşu Yazılım.'),
        findsOneWidget);
    await tester.tap(find.text('Buy anyway'));
    await tester.pumpAndSettle();
    expect(find.text('Bought 1,200 · price ₺42.10 · total ₺50,570.52'),
        findsOneWidget);
  });
}
