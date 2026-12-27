import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stockgame/data/market_repository.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/domain/catch_up_result.dart';
import 'package:stockgame/l10n/app_localizations.dart';
import 'package:stockgame/ui/away/away_texts.dart';
import 'package:stockgame/ui/monitor/monitor_screen.dart';

import '../support/away_market.dart';
import '../support/level_market.dart';
import '../support/trading_app.dart';
import '../support/trading_desk.dart' show noon;

const _sale = 'Zarar kes çalıştı: 10 adet Bulutkuşu Yazılım, ₺39,50 fiyattan '
    'satıldı. Hesabına ₺394,60 geçti.';

Finder get _window => find.byType(AlertDialog);
Finder _in(String text) => find.descendant(
    of: _window,
    matching: find.byWidgetPredicate((w) =>
        w is RichText &&
        w.text.toPlainText(includeSemanticsLabels: false) == text));

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(_in(text));
  await tester.tap(_in(text));
  await tester.pumpAndSettle();
}

/// The dialogs that are on the navigator; one that fades out is not any more.
int _openDialogs(WidgetTester tester) => {
      for (final e in find
          .byType(AlertDialog, skipOffstage: false)
          .evaluate())
        if (ModalRoute.of(e) case final route? when route.isActive) route,
    }.length;

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

/// 10 C1 with a stop at 40.00; the player leaves at [noon].
Future<void> _leaveWithStop(TradingApp app) async {
  await app.buy(10);
  await app.stop(10, 4000);
  await app.leave();
}

/// 1000 C1 and all lessons of level 1: the third good close makes level 2.
Future<void> _leaveBeforeLevelTwo(TradingApp app) async {
  await app.buy(1000);
  for (final id in levelOneLessons) {
    await app.account.completeLesson(id);
  }
  await app.leave();
}

