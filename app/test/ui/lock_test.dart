import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stockgame/data/market_snapshot.dart';

import '../support/level_market.dart';
import '../support/trading_app.dart';
import '../support/trading_desk.dart' show noon;

Finder get _sheet => find.byType(BottomSheet);
Finder get _stop => find.byKey(const ValueKey('stop-C1'));
Finder _on(Finder parent, Finder child) =>
    find.descendant(of: parent, matching: child);

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

bool _enabled(WidgetTester tester, String button) =>
    tester
        .widget<FilledButton>(find.ancestor(
            of: find.text(button), matching: find.byType(FilledButton)))
        .onPressed !=
    null;

/// Has 10 C1 with a stop-loss from before it was locked.
Future<void> _oldStop(TradingApp app) async {
  await app.buy(9);
  app.sql("INSERT INTO stop_orders VALUES "
      "(1, 'old', 'C1', 9, 4000, 'active', $noon, NULL)");
  await app.buy(1);
}

/// Has 100 units of TKFN from before it was locked.
Future<void> _oldFund(TradingApp app) async {
  app.sql("INSERT INTO positions VALUES ('TKFN', 'fund', 100000000, 11820)");
  await app.buy(1);
}

void main() {
  void test(String name, Future<void> Function(WidgetTester, TradingApp) body,
          {int startLevel = 1,
          bool offline = false,
          Locale locale = const Locale('tr'),
          MarketSnapshot Function() market = fundMarket}) =>
      tradingTest(name, body,
          startLevel: startLevel,
          offline: offline,
          locale: locale,
          market: market);

  group('the stop-loss', () {
    test('is locked at level 1 and leads to the level window',
        (tester, app) async {
      final h = tester.ensureSemantics();
      await app.buy(10);
      await app.openPortfolio();
      expect(_on(_stop, find.text('Zarar kes · 2. seviyede açılır')),
          findsOneWidget);
      expect(_on(_stop, find.byIcon(Icons.lock_outline)), findsOneWidget);
      expect(find.text('Zarar kes koy'), findsNothing);
      expect(
          find.bySemanticsLabel(
              'Zarar kes, 2. seviyede açılır, Bulutkuşu Yazılım'),
          findsOneWidget);
      await _tap(tester, _stop);
      expect(_on(_sheet, find.text('Seviye 1 · Stajyer')), findsOneWidget);
      h.dispose();
    });

    test('that is active is shown and can be cancelled, not replaced',
        (tester, app) async {
      await _oldStop(app);
      await app.openPortfolio();
      expect(_on(_stop, find.text('Zarar kes ₺40,00 · 9 adet')),
          findsOneWidget);
      await _tap(tester, _stop);
      expect(
          find.text('Bu emri iptal edersen yenisini ancak 2. seviyede '
              'koyabilirsin.'),
          findsOneWidget);
      expect(find.textContaining('Değiştirmek için'), findsNothing);
      await _tap(tester, find.byKey(const ValueKey('stop-cancel')));
      expect(find.text('Zarar kes iptal edildi.'), findsOneWidget);
      expect(_on(_stop, find.text('Zarar kes · 2. seviyede açılır')),
          findsOneWidget);
    });

    test('opens at once when the level rises', market: levelMarket,
        (tester, app) async {
      await almostLevelTwo(app);
      await app.openPortfolio();
      expect(_on(_stop, find.byIcon(Icons.lock_outline)), findsOneWidget);
      expect(await app.account.completeLesson('fon-ve-risk'), isTrue);
      await tester.pumpAndSettle();
      expect(_on(_stop, find.text('Zarar kes koy')), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline), findsNothing);
      await tester.tap(find.text('Devam'));
      await tester.pumpAndSettle();
      await _tap(tester, _stop);
      expect(find.byKey(const ValueKey('stop-confirm')), findsOneWidget);
    });

    test('is open at level 2', startLevel: 2, (tester, app) async {
      await app.buy(10);
      await app.openPortfolio();
      expect(_on(_stop, find.text('Zarar kes koy')), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline), findsNothing);
    });
  });

  group('a sector fund', () {
    test('has a lock in the list; the others do not', (tester, app) async {
      final h = tester.ensureSemantics();
      await tester.tap(find.bySemanticsLabel('Monitör'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fon'));
      await tester.pumpAndSettle();
      for (final id in ['TKFN', 'ENFN', 'GDFN', 'ULFN', 'SGFN']) {
        final row = find.byKey(ValueKey('row-$id'));
        expect(_on(row, find.text('2. seviyede açılır')), findsOneWidget,
            reason: id);
        expect(_on(row, find.byIcon(Icons.lock_outline)), findsOneWidget);
      }
      expect(find.text('2. seviyede açılır'), findsNWidgets(5));
      expect(find.byKey(const ValueKey('row-KMBR')), findsOneWidget);
      expect(
          find.bySemanticsLabel(RegExp('^Teknoloji Sektör Fonu, .*, 2. '
              'seviyede açılır, ')),
          findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('row-TKFN')));
      await tester.pumpAndSettle();
      expect(find.text('TKFN · Risk 6/7'), findsOneWidget);
      h.dispose();
    });

    test('cannot be bought, and the screen says why', (tester, app) async {
      await app.openFund('TKFN');
      expect(_enabled(tester, 'AL'), isFalse);
      expect(find.text('Sektör fonu alımı 2. seviyede açılır.'),
          findsOneWidget);
      expect(find.text('Elinde bu fondan yok.'), findsOneWidget);
      await _tap(tester, find.text('Şartları gör'));
      expect(_on(_sheet, find.text('Hedef değer')), findsOneWidget);
    });

    test('that is held can be sold', (tester, app) async {
      await _oldFund(app);
      await app.openFund('TKFN');
      expect(_enabled(tester, 'AL'), isFalse);
      expect(_enabled(tester, 'SAT'), isTrue);
      expect(
          find.text('Sektör fonu alımı 2. seviyede açılır. Elindeki payı '
              'satabilirsin.'),
          findsOneWidget);
      await app.openSheet('SAT');
      await _tap(tester, find.byKey(const ValueKey('fund-confirm')));
      expect(find.textContaining('Satış emrin bekliyor'), findsOneWidget);
    });

    test('is open at level 2', startLevel: 2, (tester, app) async {
      await app.openFund('TKFN');
      expect(_enabled(tester, 'AL'), isTrue);
      expect(find.text('Şartları gör'), findsNothing);
    });

    test('other funds are open at level 1', (tester, app) async {
      await app.openFund();
      expect(_enabled(tester, 'AL'), isTrue);
      expect(find.text('Şartları gör'), findsNothing);
    });

    test('nothing is called locked while the level is unknown', offline: true,
        (tester, app) async {
      app.connect();
      app.source.clock.synced = false;
      await app.market.refreshNow();
      await app.account.idle;
      expect(app.account.progress, isNull);
      await app.openFund('TKFN');
      expect(find.text('Teknoloji Sektör Fonu'), findsOneWidget);
      expect(_enabled(tester, 'AL'), isTrue);
      expect(find.textContaining('seviyede açılır'), findsNothing);
    });

    test('in English', locale: const Locale('en'), (tester, app) async {
      await _oldFund(app);
      await app.openFund('TKFN');
      expect(
          find.text('Buying sector funds unlocks at level 2. You can sell the '
              'units you own.'),
          findsOneWidget);
      expect(find.text('See what it takes'), findsOneWidget);
    });
  });
}
