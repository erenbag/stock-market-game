import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/ui/stock/stock_screen.dart';

import '../support/lesson_bundle.dart';
import '../support/trading_app.dart';
import '../support/trading_desk.dart' show noon;

Finder get _popup => find.byType(AlertDialog);
Finder _title(String title) =>
    find.descendant(of: _popup, matching: find.text(title));

const _tradeConfirm = ValueKey('trade-confirm');

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _later(WidgetTester tester) =>
    _tap(tester, find.text('Şimdi değil'));

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

/// Marks the pop-ups of [ids] as seen without showing them.
Future<void> _seen(TradingApp app, List<String> ids) async {
  for (final id in ids) {
    expect(await app.account.markPopupSeen(id), isTrue);
  }
  await app.tester.pump();
}

Future<void> _buyInSheet(WidgetTester tester, TradingApp app,
    {String qty = '1'}) async {
  await app.openSheet('AL');
  await tester.enterText(find.byType(TextField), qty);
  await tester.pump();
  await _tap(tester, find.byKey(_tradeConfirm));
}

void _popupTest(
  String name,
  Future<void> Function(WidgetTester tester, TradingApp app) body, {
  MarketSnapshot Function() market = tradingMarket,
  bool onFile = false,
  bool offline = false,
  LessonBundle? bundle,
}) =>
    tradingTest(name, body,
        market: market, onFile: onFile, offline: offline, bundle: bundle, lessonPopups: true);

