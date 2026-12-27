import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stockgame/data/schema.dart';

import '../support/level_market.dart';
import '../support/roboto.dart';
import '../support/tour_steps.dart';
import '../support/trading_app.dart';
import '../support/trading_desk.dart' show noon;

Finder get _window => find.byType(AlertDialog);
Finder _in(String text) => find.descendant(of: _window, matching: find.text(text));

/// A ledger from before there was a tour, with one trade. The app is closed.
Future<void> _oldLedger(TradingApp app, {int qty = 1}) async {
  await app.buy(qty);
  await app.leave();
  app.sql("DELETE FROM settings WHERE \"key\" IN ('tour_done', 'guest_warned')");
}

void main() {
  setUpAll(loadRoboto);

  tradingTest('after the first trade without the tour, once', onFile: true,
      startLevel: 1, tour: true, (tester, app) async {
    await app.touch(find.text('Turu geç'));
    expect(_window, findsNothing);
    await app.openStock();
    await app.openSheet('AL');
    expect(_window, findsNothing);
    await app.touch(tourConfirm);
    expect(_window, findsOneWidget);
    expect(_in(guestTitle), findsOneWidget);
    expect(_in(guestBody), findsOneWidget);
    expect(app.setting('guest_warned'), isNull); // not before it was read
    await app.touch(find.text('Anladım'));
    expect(_window, findsNothing);
    expect(app.setting('guest_warned'), '1');
    await app.openSheet('AL');
    await app.touch(tourConfirm);
    expect(app.trades, 2);
    expect(_window, findsNothing);
    await app.restart();
    await tester.pumpAndSettle();
    expect(_window, findsNothing);
  });

  tradingTest('a ledger with a trade: no tour, the warning until it was closed',
      onFile: true, (tester, app) async {
    await _oldLedger(app);
    for (var start = 0; start < 2; start++) {
      await app.restart();
      await tester.pumpAndSettle();
      expectStep(null);
      expect(_in(guestTitle), findsOneWidget);
      await tester.tapAt(const Offset(10, 10)); // a stray tap
      await tester.pumpAndSettle();
      expect(_in(guestTitle), findsOneWidget);
    }
    await app.back();
    expect(_window, findsNothing);
    await app.restart();
    await tester.pumpAndSettle();
    expect(_window, findsNothing);
    expectStep(null);
  });

  tradingTest('warning, summary, new level, lesson: one after the other',
      onFile: true, startLevel: 1, lessonPopups: true,
      market: () => levelMarket(dividends: const [
            DividendRecord(
                companyId: 'C1',
                announceMs: noon,
                exMs: noon + 1800000,
                amountPerShareKurus: 85),
          ]), (tester, app) async {
    for (final id in levelOneLessons) {
      await app.account.completeLesson(id);
    }
    await _oldLedger(app, qty: 1000);
    app.now = close3 + 60000;
    await app.restart();
    await tester.pumpAndSettle();

    /// Closes the window with [button]; the next one never comes over it.
    Future<void> close(String button) async {
      await tester.ensureVisible(_in(button));
      await tester.tap(_in(button));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 25));
        // One that fades away is not open any more.
        final open = _window.evaluate().where((window) {
          BuildContext? inside;
          window.visitChildren((child) => inside = child);
          return ModalRoute.of(inside!)!.isActive;
        });
        expect(open.length, lessThanOrEqualTo(1));
      }
      await tester.pumpAndSettle();
      expect(tester.widgetList(_window).length, lessThanOrEqualTo(1));
    }

    expect(_in(guestTitle), findsOneWidget);
    await close('Anladım');
    expect(_in('Sen yokken'), findsOneWidget);
    await close('Tamam');
    expect(_in('2. seviyeye geçtin'), findsOneWidget);
    await close('Devam');
    expect(_in('Temettü'), findsOneWidget);
    await close('Şimdi değil');
    expect(_window, findsNothing);
  });

  tradingTest('before the pop-up of the screen that is opened', onFile: true,
      startLevel: 1, lessonPopups: true, tour: true, (tester, app) async {
    await app.touch(find.text('Turu geç'));
    await app.openStock();
    expect(_in('Al-sat'), findsOneWidget);
    await app.touch(find.text('Şimdi değil'));
    await app.back();
    await app.openStock('C2');
    await app.openSheet('AL');
    await app.touch(tourConfirm);
    // The first trade has a lesson too.
    expect(_in(guestTitle), findsOneWidget);
    await app.touch(find.text('Anladım'));
    expect(_in(guestTitle), findsNothing);
    expect(_window, findsOneWidget);
    expect(_in('Şimdi değil'), findsOneWidget);
  });

  tradingTest('does not open over and over when that cannot be stored',
      onFile: true, (tester, app) async {
    await _oldLedger(app);
    await app.restart();
    app.account.failGuestWarned = true;
    await tester.pumpAndSettle();
    await app.touch(find.text('Anladım'));
    expect(_window, findsNothing);
    await app.openStock();
    await app.tickAt(noon + 10000);
    await app.leave();
    await app.comeBack(noon + 60000);
    expect(_window, findsNothing);
    await app.restart();
    await tester.pumpAndSettle();
    expect(_in(guestTitle), findsOneWidget);
  });

  tradingTest('what cannot be stored does not hold up the summary',
      onFile: true, startLevel: 1, market: levelMarket, (tester, app) async {
    await _oldLedger(app);
    app.now = close3 + 60000;
    await app.restart();
    app.account.failGuestWarned = true;
    await tester.pumpAndSettle();
    await app.touch(find.text('Anladım'));
    expect(_in('Sen yokken'), findsOneWidget);
  });

  for (final (scale, width) in [
    (1.0, 360.0), (1.0, 320.0), (2.0, 360.0), (2.0, 320.0), //
  ]) {
    tradingTest('at ${scale * 100} %, $width dp', textScale: scale,
        onFile: true, (tester, app) async {
      final handle = tester.ensureSemantics();
      tester.view.physicalSize = Size(width, 568);
      await _oldLedger(app);
      await app.restart();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(_in(guestBody), findsOneWidget);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await tester.ensureVisible(_in('Anladım'));
      await app.touch(_in('Anladım'));
      expect(_window, findsNothing);
      handle.dispose();
    });
  }
}