void main() {
  test('orders that were closed without a trade', () {
    final l10n = lookupAppLocalizations(const Locale('tr'));
    const universe = Universe(sectors: [], companies: [], funds: []);
    String text(AppliedEvent e) => awayEventText(l10n, universe, e, 'tr');
    FundOrder order(TradeSide side) => FundOrder(
        id: 1,
        clientOrderId: 'f',
        fundId: 'DNGE',
        side: side,
        amountKurus: side == TradeSide.buy ? 10000 : null,
        qty: side == TradeSide.buy ? null : 1000000,
        status: FundOrderStatus.voided,
        createdMs: noon,
        closedMs: noon + 1);
    expect(text(FundOrderVoided(noon + 1, order: order(TradeSide.buy))),
        'Fon emrin gerçekleşmedi, ayrılan para serbest.');
    expect(text(FundOrderVoided(noon + 1, order: order(TradeSide.sell))),
        'Fon emrin gerçekleşmedi, ayrılan paylar serbest.');
    const stop = StopOrder(
        id: 1,
        clientOrderId: 's',
        instrumentId: 'C1',
        qty: 10,
        triggerPriceKurus: 4000,
        status: StopOrderStatus.voided,
        createdMs: noon,
        closedMs: noon + 1);
    expect(text(const StopVoided(noon + 1, order: stop)),
        'Zarar kes emrin kapandı: elinde bu hisse kalmamıştı.');
  });

  tradingTest('a sale while away, once', onFile: true, market: fallingMarket,
      (tester, app) async {
    await _leaveWithStop(app);
    await app.comeBack(noon + 2 * awayHour);
    for (final text in [
      'Sen yokken',
      '2 saattir yoktun',
      'Portföyünün değeri',
      '₺99.973,18',
      '▼ %0,03 · ₺26,40 azaldı',
      'Hesabında olanlar',
      _sale,
      'Şirketlerinden haberler',
      'Söylenti',
      '16.30',
      '16.00',
    ]) {
      expect(_in(text), findsOneWidget, reason: text);
    }
    expect(_in('Eski satışların fiyatı yaklaşıktır.'), findsNothing);
    expect(_in('7 günden eski haberlerin çoğu listede yok.'), findsNothing);
    await _tap(tester, 'Tamam');
    expect(_window, findsNothing);
    await app.restart();
    await tester.pumpAndSettle();
    expect(_window, findsNothing);
  });

  tradingTest('comes again after a restart until it was closed', onFile: true,
      market: fallingMarket, (tester, app) async {
    await _leaveWithStop(app);
    await app.comeBack(noon + 2 * awayHour);
    expect(_in(_sale), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(_in(_sale), findsOneWidget);
    await app.restart();
    await tester.pumpAndSettle();
    expect(_in(_sale), findsOneWidget);
    await _back(tester); // counts as seen
    await app.restart();
    await tester.pumpAndSettle();
    expect(_window, findsNothing);
  });

  tradingTest('8 hours without an event', market: fallingMarket,
      (tester, app) async {
    await app.leave();
    await app.comeBack(noon + 8 * awayHour);
    expect(_in('8 saattir yoktun'), findsOneWidget);
    expect(_in('%0,00 · değişmedi'), findsOneWidget);
    expect(_in('Emirlerinde ve temettüde hareket olmadı'), findsOneWidget);
    expect(_in('Şirketlerinden haberler'), findsNothing);
  });

  tradingTest('summary, new level, first dividend: one after the other',
      startLevel: 1, lessonPopups: true,
      market: () => levelMarket(dividends: const [
            DividendRecord(
                companyId: 'C1',
                announceMs: noon,
                exMs: noon + 1800000,
                amountPerShareKurus: 85),
          ]), (tester, app) async {
    await _leaveBeforeLevelTwo(app);
    await app.comeBack(close3 + 60000);
    expect(_window, findsOneWidget);
    expect(_in('2 gündür yoktun'), findsOneWidget);
    expect(_in('Yeni unvan: Yatırımcı'), findsOneWidget);
    expect(_in('Bulutkuşu Yazılım 1.000 adet için ₺850,00 temettü ödedi.'),
        findsOneWidget);

    // At no frame is there a second one above or below it.
    var most = 0;
    var watching = true;
    void watch() => WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!watching) return;
          most = max(most, _openDialogs(tester));
          watch();
        });
    watch();

    /// Closes the window with [button].
    Future<void> close(String button) async {
      await tester.ensureVisible(_in(button));
      await tester.tap(_in(button));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 25));
      }
      await tester.pumpAndSettle();
    }

    await close('Tamam');
    expect(_window, findsOneWidget);
    expect(_in('2. seviyeye geçtin'), findsOneWidget);
    await close('Devam');
    expect(_window, findsOneWidget);
    expect(_in('Temettü'), findsOneWidget);
    await close('Şimdi değil');
    expect(_window, findsNothing);
    watching = false;
    expect(most, 1);
  });

  tradingTest('two dialogs at once would be noticed', (tester, app) async {
    final context = tester.element(find.byType(Scaffold).first);
    for (final text in ['one', 'two']) {
      unawaited(showDialog<void>(
          context: context, builder: (_) => AlertDialog(title: Text(text))));
    }
    await tester.pumpAndSettle();
    expect(_openDialogs(tester), 2);
    await _back(tester);
    expect(_openDialogs(tester), 1);
  });

  tradingTest('waits until an open sheet is closed', market: fallingMarket,
      (tester, app) async {
    await app.buy(10);
    await app.stop(10, 4000);
    await app.openStock();
    await app.openSheet('AL');
    await app.leave();
    await app.comeBack(noon + 2 * awayHour);
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(_window, findsNothing);
    await _back(tester);
    expect(find.byType(BottomSheet), findsNothing);
    expect(_in(_sale), findsOneWidget);
  });

  tradingTest('without the server the level comes, then the summary',
      startLevel: 1, market: levelMarket, (tester, app) async {
    await _leaveBeforeLevelTwo(app);
    app.setOnline(false);
    await app.comeBack(close3 + 60000);
    expect(_in('2. seviyeye geçtin'), findsOneWidget);
    await _tap(tester, 'Devam');
    expect(_window, findsNothing);
    app.setOnline(true);
    await app.market.refreshNow();
    await app.account.idle;
    await tester.pumpAndSettle();
    expect(_in('Sen yokken'), findsOneWidget);
    expect(_in('Yeni unvan: Yatırımcı'), findsNothing);
  });

  tradingTest('a level that is due waits while a summary may still come',
      startLevel: 1, market: levelMarket, (tester, app) async {
    await almostLevelTwo(app);
    await app.openStock();
    await app.openSheet('AL');
    await app.account.completeLesson('fon-ve-risk');
    await app.leave();
    final gate = app.source.refreshGate = Completer<RefreshResult>();
    await app.comeBack(close3 + 120000);
    await _back(tester);
    expect(find.byType(BottomSheet), findsNothing);
    expect(app.account.awayPending, isTrue);
    expect(_window, findsNothing);
    gate.complete(RefreshResult.unchanged);
    await tester.pump();
    await app.account.idle;
    await tester.pumpAndSettle();
    expect(app.account.awaySummary, isNull);
    expect(_in('2. seviyeye geçtin'), findsOneWidget);
  });

  tradingTest('does not open over and over when that cannot be stored',
      startLevel: 1, market: levelMarket, (tester, app) async {
    await _leaveBeforeLevelTwo(app);
    app.account.failAwayShown = true;
    await app.comeBack(close3 + 60000);
    await _tap(tester, 'Tamam');
    expect(app.account.awaySummary, isNotNull);
    await _tap(tester, 'Devam'); // the level does not wait for ever
    await app.openStock();
    await app.tickAt(close3 + 70000);
    await tester.pumpAndSettle();
    expect(_window, findsNothing);
  });

  tradingTest('left and back while it is open: it shows the new summary',
      market: fallingMarket, (tester, app) async {
    await _leaveWithStop(app);
    await app.comeBack(noon + 2 * awayHour);
    await app.leave();
    await app.comeBack(noon + 5 * awayHour);
    expect(_window, findsOneWidget);
    // The player was here in between.
    expect(_in('Son girişinden bu yana'), findsOneWidget);
    expect(_in('Sen yokken'), findsNothing);
    expect(_in('▼ %0,03 · ₺26,40 azaldı'), findsOneWidget);
    await _tap(tester, 'Tamam');
    expect(_window, findsNothing);
    expect(app.account.awaySummary, isNull);
  });

  tradingTest('an order between two absences: no change of the total',
      onFile: true, market: fallingMarket, (tester, app) async {
    await _leaveWithStop(app);
    app.setOnline(false);
    await app.comeBack(noon + 1800000);
    await app.buy(100);
    await app.leave();
    app
      ..setOnline(true)
      ..now = noon + 6 * awayHour;
    await app.restart();
    await tester.pumpAndSettle();
    expect(_in('Son girişinden bu yana'), findsOneWidget);
    expect(find.textContaining('yoktun'), findsNothing);
    expect(_in(_sale), findsOneWidget);
    expect(_in('Portföyünün değeri'), findsOneWidget);
    expect(find.textContaining('azaldı'), findsNothing);
  });

  tradingTest('without the server for 9 hours: nothing is said about events',
      market: fallingMarket, (tester, app) async {
    await app.leave();
    app.setOnline(false);
    await app.comeBack(noon + awayHour);
    await app.leave();
    app.setOnline(true);
    await app.comeBack(noon + 9 * awayHour);
    expect(_in('Son girişinden bu yana'), findsOneWidget);
    expect(_in('Hesabında olanlar'), findsNothing);
    expect(_in('Emirlerinde ve temettüde hareket olmadı'), findsNothing);
  });

  tradingTest('a notice behind an open sheet, then away for a minute',
      market: () => fallingMarket(fallMs: noon + 30000), (tester, app) async {
    await app.buy(10);
    await app.stop(10, 4000);
    await app.openStock('C2');
    await app.openSheet('AL');
    await app.tickAt(noon + 30000);
    await app.tickAt(noon + 2 * awayHour);
    await app.leave();
    await app.comeBack(noon + 2 * awayHour + 60000);
    await _back(tester);
    expect(find.byType(BottomSheet), findsNothing);
    expect(_window, findsNothing);
    expect(find.text(_sale), findsOneWidget);
  });

  tradingTest('a lesson comes after the summary', lessonPopups: true,
      market: fallingMarket, (tester, app) async {
    await _leaveWithStop(app);
    final gate = app.source.refreshGate = Completer<RefreshResult>();
    await app.comeBack(noon + 2 * awayHour);
    await app.openStock();
    expect(app.account.awayPending, isTrue);
    expect(_window, findsNothing);
    gate.complete(RefreshResult.unchanged);
    await tester.pump();
    await app.account.idle;
    await tester.pumpAndSettle();
    expect(_window, findsOneWidget);
    expect(_in('Sen yokken'), findsOneWidget);
    await _tap(tester, 'Tamam');
    expect(_window, findsOneWidget);
    expect(_in('Al-sat'), findsOneWidget);
  });

  tradingTest('a lesson does not wait for the server', lessonPopups: true,
      market: fallingMarket, (tester, app) async {
    await _leaveWithStop(app);
    app.setOnline(false);
    final gate = app.source.refreshGate = Completer<RefreshResult>();
    await app.comeBack(noon + 2 * awayHour);
    await app.openStock();
    expect(_window, findsNothing);
    gate.complete(const RefreshResult.failed('offline'));
    await tester.pump();
    await app.account.idle;
    await tester.pumpAndSettle();
    expect(_in('Al-sat'), findsOneWidget);
  });

  tradingTest('the dividend lesson comes when the summary cannot be stored',
      lessonPopups: true,
      market: () => fallingMarket(dividends: const [
            DividendRecord(
                companyId: 'C1',
                announceMs: noon,
                exMs: noon + 1800000,
                amountPerShareKurus: 85),
          ]), (tester, app) async {
    await _leaveWithStop(app);
    app.account.failAwayShown = true;
    await app.comeBack(noon + 2 * awayHour);
    await _tap(tester, 'Tamam');
    expect(_window, findsOneWidget);
    expect(_in('Temettü'), findsOneWidget);
  });

  tradingTest('opens the portfolio from any screen', market: fallingMarket,
      (tester, app) async {
    await app.buy(20);
    await app.stop(10, 4000);
    await app.openStock();
    await app.leave();
    await app.comeBack(noon + 2 * awayHour);
    await _tap(tester, 'Portföyü aç');
    expect(_window, findsNothing);
    expect(find.byType(MonitorScreen), findsOneWidget);
    expect(find.text('Toplam değer'), findsOneWidget);
    expect(app.account.awaySummary, isNull);
    await _back(tester);
    expect(find.byType(MonitorScreen), findsNothing);
    expect(find.text('Seviye 3 · Uzman · Büyük ofis'), findsOneWidget);
  });

  for (final (scale, width) in [
    (1.0, 360.0), (1.0, 320.0), (2.0, 360.0), (2.0, 320.0), //
  ]) {
    tradingTest('31 days, ${scale * 100} % at $width dp', textScale: scale,
        market: monthMarket, (tester, app) async {
      tester.view.physicalSize = Size(width, 640);
      await app.buy(20);
      await app.stop(10, 4000);
      await app.leave();
      await app.comeBack(noon + 31 * awayDay);
      expect(tester.takeException(), isNull);
      for (final text in [
        '31 gündür yoktun',
        've 2 hareket daha',
        '7 günden eski haberlerin çoğu listede yok.',
      ]) {
        expect(_in(text), findsOneWidget, reason: text);
      }
      // The buttons are in view whatever the length of the list.
      expect(_in('Tamam').hitTestable(), findsOneWidget);
      expect(_in('Portföyü aç').hitTestable(), findsOneWidget);
      await _tap(tester, 've 2 hareket daha');
      expect(find.byType(MonitorScreen), findsOneWidget);
    });
  }

  tradingTest('an old sale is approximate', market: monthMarket,
      (tester, app) async {
    await _leaveWithStop(app);
    await app.comeBack(noon + 31 * awayDay);
    expect(_in(_sale), findsOneWidget);
    expect(_in('Eski satışların fiyatı yaklaşıktır.'), findsOneWidget);
  });

  tradingTest('English, and what a screen reader hears',
      locale: const Locale('en'), market: fallingMarket, (tester, app) async {
    final handle = tester.ensureSemantics();
    await _leaveWithStop(app);
    await app.comeBack(noon + 2 * awayHour);
    expect(
        _in('Your stop-loss sold 10 shares of Bulutkuşu Yazılım at ₺39.50. '
            'You received ₺394.60.'),
        findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('down 0.03%.* down by ₺26.40')),
        findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await _tap(tester, 'OK');
    handle.dispose();
  });
}
