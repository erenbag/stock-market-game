import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stockgame/data/market_repository.dart';
import 'package:stockgame/data/schema.dart';

import '../support/chart_market.dart';
import '../support/trading_app.dart';
import '../support/trading_desk.dart' show noon;

Future<void> _open(WidgetTester tester,
    {String monitor = 'Monitör', String section = 'Değer'}) async {
  await tester.tap(find.bySemanticsLabel(monitor));
  await tester.pumpAndSettle();
  await tester.tap(find.text(section));
  await tester.pumpAndSettle();
}

Future<void> _sort(WidgetTester tester, String column) async {
  await tester.tap(find.byKey(ValueKey('value-$column')));
  await tester.pumpAndSettle();
}

/// The ids of the rows from top to bottom.
List<String> _order(WidgetTester tester) {
  final ids = ['FNDK', 'DRSU', 'CYBH', 'AKMH'];
  double top(String id) =>
      tester.getTopLeft(find.byKey(ValueKey('value-row-$id'))).dy;
  return ids..sort((a, b) => top(a).compareTo(top(b)));
}

Finder _inRow(String id, String text) => find.descendant(
    of: find.byKey(ValueKey('value-row-$id')), matching: find.text(text));

void main() {
  tradingTest('names, prices and ratios, by name at first',
      market: valuationMarket, (tester, app) async {
    final h = tester.ensureSemantics();
    await _open(tester);
    expect(_order(tester), ['AKMH', 'CYBH', 'DRSU', 'FNDK']);
    for (final text in ['Fındıkvadi Gıda', 'FNDK', '40,00', '12,82', '1,67']) {
      expect(_inRow('FNDK', text), findsOneWidget, reason: text);
    }
    for (final text in ['11,45', '9,16', '0,94']) {
      expect(_inRow('AKMH', text), findsOneWidget, reason: text);
    }
    // One of the four reports is missing.
    for (final text in ['30,20', '—', '1,32']) {
      expect(_inRow('CYBH', text), findsOneWidget, reason: text);
    }
    expect(_inRow('DRSU', '—'), findsNWidgets(3));
    expect(
        find.text('— : hesaplanamıyor. Fiyat ya da bilanço eksik, son 4 '
            'bilançonun toplamı kâr değil ya da defter değeri yok.'),
        findsOneWidget);
    expect(
        find.bySemanticsLabel('Çizgi olan yerde oran hesaplanamıyor: Fiyat ya '
            'da bilanço eksik, son 4 bilançonun toplamı kâr değil ya da defter '
            'değeri yok.'),
        findsOneWidget);
    expect(
        find.bySemanticsLabel(
            'Fındıkvadi Gıda, fiyat 40,00, F/K 12,82, PD/DD 1,67'),
        findsOneWidget);
    expect(
        find.bySemanticsLabel(
            'Çaybahçe İçecek, fiyat 30,20, F/K hesaplanamıyor, PD/DD 1,32'),
        findsOneWidget);
    expect(
        find.bySemanticsLabel('Derinsu Petrol, fiyat yok, '
            'F/K hesaplanamıyor, PD/DD hesaplanamıyor'),
        findsOneWidget);
    expect(find.textContaining(RegExp('ucuz|pahalı', caseSensitive: false)),
        findsNothing);
    h.dispose();
  });

  tradingTest('a heading sorts, again the other way; dashes stay last',
      market: valuationMarket, (tester, app) async {
    final h = tester.ensureSemantics();
    await _open(tester);
    expect(find.text('Ad ▲'), findsOneWidget);
    expect(find.bySemanticsLabel('Ad, artan sırada'), findsOneWidget);
    await _sort(tester, 'pe');
    expect(_order(tester), ['AKMH', 'FNDK', 'CYBH', 'DRSU']);
    expect(find.text('F/K ▲'), findsOneWidget);
    expect(find.text('Ad'), findsOneWidget);
    await _sort(tester, 'pe');
    expect(_order(tester), ['FNDK', 'AKMH', 'CYBH', 'DRSU']);
    expect(find.text('F/K ▼'), findsOneWidget);
    expect(find.bySemanticsLabel('F/K, azalan sırada'), findsOneWidget);
    await _sort(tester, 'pb');
    expect(_order(tester), ['AKMH', 'CYBH', 'FNDK', 'DRSU']);
    await _sort(tester, 'price');
    expect(_order(tester), ['AKMH', 'CYBH', 'FNDK', 'DRSU']);
    await _sort(tester, 'name');
    await _sort(tester, 'name');
    expect(_order(tester), ['FNDK', 'DRSU', 'CYBH', 'AKMH']);
    h.dispose();
  });

  tradingTest('a new tick brings a new price and new ratios',
      market: () => valuationMarket(nextFndk: 4400), (tester, app) async {
    await _open(tester);
    expect(_inRow('FNDK', '40,00'), findsOneWidget);
    await app.tickAt(noon + 10000);
    // 44.00 x 1000000 / 3120000.00 and 44.00 / 24.00.
    for (final text in ['44,00', '14,10', '1,83']) {
      expect(_inRow('FNDK', text), findsOneWidget, reason: text);
    }
  });

  tradingTest('a report counts only once the clock is checked',
      market: () => valuationMarket(nextFndk: 4400, nextReports: const [
            EarningsRecord(
                companyId: 'FNDK',
                timeMs: noon + 600000,
                netIncomeKurus: 18000000,
                bookValuePerShareKurus: 2750),
          ]), (tester, app) async {
    await _open(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    app.now = noon + 1200000;
    final refresh = app.source.refreshGate = Completer<RefreshResult>();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    // The price is that of the other screens, the reports are the old ones.
    for (final text in ['44,00', '14,10', '1,83']) {
      expect(_inRow('FNDK', text), findsOneWidget, reason: text);
    }
    refresh.complete(RefreshResult.unchanged);
    await tester.pumpAndSettle();
    // 44.00 x 1000000 / (360000.00 x 13) and 44.00 / 27.50.
    for (final text in ['44,00', '9,40', '1,60']) {
      expect(_inRow('FNDK', text), findsOneWidget, reason: text);
    }
  });

  // High enough for the note, which is twice as long in the test font.
  tradingTest('large text puts the numbers below the name',
      market: valuationMarket, textScale: 2, height: 1200, (tester, app) async {
    await _open(tester);
    expect(_inRow('AKMH', 'Fiyat 11,45'), findsOneWidget);
    expect(_inRow('AKMH', 'F/K 9,16'), findsOneWidget);
    expect(_inRow('AKMH', 'PD/DD 0,94'), findsOneWidget);
    expect(tester.getTopLeft(_inRow('AKMH', 'F/K 9,16')).dy,
        greaterThan(tester.getBottomLeft(_inRow('AKMH', 'Akımhane Enerji')).dy));
  });

  tradingTest('locked at level 2: what it is and when it opens', startLevel: 2,
      market: valuationMarket, (tester, app) async {
    await _open(tester);
    expect(find.text('Değer tablosu 3. seviyede açılır'), findsOneWidget);
    expect(
        find.text('Hisselerin fiyatını, şirketin kârıyla (F/K) ve defter '
            'değeriyle (PD/DD) yan yana gösterir.'),
        findsOneWidget);
    expect(find.text('Fındıkvadi Gıda'), findsNothing);
    final text = tester.getRect(find.text('Şartları gör'));
    final button = tester.getRect(find.byType(FilledButton));
    expect(text.left - button.left, greaterThanOrEqualTo(16));
    expect(button.right - text.right, greaterThanOrEqualTo(16));
    await tester.tap(find.text('Şartları gör'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
  });

  tradingTest('it offers its lesson, a locked one does not',
      market: valuationMarket, lessonPopups: true, (tester, app) async {
    await app.account.markPopupSeen('haber');
    await tester.pump();
    await _open(tester);
    expect(
        find.descendant(
            of: find.byType(AlertDialog), matching: find.text('F/K oranı')),
        findsOneWidget);
    await tester.tap(find.text('Şimdi değil'));
    await tester.pumpAndSettle();
  });

  tradingTest('no lesson while it is locked', startLevel: 2,
      market: valuationMarket, lessonPopups: true, (tester, app) async {
    await _open(tester);
    expect(find.text('Değer tablosu 3. seviyede açılır'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
  });

  tradingTest('in English', market: valuationMarket,
      locale: const Locale('en'), (tester, app) async {
    final h = tester.ensureSemantics();
    await _open(tester, monitor: 'Monitor', section: 'Value');
    expect(find.text('P/E'), findsOneWidget);
    expect(
        find.text('— : cannot be calculated. The price or a report is missing, '
            'the last 4 reports together are not a profit, or there is no book '
            'value.'),
        findsOneWidget);
    expect(
        find.bySemanticsLabel('Where there is a dash, the ratio cannot be '
            'calculated: The price or a report is missing, the last 4 reports '
            'together are not a profit, or there is no book value.'),
        findsOneWidget);
    expect(
        find.bySemanticsLabel(
            'Fındıkvadi Gıda, price 40.00, P/E 12.82, P/B 1.67'),
        findsOneWidget);
    h.dispose();
  });
}
