import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stockgame/account_controller.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/ui/monitor/monitor_screen.dart';

import '../support/trading_app.dart';
import '../support/trading_desk.dart' show noon;

Finder get _confirm => find.byKey(const ValueKey('stop-confirm'));
Finder get _cancel => find.byKey(const ValueKey('stop-cancel'));
Finder get _sheet => find.byType(BottomSheet);
Finder get _price => find.byType(TextField).first;
Finder get _qty => find.byType(TextField).last;

const _replaceNote = 'Değiştirmek için bu emri iptal et, sonra yenisini koy. '
    'Yenisini koyana kadar bu hissede zarar kes olmaz.';

bool _enabled(WidgetTester tester, Finder button) =>
    tester.widget<ButtonStyleButton>(button).onPressed != null;

String _text(WidgetTester tester, Finder field) =>
    tester.widget<TextField>(field).controller!.text;

Future<void> _enter(WidgetTester tester, Finder field, String text) async {
  await tester.enterText(field, text);
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, Finder button) async {
  await tester.tap(button);
  await tester.pumpAndSettle();
}

Future<void> _open(WidgetTester tester, TradingApp app) async {
  await app.openPortfolio();
  await _reopen(tester);
}

Future<void> _reopen(WidgetTester tester) async {
  final button = find.byKey(const ValueKey('stop-C1'));
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await _tap(tester, button);
}

