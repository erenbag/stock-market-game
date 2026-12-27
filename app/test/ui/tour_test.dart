import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stockgame/account_controller.dart';
import 'package:stockgame/data/market_repository.dart';
import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/domain/account.dart';

import '../support/away_market.dart';
import '../support/reset_market.dart';
import '../support/roboto.dart';
import '../support/tour_steps.dart';
import '../support/trading_app.dart';
import '../support/trading_desk.dart' show nav1, noon;

Finder get _window => find.byType(AlertDialog);
// The screen below a sheet keeps the place of its own.
final _skip = find.text('Turu geç').hitTestable();
final _ok = find.text('Tamam').hitTestable();

/// A new player: level 1, no pop-up seen, no tour.
void _tourTest(
  String name,
  Future<void> Function(WidgetTester tester, TradingApp app) body, {
  MarketSnapshot Function() market = tradingMarket,
  bool onFile = false,
  bool offline = false,
  double textScale = 1,
  double height = 800,
  Locale locale = const Locale('tr'),
}) =>
    tradingTest(name, body,
        market: market,
        onFile: onFile,
        offline: offline,
        textScale: textScale,
        height: height,
        locale: locale,
        startLevel: 1,
        lessonPopups: true,
        tour: true);

void main() {
  setUpAll(loadRoboto);

  _tourTest('from the office to a real purchase', onFile: true,
      (tester, app) async {
    await tester.pumpAndSettle();
    expectStep(tourOffice);
    await app.touch(tourMonitor);
    expectStep(tourMarket);
    await app.touch(tourRow);
    expectStep(tourStock);
    await app.touch(find.text('AL'));
    expectStep(tourBuy);
    expect(find.widgetWithText(TextField, '1'), findsOneWidget);
    expect(app.setting('tour_done'), isNull);
    await app.touch(tourConfirm);

    expectStep(tourDone, button: 'Tamam');
    expect(_skip, findsNothing);
    expect(find.text('1 adet alındı · fiyat ₺42,10 · toplam ₺42,14'),
        findsOneWidget);
    // 100,000.00 - 42.10 - 0.04
    expect(app.account.account!.cashKurus, 9995786);
    expect(app.trades, 1);
    expect(app.setting('tour_done'), '1');
    expect(_window, findsNothing);
    await app.touch(_ok);
    expectStep(null);

    await app.restart();
    await tester.pumpAndSettle();
    expectStep(null);
  });

  _tourTest('skipped in the office: no tour, no trade, no warning',
      onFile: true, (tester, app) async {
    await app.touch(_skip);
    expectStep(null);
    expect(_window, findsNothing);
    expect(app.trades, 0);
    expect(app.setting('tour_done'), '1');
    await app.touch(tourMonitor);
    expectStep(null);
    await app.restart();
    await tester.pumpAndSettle();
    expectStep(null);
    expect(_window, findsNothing);
  });

  _tourTest('skipped in the sheet, which stays open', (tester, app) async {
    await app.tourToSheet();
    await app.touch(_skip);
    expectStep(null);
    expect(find.byType(BottomSheet), findsOneWidget);
    await app.touch(tourConfirm);
    expect(app.trades, 1);
    expectStep(null);
    expect(find.text(guestTitle), findsOneWidget);
  });

  _tourTest('follows the player back', (tester, app) async {
    await app.tourToSheet();
    await app.back();
    expectStep(tourStock);
    // Beside the sheet, as without the tour.
    await app.touch(find.text('AL'));
    await tester.tapAt(const Offset(180, 260));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expectStep(tourStock);
    await app.back();
    expectStep(tourMarket);
    await app.back();
    expectStep(tourOffice);
    await app.touch(find.text('Profil'));
    expectStep(null);
    await app.touch(find.text('Ofis'));
    expectStep(tourOffice);
  });

  _tourTest('waits for the market, first start offline', offline: true,
      (tester, app) async {
    await tester.pumpAndSettle();
    expectStep(null);
    app.connect();
    await app.market.refreshNow();
    await app.account.idle;
    await tester.pumpAndSettle();
    expectStep(tourOffice);
  });

  _tourTest('data that comes later starts it on the screen that is open',
      offline: true, (tester, app) async {
    await app.touch(tourMonitor);
    expectStep(null);
    app.connect();
    await app.market.refreshNow();
    await app.account.idle;
    await tester.pumpAndSettle();
    expectStep(tourMarket);
  });

  _tourTest('does not start when nothing can be bought', onFile: true,
      (tester, app) async {
    app.now = noon + 4 * awayHour; // the data ends here
    await app.restart();
    await tester.pumpAndSettle();
    expect(app.account.tradeBlock(app.now), TradeBlock.dataEnded);
    expectStep(null);
    app.now = noon + 4 * awayHour - 10000;
    await app.restart();
    await tester.pumpAndSettle();
    expectStep(tourOffice);
  });

  _tourTest('starting under an open sheet it covers nothing', onFile: true,
      (tester, app) async {
    app.now = noon + 4 * awayHour;
    await app.restart();
    await app.openStock();
    await app.touch(find.text('Şimdi değil'));
    await app.openSheet('AL');
    app.source
      ..cached = tradingMarket(hours: 8)
      ..results.add(RefreshResult.updated);
    await app.market.refreshNow();
    await app.account.idle;
    await tester.pumpAndSettle();
    expect(app.account.canTrade(app.now), isTrue);
    expectStep(null);
    await app.back();
    expectStep(tourStock);
  });

  tradingTest('a new level waits for it', startLevel: 2, levelUp: true,
      tour: true, (tester, app) async {
    await tester.pumpAndSettle();
    expectStep(tourOffice);
    expect(_window, findsNothing);
    await app.touch(_skip);
    expect(find.text('2. seviyeye geçtin'), findsOneWidget);
  });

  _tourTest('starts over after the app was closed', onFile: true,
      (tester, app) async {
    await app.tourToSheet();
    await app.restart();
    await tester.pumpAndSettle();
    expectStep(tourOffice);
    expect(app.trades, 0);
  });

  _tourTest('closed after the purchase: done, and the warning comes',
      onFile: true, (tester, app) async {
    app.account.failTourDone = true; // the app died before that
    await app.tourToEnd();
    expect(app.setting('tour_done'), isNull);
    await app.restart();
    await tester.pumpAndSettle();
    expectStep(null);
    expect(find.text(guestTitle), findsOneWidget);
  });

  _tourTest('goes on after a pause', (tester, app) async {
    await app.tourToSheet();
    await app.leave();
    await app.comeBack(noon + 600000);
    expectStep(tourBuy);
    await app.touch(tourConfirm);
    expectStep(tourDone, button: 'Tamam');
  });

  _tourTest('no pop-up during it, none counts as seen', (tester, app) async {
    await app.tourToEnd();
    expect(_window, findsNothing);
    expect(app.account.progress!.popupsSeen, isEmpty);
    await app.touch(_ok);
    await app.touch(find.text('Anladım'));
    expect(_window, findsNothing);
    await app.back();
    await app.touch(tourRow);
    expect(find.descendant(of: _window, matching: find.text('Al-sat')),
        findsOneWidget);
    // The first trade has a lesson too. It was not lost.
    await app.touch(find.text('Şimdi değil'));
    await app.back();
    await app.touch(tourRow);
    expect(find.descendant(of: _window, matching: find.text('Komisyon')),
        findsOneWidget);
  });

  _tourTest('a refused order leaves the step and says why',
      (tester, app) async {
    await app.tourToSheet();
    app.account.refuseNext = TradeError.noPrice;
    await app.touch(tourConfirm);
    expectStep(tourBuy);
    expect(find.text('Şu an fiyat yok. Biraz sonra tekrar dene.'),
        findsOneWidget);
    await app.jumpTo(noon + 4 * awayHour);
    await tester.pumpAndSettle();
    expectStep(tourBuy);
    expect(
        find.text('İndirilen piyasa verisi bitti. İnternete bağlanınca işlem '
            'yeniden açılır.'),
        findsOneWidget);
    expect(app.trades, 0);
    expect(app.setting('tour_done'), isNull);
    await app.touch(_skip); // nobody is locked in
    await app.back();
    expectStep(null);
  });

  _tourTest('skipping that cannot be stored holds for this visit',
      onFile: true, (tester, app) async {
    app.account.failTourDone = true;
    await app.touch(_skip);
    expectStep(null);
    await app.tickAt(noon + 10000);
    await app.touch(tourMonitor);
    await app.leave();
    await app.comeBack(noon + 600000);
    expectStep(null);
    await app.restart();
    await tester.pumpAndSettle();
    expectStep(tourOffice);
  });

  _tourTest('the last sentence goes when another screen is opened',
      (tester, app) async {
    await app.tourToEnd();
    await app.back();
    expectStep(tourDone, button: 'Tamam');
    await app.touch(find.byKey(const ValueKey('row-C2')));
    expectStep(null);
    expect(find.text(guestTitle), findsOneWidget);
  });

  for (final tab in ['Haber', 'Portföy']) {
    _tourTest('and when the monitor shows $tab', (tester, app) async {
      await app.tourToEnd();
      await app.back();
      expectStep(tourDone, button: 'Tamam');
      await app.touch(find.widgetWithText(Tab, tab));
      expectStep(null);
      expect(find.text(guestTitle), findsOneWidget);
    });
  }

  _tourTest('and when the player swipes to the next tab of the monitor',
      (tester, app) async {
    await app.tourToEnd();
    await app.back();
    expectStep(tourDone, button: 'Tamam');
    // Not far enough: the tab stays.
    await tester.drag(find.byType(TabBarView), const Offset(-60, 0));
    await tester.pumpAndSettle();
    expectStep(tourDone, button: 'Tamam');
    await tester.drag(find.byType(TabBarView), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expectStep(null);
    expect(find.text(guestTitle), findsOneWidget);
  });

  for (final tab in ['Eğitim', 'Profil']) {
    _tourTest('and when the player goes to $tab', (tester, app) async {
      await app.tourToEnd();
      await app.back();
      await app.back();
      await app.touch(find.text('Ofis')); // where the player is
      expectStep(tourDone, button: 'Tamam');
      await app.touch(find.text(tab));
      expectStep(null);
      expect(find.text(guestTitle), findsOneWidget);
    });
  }

  _tourTest('another tab does not end it before the purchase',
      (tester, app) async {
    await app.touch(find.text('Profil'));
    await app.touch(find.text('Ofis'));
    await app.touch(tourMonitor);
    await app.touch(find.widgetWithText(Tab, 'Portföy'));
    expectStep(tourMarket);
    expect(app.setting('tour_done'), isNull);
  });

  tradingTest('a fund order that fills ends it without a sentence',
      onFile: true, tour: true, market: fundMarket, (tester, app) async {
    await app.orderFund(amountKurus: 10000);
    await app.restart();
    await tester.pumpAndSettle();
    expectStep(tourOffice);
    expect(app.setting('tour_done'), isNull);
    await app.jumpTo(nav1);
    expect(app.account.account!.position('DNGE'), isNotNull);
    await tester.pumpAndSettle();
    expectStep(null);
    expect(app.setting('tour_done'), '1');
    expect(find.text(guestTitle), findsOneWidget);
    await app.touch(find.text('Anladım'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.descendant(
            of: find.byType(SnackBar), matching: find.textContaining('DNGE')),
        findsOneWidget);
    await app.passNotices();
    // A stock bought after that is not the end of a tour.
    await app.buy(1);
    await tester.pumpAndSettle();
    expectStep(null);
  });

  group('a damaged ledger', () {
    final startOver = find.widgetWithText(TextButton, 'Yeniden başla');
    final confirm = find.descendant(
        of: _window, matching: find.widgetWithText(FilledButton, 'Yeniden başla'));

    _tourTest('pauses the tour, which then goes on', (tester, app) async {
      await app.tourToSheet();
      await app.damageLedger();
      expectStep(null);
      await tester.ensureVisible(startOver);
      await app.touch(startOver);
      await app.touch(confirm);
      expectStep(tourBuy);
      await app.touch(tourConfirm);
      expectStep(tourDone, button: 'Tamam');
    });

    _tourTest('does not take the last sentence away', (tester, app) async {
      await app.tourToEnd();
      await app.damageLedger();
      expectStep(tourDone, button: 'Tamam');
    });

    for (final skipped in [true, false]) {
      _tourTest('tour and warning come for the new one, '
          '${skipped ? 'skipped' : 'done'} before', (tester, app) async {
        if (skipped) {
          await app.touch(_skip);
        } else {
          await app.tourToEnd();
          await app.touch(_ok);
          await app.touch(find.text('Anladım'));
          await app.back();
          await app.back();
        }
        expectStep(null);
        await app.touch(find.text('Profil'));
        await app.damageLedger();
        await tester.ensureVisible(startOver);
        await app.touch(startOver);
        await app.touch(confirm);
        await app.touch(find.text('Ofis'));
        expectStep(tourOffice);
        await app.tourToEnd();
        expectStep(tourDone, button: 'Tamam');
        await app.touch(_ok);
        expect(find.text(guestTitle), findsOneWidget);
      });
    }
  });

  _tourTest('the summary of an absence waits for it', market: fallingMarket,
      (tester, app) async {
    await app.leave();
    await app.comeBack(noon + 9 * awayHour);
    expect(app.account.awaySummary, isNotNull);
    expectStep(tourOffice);
    expect(_window, findsNothing);
    app.account.failTourDone = true; // nothing else tells the window
    await app.touch(_skip);
    expect(find.text('Sen yokken'), findsOneWidget);
  });

  group('a market that starts anew', () {
    Future<void> reset(TradingApp app) async {
      app.source
        ..cached = resetMarket(c1Close: 4051, c1Price: 5000)
        ..results.add(RefreshResult.updated);
      await app.market.refreshNow();
      await app.account.idle;
      await app.tester.pumpAndSettle();
    }

    _tourTest('the tour waits, then starts over', market: resetMarket,
        (tester, app) async {
      await app.touch(tourMonitor);
      await reset(app);
      expect(app.account.marketReset, isTrue);
      expect(_window, findsOneWidget);
      expect(find.text(tourMarket), findsNothing);
      await app.touch(find.text('Başla'));
      expect(_window, findsNothing);
      expectStep(tourMarket);
    });

    _tourTest('neither tour nor warning comes back', market: resetMarket,
        (tester, app) async {
      await app.tourToEnd();
      await app.touch(_ok);
      await app.touch(find.text('Anladım'));
      await reset(app);
      await app.touch(find.text('Başla'));
      expectStep(null);
      await app.buy(1);
      await tester.pumpAndSettle();
      expect(app.trades, 1);
      expect(_window, findsNothing);
    });
  });

  for (final (scale, width, height) in [
    (1.0, 360.0, 800.0), (1.3, 360.0, 800.0), (1.0, 320.0, 568.0), //
    (2.0, 360.0, 800.0), (2.0, 320.0, 640.0),
  ]) {
    _tourTest('can be finished at ${scale * 100} %, $width x $height dp',
        textScale: scale, (tester, app) async {
      final handle = tester.ensureSemantics();
      tester.view.physicalSize = Size(width, height);
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
      await tester.pumpAndSettle();

      Future<void> check(String sentence, Finder target,
          {String button = 'Turu geç'}) async {
        expect(tester.takeException(), isNull);
        expectStep(sentence, button: button);
        expect(target.hitTestable(), findsOneWidget, reason: sentence);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      }

      await check(tourOffice, tourMonitor);
      await app.touch(tourMonitor);
      await check(tourMarket, tourRow);
      await app.touch(tourRow);
      await check(tourStock, find.text('AL'));
      // The whole frame around AL, above the bar of the system.
      expect(tester.getRect(find.widgetWithText(FilledButton, 'AL')).bottom,
          lessThanOrEqualTo(height - 24 - 6));
      // The name is there too unless the text or the phone is too large or
      // small for both.
      void seesName() {
        if (scale == 2 || height < 800) return;
        final name = tester.getRect(find.text('Bulutkuşu Yazılım').last);
        final page = tester.getRect(find.byType(SingleChildScrollView).last);
        expect(name.top, greaterThanOrEqualTo(page.top));
      }

      seesName();
      await app.touch(find.text('AL'));
      await check(tourBuy, tourConfirm);
      // With the keyboard the button for skipping, the number and AL are still
      // there.
      await app.touch(find.byType(TextField));
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(_skip, findsOneWidget);
      expect(find.byType(EditableText).hitTestable(), findsOneWidget);
      expect(tourConfirm.hitTestable(), findsOneWidget);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await app.touch(tourConfirm);
      expect(app.trades, 1);
      await check(tourDone, _ok, button: 'Tamam');
      seesName();
      await app.touch(_ok);
      expect(find.text(guestTitle), findsOneWidget);
      handle.dispose();
    });
  }

  _tourTest('what a screen reader hears and can tap, in English',
      locale: const Locale('en'), (tester, app) async {
    final handle = tester.ensureSemantics();
    await tester.pumpAndSettle();

    /// By the actions of the semantics tree only, as TalkBack does.
    Future<void> activate(String label) async {
      tester.semantics.tap(find.semantics.byLabel(label));
      await tester.pumpAndSettle();
    }

    void hears(String sentence) {
      expect(tester.getSemantics(find.text(sentence)),
          isSemantics(label: sentence, isLiveRegion: true));
      expect(find.semantics.byLabel('Skip the tour'), findsOne);
    }

    hears('Tap the monitor: the market is there.');
    await activate('Monitor');
    hears('Pick any stock you like. This is not a recommendation.');
    tester.semantics
        .tap(find.semantics.byLabel(RegExp('^Bulutkuşu Yazılım')));
    await tester.pumpAndSettle();
    hears('Tap BUY to buy this stock.');
    await activate('Buy');
    hears('1 share is ready, change it if you like. Tap BUY to confirm.');
    await activate('Buy');
    expect(app.trades, 1);
    expect(
        tester.getSemantics(find.text(
            'You bought your first share. Its value is in Portfolio.')),
        isSemantics(isLiveRegion: true));
    await activate('OK');
    expect(find.text('Your progress is on this phone'), findsOneWidget);
    handle.dispose();
  });
}
