import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/ui/monitor/monitor_screen.dart';
import 'package:stockgame/ui/theme.dart';
import 'package:stockgame/ui/trade/sheet_widgets.dart';

import '../support/away_market.dart';
import '../support/trading_app.dart';
import '../support/trading_desk.dart' show nav1, noon;

const _sale = 'Zarar kes çalıştı: 10 adet Bulutkuşu Yazılım, ₺39,50 fiyattan '
    'satıldı. Hesabına ₺394,60 geçti.';
const _paid = 'Bulutkuşu Yazılım 10 adet için ₺8,50 temettü ödedi.';

/// The sale is at 30 s; [payments] dividends come before it.
MarketSnapshot _soon({int payments = 0}) => fallingMarket(
      fallMs: noon + 30000,
      dividends: [
        for (var i = 0; i < payments; i++)
          DividendRecord(
              companyId: 'C1',
              announceMs: noon - 86400000,
              exMs: noon + 20000 + i * 1000,
              amountPerShareKurus: 85),
      ],
    );

Future<void> _wait(WidgetTester tester, int ms) async {
  for (var i = 0; i < ms; i += 250) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Future<void> _holdStop(TradingApp app) async {
  await app.buy(10);
  await app.stop(10, 4000);
}

/// As [TradingApp.jumpTo] but the time of the frames stands still.
Future<void> _setTime(WidgetTester tester, TradingApp app, int ms) async {
  app.now = ms;
  app.account.tick();
  await app.account.idle;
  await tester.pump();
  await tester.pump();
}

void main() {
  tradingTest('a sale while the app is open is told once', market: _soon,
      (tester, app) async {
    final handle = tester.ensureSemantics();
    await _holdStop(app);
    await _setTime(tester, app, noon + 30000);
    await _wait(tester, 1000);
    expect(find.text(_sale), findsOneWidget);
    expect(
        tester
            .getSemantics(find.text(_sale))
            .getSemanticsData()
            .flagsCollection
            .isLiveRegion,
        isTrue);
    expect(app.account.notices, hasLength(1));
    await _wait(tester, 1500);
    expect(app.account.notices, isEmpty);
    await _wait(tester, 3000);
    expect(find.text(_sale), findsOneWidget);
    await _wait(tester, 2000);
    expect(find.text(_sale), findsNothing);
    await _setTime(tester, app, noon + 40000);
    await _wait(tester, 1000);
    expect(find.text(_sale), findsNothing);
    handle.dispose();
  });

  tradingTest('a fund order that was not filled', market: () => fundMarket(nextDnge: 0),
      (tester, app) async {
    await app.orderFund(amountKurus: 10000);
    await _setTime(tester, app, nav1);
    await _wait(tester, 1000);
    expect(find.text('Fon emrin gerçekleşmedi, ayrılan para serbest.'),
        findsOneWidget);
  });

  tradingTest('a fund order that was filled', market: fundMarket,
      (tester, app) async {
    await app.orderFund(amountKurus: 10000);
    await _setTime(tester, app, nav1);
    await _wait(tester, 1000);
    expect(find.text('Fon emrin gerçekleşti: 97,560975 pay DNGE.'),
        findsOneWidget);
  });

  tradingTest('two events, one after the other',
      market: () => _soon(payments: 1), (tester, app) async {
    await _holdStop(app);
    await _setTime(tester, app, noon + 30000);
    await _wait(tester, 1000);
    expect(find.text(_paid), findsOneWidget);
    expect(find.text(_sale), findsNothing);
    await _wait(tester, 7000);
    expect(find.text(_paid), findsNothing);
    expect(find.text(_sale), findsOneWidget);
  });

  tradingTest('waits while a sheet is open', market: _soon,
      (tester, app) async {
    await _holdStop(app);
    await app.openStock('C2');
    await app.openSheet('AL');
    await _setTime(tester, app, noon + 30000);
    await _wait(tester, 10000);
    expect(find.text(_sale), findsNothing);
    expect(app.account.notices, hasLength(1));
    await tester.binding.handlePopRoute();
    await _wait(tester, 1000);
    expect(find.text(_sale), findsOneWidget);
  });

  tradingTest('covered at once, it comes again', market: _soon,
      (tester, app) async {
    await _holdStop(app);
    await app.openStock('C2');
    await _setTime(tester, app, noon + 30000);
    await _wait(tester, 500);
    expect(find.text(_sale), findsOneWidget);
    await tester.tap(find.text('Haber'));
    await _wait(tester, 10000);
    expect(app.account.notices, hasLength(1));
    expect(find.text(_sale), findsNothing);
    await tester.binding.handlePopRoute();
    await _wait(tester, 1000);
    expect(find.text(_sale), findsOneWidget);
  });

  tradingTest('the message of an order takes its place; it comes after that',
      market: _soon, (tester, app) async {
    await _holdStop(app);
    await app.openStock('C2');
    await app.openSheet('AL');
    await _setTime(tester, app, noon + 30000);
    await tester.tap(find.widgetWithText(FilledButton, 'AL').last);
    await _wait(tester, 2000);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.textContaining('1 adet alındı'), findsOneWidget);
    expect(find.text(_sale), findsNothing);
    await _wait(tester, 7000);
    expect(find.text(_sale), findsOneWidget);
  });

  tradingTest('a second message that drops it from the queue does not lose it',
      market: _soon, (tester, app) async {
    await _holdStop(app);
    void message(String text) => showOrderMessage(
        tester.state(find.byType(ScaffoldMessenger)),
        Icons.check,
        AppColors.up,
        text);
    message('first');
    await _wait(tester, 1000);
    await _setTime(tester, app, noon + 30000); // it waits behind the first
    await _wait(tester, 1000);
    expect(find.text('first'), findsOneWidget);
    message('second');
    await _wait(tester, 1000);
    expect(find.text('second'), findsOneWidget);
    await _wait(tester, 7000);
    expect(find.text(_sale), findsOneWidget);
  });

  tradingTest('leaving does not remove the message of an order',
      market: _soon, (tester, app) async {
    await _holdStop(app);
    showOrderMessage(tester.state(find.byType(ScaffoldMessenger)), Icons.check,
        AppColors.up, 'bought');
    await _wait(tester, 1000);
    await _setTime(tester, app, noon + 30000);
    await _wait(tester, 1000);
    await app.leave();
    app.resume();
    await tester.pump();
    await app.account.idle;
    await _wait(tester, 1000);
    expect(find.text('bought'), findsOneWidget);
    var times = 0;
    var seen = false;
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 250));
      final sees = find.text(_sale).evaluate().isNotEmpty;
      if (sees && !seen) times++;
      seen = sees;
    }
    expect(times, 1);
  });

  tradingTest('more than 3: one notice for all, which opens the portfolio',
      market: () => _soon(payments: 6), (tester, app) async {
    await _holdStop(app);
    await _setTime(tester, app, noon + 30000);
    await _wait(tester, 1000);
    expect(find.text('Hesabında 7 hareket oldu'), findsOneWidget);
    expect(find.text(_paid), findsNothing);
    await _wait(tester, 1500);
    expect(app.account.notices, isEmpty);
    await tester.tap(find.text('Portföyü aç'));
    await tester.pumpAndSettle();
    expect(find.byType(MonitorScreen), findsOneWidget);
    expect(find.text('Toplam değer'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  tradingTest('it goes away by itself, and nothing comes after it',
      market: () => _soon(payments: 3), (tester, app) async {
    await _holdStop(app);
    await _setTime(tester, app, noon + 30000);
    await _wait(tester, 1000);
    expect(find.text('Hesabında 4 hareket oldu'), findsOneWidget);
    await _wait(tester, 6000);
    expect(find.byType(SnackBar), findsNothing);
    await _wait(tester, 2000);
    expect(find.byType(SnackBar), findsNothing);
  });

  tradingTest('opening the portfolio at once counts as told',
      market: () => _soon(payments: 3), (tester, app) async {
    await _holdStop(app);
    await _setTime(tester, app, noon + 30000);
    await _wait(tester, 500);
    await tester.tap(find.text('Portföyü aç'));
    await _wait(tester, 1000);
    expect(app.account.notices, isEmpty);
    expect(find.byType(SnackBar), findsNothing);
  });

  tradingTest('exactly 3: one by one', market: () => _soon(payments: 2),
      (tester, app) async {
    await _holdStop(app);
    await _setTime(tester, app, noon + 30000);
    await _wait(tester, 1000);
    expect(find.text(_paid), findsOneWidget);
    expect(find.textContaining('hareket oldu'), findsNothing);
  });

  tradingTest('away for less than an hour with 7 events: one notice, once',
      onFile: true, market: () => _soon(payments: 6), (tester, app) async {
    await _holdStop(app);
    await app.leave();
    app.now = noon + 1800000;
    app.resume();
    await tester.pump();
    await app.account.idle;
    await _wait(tester, 1000);
    expect(find.text('Hesabında 7 hareket oldu'), findsOneWidget);
    expect(find.textContaining('hareket daha'), findsNothing);
    await _wait(tester, 8000);
    expect(app.account.awaySummary, isNull);
    expect(find.byType(SnackBar), findsNothing);
    await app.restart();
    await _wait(tester, 1000);
    expect(find.byType(SnackBar), findsNothing);
  });

  tradingTest('left before it could be read: told on the return, once',
      onFile: true, market: _soon, (tester, app) async {
    await _holdStop(app);
    await _setTime(tester, app, noon + 30000);
    await _wait(tester, 500);
    expect(find.text(_sale), findsOneWidget);
    await app.leave();
    await app.restart();
    await _wait(tester, 1000);
    expect(find.text(_sale), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    await _wait(tester, 8000);
    expect(app.account.awaySummary, isNull);
    await app.restart();
    await _wait(tester, 1000);
    expect(find.text(_sale), findsNothing);
  });

  tradingTest('away for less than an hour: every event, the oldest first',
      market: () => _soon(payments: 1), (tester, app) async {
    await _holdStop(app);
    await app.leave();
    app.now = noon + 1800000;
    app.resume();
    await tester.pump();
    await app.account.idle;
    await _wait(tester, 1000);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text(_paid), findsOneWidget);
    await _wait(tester, 7000);
    expect(find.text(_sale), findsOneWidget);
    expect(app.account.awaySummary, isNotNull);
    await _wait(tester, 8000);
    expect(find.byType(SnackBar), findsNothing);
    expect(app.account.awaySummary, isNull);
  });

  tradingTest('what the summary tells has no notice', market: fallingMarket,
      (tester, app) async {
    await _holdStop(app);
    await app.leave();
    await app.comeBack(noon + 2 * awayHour);
    await tester.tap(find.text('Tamam'));
    await _wait(tester, 2000);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });

  tradingTest('stays longer when the platform has a screen reader on',
      market: _soon, (tester, app) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(accessibleNavigation: true);
    await tester.pump();
    await _holdStop(app);
    await _setTime(tester, app, noon + 30000);
    await _wait(tester, 18000);
    expect(find.text(_sale), findsOneWidget);
    await _wait(tester, 4000);
    expect(find.text(_sale), findsNothing);
  });
}