void main() {
  _popupTest('the first stock screen offers al-sat', (tester, app) async {
    expect(_popup, findsNothing);
    await app.openStock();
    expect(_title('Al-sat'), findsOneWidget);
    expect(
        find.text('Hisse alınca bir şirketin küçük bir parçasına sahip '
            'olursun.'),
        findsOneWidget);
    expect(find.text('Dersi aç'), findsOneWidget);
    // It is not marked before the player has answered.
    expect(app.account.progress!.popupsSeen, isEmpty);
    await _later(tester);
    expect(_popup, findsNothing);
    expect(app.account.progress!.popupsSeen, {'al-sat'});
    await _back(tester);
    await app.openStock('C2');
    expect(_popup, findsNothing);
  });

  _popupTest('"not now" is for good, also after a restart', onFile: true,
      (tester, app) async {
    await app.openStock();
    await _later(tester);
    await app.restart();
    await app.openStock();
    expect(_popup, findsNothing);
  });

  _popupTest('open shows the lesson and counts as seen', (tester, app) async {
    await app.openStock();
    await _tap(tester, find.text('Dersi aç'));
    expect(_popup, findsNothing);
    expect(find.text('Mini görev', skipOffstage: false), findsOneWidget);
    expect(app.account.progress!.popupsSeen, {'al-sat'});
    await _back(tester);
    expect(find.text('Bulutkuşu Yazılım'), findsOneWidget);
    expect(_popup, findsNothing);
  });

  _popupTest('the back button counts as not now', (tester, app) async {
    await app.openStock();
    await _back(tester);
    expect(_popup, findsNothing);
    expect(app.account.progress!.popupsSeen, {'al-sat'});
  });

  _popupTest('a completed lesson is not offered', (tester, app) async {
    expect(await app.account.completeLesson('al-sat'), isTrue);
    await app.openStock();
    expect(_popup, findsNothing);
  });

  _popupTest('nothing before the account is loaded; the next opening offers it',
      offline: true, (tester, app) async {
    // Prices, but no server time yet: the ledger stays closed.
    app.connect();
    app.source.clock.synced = false;
    await app.market.refreshNow();
    await app.account.idle;
    await app.openStock();
    expect(find.text('Bulutkuşu Yazılım'), findsOneWidget);
    expect(app.account.progress, isNull);
    expect(_popup, findsNothing);
    app.source.clock.synced = true;
    await app.market.refreshNow();
    await app.account.idle;
    await tester.pumpAndSettle();
    expect(app.account.progress, isNotNull);
    expect(_popup, findsNothing);
    await _back(tester);
    await app.openStock();
    expect(_title('Al-sat'), findsOneWidget);
    await _later(tester);
  });

  group('a trade', () {
    _popupTest('the first one offers komisyon once the sheet is closed',
        (tester, app) async {
      await _seen(app, ['al-sat']);
      await app.openStock();
      await app.openSheet('AL');
      expect(_popup, findsNothing);
      final hold = app.account.hold = Completer<void>();
      await tester.tap(find.byKey(_tradeConfirm));
      await tester.pumpAndSettle();
      expect(_popup, findsNothing);
      hold.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(_tradeConfirm), findsNothing);
      expect(_title('Komisyon'), findsOneWidget);
      await _later(tester);
      await _buyInSheet(tester, app);
      expect(_popup, findsNothing);
    });

    _popupTest('a refused one does not', (tester, app) async {
      await _seen(app, ['al-sat']);
      await app.openStock();
      await app.openSheet('AL');
      app.account.refuseNext = TradeError.insufficientCash;
      await _tap(tester, find.byKey(_tradeConfirm));
      await _back(tester);
      expect(_popup, findsNothing);
    });

    _popupTest('a result that comes with another sheet open waits for it',
        (tester, app) async {
      await _seen(app, ['al-sat']);
      await app.openStock();
      await app.openSheet('AL');
      final hold = app.account.hold = Completer<void>();
      await tester.tap(find.byKey(_tradeConfirm));
      await tester.pump();
      await _back(tester);
      await app.openSheet('AL');
      hold.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(_tradeConfirm), findsOneWidget);
      expect(_popup, findsNothing);
      await _back(tester);
      expect(_title('Komisyon'), findsOneWidget);
      await _later(tester);
    });

    for (final (time, leaving) in [
      ('after the player has left', false),
      ('while the screen slides away', true),
    ]) {
      _popupTest('a result that comes $time is offered at the next opening',
          (tester, app) async {
        await _seen(app, ['al-sat']);
        await app.openStock();
        await app.openSheet('AL');
        final hold = app.account.hold = Completer<void>();
        await tester.tap(find.byKey(_tradeConfirm));
        await tester.pump();
        await _back(tester); // the sheet
        await tester.binding.handlePopRoute();
        await tester.pump();
        if (leaving) {
          await tester.pump(const Duration(milliseconds: 50));
        } else {
          await tester.pumpAndSettle();
        }
        expect(find.byType(StockScreen),
            leaving ? findsOneWidget : findsNothing);
        hold.complete();
        await tester.pump();
        await app.account.idle;
        expect(find.byType(StockScreen),
            leaving ? findsOneWidget : findsNothing);
        await tester.pumpAndSettle();
        expect(app.trades, 1);
        expect(_popup, findsNothing);
        await app.openStock();
        expect(_title('Komisyon'), findsOneWidget);
        await _later(tester);
      });
    }

    final counting = LessonBundle();
    _popupTest('a covered screen does not read the lesson yet',
        bundle: counting, (tester, app) async {
      await _seen(app, ['al-sat']);
      await app.openStock();
      await _buyInSheet(tester, app, qty: '1200');
      await _tap(tester, find.text('Vazgeç'));
      expect(counting.asked, isEmpty);
      await _back(tester);
      expect(counting.asked, ['parayi-bolmek']);
      await _later(tester);
    });

    _popupTest('a broken lesson does not hold up the one behind it',
        bundle: LessonBundle(broken: {'komisyon'}), (tester, app) async {
      await app.openStock();
      await _later(tester); // al-sat
      await _buyInSheet(tester, app);
      await _buyInSheet(tester, app, qty: '1200');
      await _tap(tester, find.text('Yine de al'));
      expect(_popup, findsNothing);
      await _back(tester);
      await app.openStock();
      expect(_title('Parayı bölmek'), findsOneWidget);
      await _later(tester);
    });

    _popupTest('one per opening: the other comes at the next one',
        (tester, app) async {
      await app.openStock();
      await _later(tester); // al-sat
      await _buyInSheet(tester, app);
      expect(_popup, findsNothing);
      await _back(tester);
      await app.openStock();
      expect(_title('Komisyon'), findsOneWidget);
      await _later(tester);
    });

    _popupTest('after the question parayi-bolmek and komisyon, one at a time',
        (tester, app) async {
      await _seen(app, ['al-sat']);
      await app.openStock();
      await _buyInSheet(tester, app, qty: '1200');
      expect(find.text('Emin misin?'), findsOneWidget);
      await _tap(tester, find.text('Yine de al'));
      expect(_popup, findsOneWidget);
      expect(_title('Komisyon'), findsOneWidget);
      await _later(tester);
      expect(_popup, findsNothing);
      await _back(tester);
      await app.openStock();
      expect(_title('Parayı bölmek'), findsOneWidget);
      await _later(tester);
      await _back(tester);
      await app.openStock();
      expect(_popup, findsNothing);
    });

    _popupTest('also when the answer to the question was no',
        (tester, app) async {
      await _seen(app, ['al-sat']);
      await app.openStock();
      await _buyInSheet(tester, app, qty: '1200');
      await _tap(tester, find.text('Vazgeç'));
      expect(find.byKey(_tradeConfirm), findsOneWidget);
      expect(_popup, findsNothing);
      await _back(tester);
      expect(_title('Parayı bölmek'), findsOneWidget);
      await _later(tester);
    });

    _popupTest('more of a stock that has fallen offers tuzak-ucuzladi',
        market: () => tradingMarket(c1: {2: 4000}), (tester, app) async {
      await _seen(app, ['al-sat', 'komisyon']);
      await app.buy(10);
      await app.openStock();
      // The price has not changed: only the commission is lost.
      await _buyInSheet(tester, app);
      expect(_popup, findsNothing);
      await app.tickAt(noon + 20000);
      await _buyInSheet(tester, app);
      expect(_title('Tuzak: “Ucuzladı”'), findsOneWidget);
      await _later(tester);
    });

    _popupTest('a sale of it does not',
        market: () => tradingMarket(c1: {2: 4000}), (tester, app) async {
      await _seen(app, ['al-sat', 'komisyon']);
      await app.buy(10);
      await app.openStock();
      await app.tickAt(noon + 20000);
      await app.openSheet('SAT');
      await _tap(tester, find.byKey(_tradeConfirm));
      expect(find.textContaining('1 adet satıldı'), findsOneWidget);
      expect(_popup, findsNothing);
    });
  });

  final slow = LessonBundle();
  _popupTest('a sheet opened while the lesson is read is not covered',
      bundle: slow, (tester, app) async {
    slow.gates['al-sat'] = Completer<void>();
    await app.openStock();
    expect(slow.asked, ['al-sat']);
    await app.openSheet('AL');
    slow.gates['al-sat']!.complete();
    await tester.pumpAndSettle();
    expect(_popup, findsNothing);
    await _back(tester);
    expect(_title('Al-sat'), findsOneWidget);
    await _later(tester);
  });

  _popupTest('a fund order that ends after the player has left is offered too',
      market: fundMarket, (tester, app) async {
    await _seen(app, ['al-sat']);
    await app.openFund();
    await app.openSheet('AL');
    final hold = app.account.hold = Completer<void>();
    await tester.tap(find.byKey(const ValueKey('fund-confirm')));
    await tester.pump();
    await _back(tester);
    await _back(tester);
    hold.complete();
    await tester.pumpAndSettle();
    expect(app.fundOrders, 1);
    await app.openStock();
    expect(_title('Emir türleri'), findsOneWidget);
    await _later(tester);
  });

  _popupTest('the fund list offers fon-ve-risk, the first order emir-turleri',
      market: fundMarket, (tester, app) async {
    await _tap(tester, find.bySemanticsLabel('Monitör'));
    expect(_popup, findsNothing);
    await _tap(tester, find.text('Fon'));
    expect(_title('Fon ve risk değeri'), findsOneWidget);
    await _later(tester);
    await _tap(tester, find.text('Hisse'));
    await _tap(tester, find.text('Fon'));
    expect(_popup, findsNothing);
    await app.openFund();
    expect(_popup, findsNothing);
    await app.openSheet('AL');
    await _tap(tester, find.byKey(const ValueKey('fund-confirm')));
    expect(_title('Emir türleri'), findsOneWidget);
    await _later(tester);
  });

  group('the first dividend offers temettu', () {
    MarketSnapshot market() => tradingMarket(dividends: const [
          DividendRecord(
              companyId: 'C1',
              announceMs: noon - 86400000,
              exMs: noon + 60000,
              amountPerShareKurus: 85),
        ]);

    _popupTest('in the office', market: market, (tester, app) async {
      await app.buy(10);
      expect(_popup, findsNothing);
      await app.jumpTo(noon + 60000);
      await tester.pumpAndSettle();
      expect(app.account.hasDividend, isTrue);
      expect(_title('Temettü'), findsOneWidget);
      await _later(tester);
      await app.jumpTo(noon + 120000);
      expect(_popup, findsNothing);
    });

    _popupTest('or on the way back to it', market: market,
        (tester, app) async {
      await _seen(app, ['al-sat']);
      await app.buy(10);
      await app.openStock();
      await app.jumpTo(noon + 60000);
      await tester.pumpAndSettle();
      expect(app.account.hasDividend, isTrue);
      expect(_popup, findsNothing);
      await _back(tester);
      expect(_title('Temettü'), findsOneWidget);
      await _later(tester);
    });
  });
}