void main() {
  /// 42.10, then 45.00 for five ticks, then 39.50.
  void test(String name, Future<void> Function(WidgetTester, TradingApp) body,
          {double height = 800, Locale locale = const Locale('tr')}) =>
      tradingTest(name, body,
          height: height,
          locale: locale,
          market: () => tradingMarket(c1: {
                for (var i = 1; i < 6; i++) i: 4500,
                for (var i = 6; i < 4 * 360; i++) i: 3950,
              }));

  group('placing', () {
    test('says what will happen and places the order', (tester, app) async {
      await app.buy(500);
      await app.tickAt(noon + 10000);
      await _open(tester, app);
      expect(_text(tester, _price), '40,50'); // 10 % below, to 10 kurus
      expect(_text(tester, _qty), '500');
      await _enter(tester, _price, '40');
      for (final text in [
        'Zarar kes · Bulutkuşu Yazılım',
        'Fiyat ₺45,00 · Elinde 500 adet',
        'Fiyat buraya inince sat',
        '▼ %11,11',
        'Fiyat bu düzeye ya da altına inince hisseler o anki piyasa '
            'fiyatından satılır. Satış fiyatı bu düzeyden düşük olabilir.',
        'Büyük bir haberde fiyat birden düşerse satış daha düşük fiyattan '
            'olabilir.',
        'Uygulama kapalıyken de geçerlidir: satış, uygulamayı bir sonraki '
            'açışında hesabına işlenir.',
        'Emir tetiklenince elindeki hisselerden en çok 500 adet satılır. '
            'Yeni hisse alman bu sayıyı artırmaz.',
      ]) {
        expect(find.descendant(of: _sheet, matching: find.text(text)),
            findsOneWidget,
            reason: text);
      }
      await _tap(tester, _confirm);
      expect(_sheet, findsNothing);
      expect(
          find.text('Zarar kes kondu: ₺40,00, 500 adet.'), findsOneWidget);
      expect(find.text('Zarar kes ₺40,00 · 500 adet'), findsOneWidget);
      final order = app.account.account!.activeStops.single;
      expect((order.triggerPriceKurus, order.qty), (4000, 500));
    });

    test('the buttons change price and quantity', (tester, app) async {
      await app.buy(20);
      await _open(tester, app);
      expect(_text(tester, _price), '37,80');
      await _tap(tester, find.byKey(const ValueKey('price-less')));
      expect(_text(tester, _price), '37,70');
      await tester.longPress(find.byKey(const ValueKey('price-more')));
      await tester.pumpAndSettle();
      expect(_text(tester, _price), '38,70');
      await _enter(tester, _price, '42,05');
      await _tap(tester, find.byKey(const ValueKey('price-more')));
      expect(_text(tester, _price), '42,09'); // stays below 42.10
      expect(
          tester
              .widget<TextField>(_price)
              .controller!
              .selection
              .isCollapsed,
          isTrue);
      await _enter(tester, _price, '0,05');
      await _tap(tester, find.byKey(const ValueKey('price-less')));
      expect(_text(tester, _price), '0,01');
      await _enter(tester, _qty, '5');
      expect(find.textContaining('en çok 5 adet satılır.'), findsOneWidget);
      await _tap(tester, find.text('Tümü'));
      expect(_text(tester, _qty), '20');
    });

    test('refuses what the ledger would', (tester, app) async {
      await app.buy(10);
      await _open(tester, app);
      for (final (price, qty, reason) in [
        ('42,10', '10', 'Zarar kes fiyatı şimdiki fiyattan düşük olmalı. '
            'Daha düşük bir fiyat yaz.'),
        ('', '10', 'Sıfırdan büyük bir sayı yaz.'),
        ('0', '10', 'Sıfırdan büyük bir sayı yaz.'),
        ('40,005', '10', 'Fiyatı 40,50 gibi yaz; kuruş en çok 2 hanedir.'),
        ('9' * 20, '10', 'Bu sayı çok büyük. Daha küçük bir sayı yaz.'),
        ('40', '11', 'Elinde bu kadar yok. Daha az adet seç.'),
        ('40', '', 'Sıfırdan büyük bir sayı yaz.'),
      ]) {
        await _enter(tester, _price, price);
        await _enter(tester, _qty, qty);
        expect(find.text(reason), findsOneWidget, reason: '"$price" "$qty"');
        expect(_enabled(tester, _confirm), isFalse);
      }
      for (final price in ['40,09', '40.09']) {
        await _enter(tester, _qty, '10');
        await _enter(tester, _price, price);
        expect(_enabled(tester, _confirm), isTrue);
      }
    });

    test('follows a price that falls below the level', (tester, app) async {
      await app.buy(10);
      await app.tickAt(noon + 10000);
      await _open(tester, app);
      await _enter(tester, _price, '44');
      expect(_enabled(tester, _confirm), isTrue);
      await app.tickAt(noon + 60000);
      expect(find.text('Fiyat ₺39,50 · Elinde 10 adet'), findsOneWidget);
      expect(find.textContaining('şimdiki fiyattan düşük olmalı'),
          findsOneWidget);
      expect(_enabled(tester, _confirm), isFalse);
    });

    test('a double tap is one order', (tester, app) async {
      await app.buy(10);
      await _open(tester, app);
      await tester.tap(_confirm);
      await tester.tap(_confirm);
      await tester.pumpAndSettle();
      expect(app.stops, 1);
      expect(app.account.sentIds, hasLength(1));
      expect(find.byType(MonitorScreen), findsOneWidget);
    });

    test('written but not confirmed: the same order, not a second one',
        (tester, app) async {
      await app.buy(10);
      await _open(tester, app);
      app.account.loseNextResult = true;
      await _tap(tester, _confirm);
      expect(find.textContaining('kaydedilemedi'), findsOneWidget);
      expect(_enabled(tester, _confirm), isTrue);
      await _tap(tester, _confirm);
      expect(app.stops, 1);
      expect(app.account.sentIds.toSet(), hasLength(1));
      expect(find.text('Zarar kes kondu: ₺37,80, 10 adet.'), findsOneWidget);
    });

    test('dismissed while it runs: the result is still shown',
        (tester, app) async {
      await app.buy(10);
      await _open(tester, app);
      final hold = app.account.hold = Completer<void>();
      await tester.tap(_confirm);
      await tester.pump();
      expect(_enabled(tester, _confirm), isFalse);
      await tester.tapAt(const Offset(180, 20));
      await tester.pumpAndSettle();
      expect(_sheet, findsNothing);
      hold.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('Zarar kes kondu'), findsOneWidget);
      expect(find.byType(MonitorScreen), findsOneWidget);
    });

    test('closed trading says why', (tester, app) async {
      await app.buy(10);
      await _open(tester, app);
      app.account.closeTrading(TradeBlock.dataEnded);
      await tester.pump();
      expect(
          find.descendant(
              of: _sheet,
              matching: find.textContaining('İndirilen piyasa verisi bitti.')),
          findsOneWidget);
      expect(_enabled(tester, _confirm), isFalse);
    });

    test('the button stays above the bar and the keyboard', height: 640,
        (tester, app) async {
      await app.buy(10);
      await _open(tester, app);
      tester.view.padding = const FakeViewPadding(bottom: 48);
      tester.view.viewPadding = const FakeViewPadding(bottom: 48);
      await tester.pumpAndSettle();
      expect(tester.getRect(_confirm).bottom, 576); // 640 - 48 - 16
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      tester.view.padding = FakeViewPadding.zero;
      await _enter(tester, _price, '99');
      await tester.pumpAndSettle();
      expect(tester.getRect(_confirm).bottom, 324); // 640 - 300 - 16
      expect(find.textContaining('düşük olmalı').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('the order that is there', () {
    test('is shown and cancelled; then a new one can be placed',
        (tester, app) async {
      await app.buy(10);
      await app.stop(4, 4000);
      await _open(tester, app);
      expect(find.byType(TextField), findsNothing);
      expect(_confirm, findsNothing);
      for (final text in [
        'Zarar kes fiyatı', '₺40,00', '▼ %4,99', '4', //
        'Emir tetiklenince elindeki hisselerden en çok 4 adet satılır. '
            'Yeni hisse alman bu sayıyı artırmaz.',
        _replaceNote,
      ]) {
        expect(find.descendant(of: _sheet, matching: find.text(text)),
            findsOneWidget,
            reason: text);
      }
      await tester.tap(_cancel);
      await tester.tap(_cancel);
      await tester.pumpAndSettle();
      expect(_sheet, findsNothing);
      expect(find.text('Zarar kes iptal edildi.'), findsOneWidget);
      expect(app.account.account!.activeStops, isEmpty);
      await _reopen(tester);
      await _tap(tester, _confirm);
      expect(app.account.account!.activeStops.single.qty, 10);
    });

    test('after a partial sale it says what is held and what can be sold',
        (tester, app) async {
      await app.buy(10);
      await app.stop(10, 4000);
      await app.account.tradeStock(
          clientOrderId: 's', companyId: 'C1', side: TradeSide.sell, qty: 7);
      await _open(tester, app);
      expect(find.text('Fiyat ₺42,10 · Elinde 3 adet'), findsOneWidget);
      const note = 'Emir tetiklenince elindeki hisselerden en çok 10 adet '
          'satılır. Yeni hisse alman bu sayıyı artırmaz.';
      expect(find.text(note), findsOneWidget);
      await app.buy(20);
      expect(find.text('Fiyat ₺42,10 · Elinde 23 adet'), findsOneWidget);
      expect(find.text(note), findsOneWidget);
      await app.tickAt(noon + 60000);
      expect(app.account.account!.position('C1')!.qty, 13);
    });

    test('fires under the open sheet', (tester, app) async {
      await app.buy(10);
      await app.stop(10, 4000);
      await _open(tester, app);
      await app.tickAt(noon + 60000);
      expect(
          find.text("Zarar kes çalıştı ve satış yapıldı. Ayrıntısı Son "
              "hareketler'de."),
          findsOneWidget);
      expect(_enabled(tester, _cancel), isFalse);
      expect(find.text('Zarar kes fiyatı'), findsOneWidget);
      expect(find.text('Şimdiki fiyattan'), findsNothing);
      expect(find.textContaining('Fiyat bu düzeye'), findsNothing);
      expect(find.textContaining('Uygulama kapalıyken'), findsNothing);
      expect(find.textContaining('Emir tetiklenince'), findsNothing);
      expect(find.text(_replaceNote), findsNothing);
    });

    test('fires before the cancellation reaches it', (tester, app) async {
      await app.buy(10);
      await app.stop(10, 4000);
      await _open(tester, app);
      app.now = noon + 60000; // the screen has not noticed yet
      await _tap(tester, _cancel);
      expect(find.textContaining('Zarar kes çalıştı'), findsOneWidget);
      expect(find.text('Zarar kes iptal edildi.'), findsNothing);
      expect(app.trades, 2);
    });

    test('a cancellation that failed can be tried again', (tester, app) async {
      await app.buy(10);
      await app.stop(10, 4000);
      await _open(tester, app);
      app.account.refuseNext = TradeError.storage;
      await _tap(tester, _cancel);
      expect(find.textContaining('kaydedilemedi'), findsOneWidget);
      await _tap(tester, _cancel);
      expect(find.text('Zarar kes iptal edildi.'), findsOneWidget);
    });
  });

  group('selling everything', () {
    const note = 'Elindeki hisselerin tamamını satınca bu hissedeki zarar kes '
        'emri iptal olur.';

    test('says that the stop goes too', (tester, app) async {
      await app.buy(10);
      await app.stop(4, 4000);
      await app.openStock();
      await app.openSheet('SAT');
      expect(find.text(note), findsNothing);
      await _enter(tester, _qty, '9');
      expect(find.text(note), findsNothing);
      await _enter(tester, _qty, '10');
      expect(find.text(note), findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('trade-confirm')));
      expect(app.account.account!.activeStops, isEmpty);
    });

    test('but only if there is one', (tester, app) async {
      await app.buy(10);
      await app.openStock();
      await app.openSheet('SAT');
      await _enter(tester, _qty, '10');
      expect(find.text(note), findsNothing);
      await _tap(tester, find.byType(CloseButton));
      await app.stop(4, 4000);
      await app.openSheet('AL');
      await _enter(tester, _qty, '10');
      expect(find.text(note), findsNothing);
    });
  });

  test('English', locale: const Locale('en'), (tester, app) async {
    await app.buy(10);
    await _open(tester, app);
    expect(find.text('Stop-loss · Bulutkuşu Yazılım'), findsOneWidget);
    await _enter(tester, _price, '40.50');
    expect(find.text('▼ 3.80%'), findsOneWidget);
    await _tap(tester, _confirm);
    expect(find.text('Stop-loss set: ₺40.50, 10 shares.'), findsOneWidget);
    expect(find.text('Stop-loss ₺40.50 · 10 shares'), findsOneWidget);
  });
}
