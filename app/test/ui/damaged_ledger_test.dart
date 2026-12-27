import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:stockgame/account_controller.dart';

import '../support/trading_app.dart';
import '../support/trading_desk.dart';

const _reason = 'Hesap kaydın bozulmuş, açılamıyor. Telefonunda yer açmak '
    'bunu düzeltmez.';
const _question = '100.000 TL ile baştan başlarsın. Eski kayıt telefonunda '
    'saklanır, ama oyunda açılmaz.';
final _startOver = find.widgetWithText(TextButton, 'Yeniden başla');
final _confirm = find.descendant(
    of: find.byType(AlertDialog),
    matching: find.widgetWithText(FilledButton, 'Yeniden başla'));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  tradingTest('the portfolio says so, asks once more and goes on without a '
      'restart', (tester, app) async {
    await app.buy(10);
    await app.openPortfolio();
    await app.damageLedger();
    expect(find.text(_reason), findsOneWidget);
    // The advice for a full disk, and its button.
    expect(find.textContaining('yer aç,'), findsNothing);
    expect(find.text('Tekrar dene'), findsNothing);

    await _tap(tester, _startOver);
    expect(find.text(_question), findsOneWidget);
    await _tap(tester, find.text('Vazgeç'));
    expect(app.account.startOvers, 0);
    expect(app.trades, 1);
    expect(find.text(_reason), findsOneWidget);

    await _tap(tester, _startOver);
    await _tap(tester, _confirm);
    expect(find.text(_reason), findsNothing);
    expect(find.text('Nakit ₺100.000,00'), findsOneWidget);
    expect(app.trades, 0);
    await app.buy(10);
    await tester.pumpAndSettle();
    expect(find.text('Nakit ₺99.578,58'), findsOneWidget);
  });

  tradingTest('the button is off while it runs', (tester, app) async {
    await app.openPortfolio();
    await app.damageLedger();
    final hold = app.account.hold = Completer<void>();
    await _tap(tester, _startOver);
    await _tap(tester, _confirm);
    expect(tester.widget<TextButton>(_startOver).onPressed, isNull);
    await tester.tap(_startOver);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    hold.complete();
    await tester.pumpAndSettle();
    expect(app.account.startOvers, 1);
    expect(find.text(_reason), findsNothing);
  });

  tradingTest('a failure is said and can be tried again', (tester, app) async {
    await app.openPortfolio();
    await app.damageLedger();
    app.account.failNextStartOver = true;
    await _tap(tester, _startOver);
    await _tap(tester, _confirm);
    const failed = 'Yeniden başlanamadı. Eski kaydın yerinde duruyor. '
        'Telefonunda yer azsa biraz yer aç, sonra tekrar dene.';
    expect(find.text(failed), findsOneWidget);
    await _tap(tester, _startOver);
    await _tap(tester, _confirm);
    expect(find.text(failed), findsNothing);
    expect(find.text(_reason), findsNothing);
  });

  tradingTest('the profile has it too', (tester, app) async {
    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();
    expect(find.text(_reason), findsNothing);
    await app.damageLedger();
    expect(find.text(_reason).hitTestable(), findsOneWidget);
    await _tap(tester, _startOver);
    await _tap(tester, _confirm);
    expect(find.text(_reason), findsNothing);
    expect(find.text('1 · Stajyer').hitTestable(), findsOneWidget);
  });

  tradingTest('and so has an open trade sheet', (tester, app) async {
    await app.openStock();
    await app.openSheet('AL');
    await app.damageLedger();
    expect(find.text(_reason), findsOneWidget);
    await _tap(tester, _startOver);
    await _tap(tester, _confirm);
    expect(find.text(_reason), findsNothing);
    await tester.tap(find.byKey(const ValueKey('trade-confirm')));
    await tester.pumpAndSettle();
    expect(app.trades, 1);
  });

  for (final block in [TradeBlock.storage, TradeBlock.appOutdated]) {
    tradingTest('$block has no such button', (tester, app) async {
      await app.openPortfolio();
      app.account.closeTrading(block);
      await tester.pumpAndSettle();
      expect(_startOver, findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Profil'));
      await tester.pumpAndSettle();
      expect(_startOver, findsNothing);
    });
  }

  tradingTest('a lesson is stored once the account is new',
      height: 2000, startLevel: 1, (tester, app) async {
    await app.openLesson('komisyon');
    await app.damageLedger();
    app.account.failNextLesson = true;
    await tester.tap(find.text('100 TL'));
    await tester.pumpAndSettle();
    expect(
        find.text('Ders tamamlandı olarak kaydedilemedi: hesap kaydın '
            'bozulmuş.'),
        findsOneWidget);
    expect(find.text('Tekrar dene'), findsNothing);
    await _tap(tester, _startOver);
    await _tap(tester, _confirm);
    expect(find.text('Ders tamamlandı · 1. seviyede 1/5 ders'), findsOneWidget);
    expect(app.account.progress!.lessonsDone.keys, ['komisyon']);
  });

  tradingTest('a lesson that meets the damage says so and has the button',
      height: 2000, startLevel: 1, (tester, app) async {
    await app.openLesson('komisyon');
    app.damageLessons();
    await tester.tap(find.text('100 TL'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isA<SqliteException>());
    expect(app.account.tradeBlock(noon), TradeBlock.ledgerDamaged);
    expect(
        find.text('Ders tamamlandı olarak kaydedilemedi: hesap kaydın '
            'bozulmuş.'),
        findsOneWidget);
    expect(find.textContaining('yer aç'), findsNothing);
    await _tap(tester, _startOver);
    await _tap(tester, _confirm);
    expect(find.text('Ders tamamlandı · 1. seviyede 1/5 ders'), findsOneWidget);
  });

  tradingTest('the answer counts after a pause, also if the ledger would open',
      (tester, app) async {
    await app.buy(10);
    await app.openPortfolio();
    await app.damageLedger();
    app.sql('ALTER TABLE gone RENAME TO market_cursor');
    app.sql('PRAGMA user_version = 2');
    await _tap(tester, _startOver);
    for (final state in [AppLifecycleState.paused, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(state);
      await tester.pumpAndSettle();
      await app.account.idle;
    }
    await _tap(tester, _confirm);
    // It does open, and nothing is wrong with it.
    expect(
        find.text('Hesap kaydın sağlam, kaldığın yerden devam edebilirsin.'),
        findsOneWidget);
    await _tap(tester, find.text('Tamam'));
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text(_reason), findsNothing);
    expect(find.text('Nakit ₺99.578,58'), findsOneWidget);
    expect(app.trades, 1);
  });

  tradingTest('a level reached again has its window again',
      startLevel: 2, levelUp: true, (tester, app) async {
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Devam'));
    await app.openPortfolio();
    await app.damageLedger();
    await _tap(tester, _startOver);
    await _tap(tester, _confirm);
    expect(app.account.progress!.level, 1);

    app.sql('INSERT INTO level_events SELECT 2, applied_ms FROM market_cursor');
    app.sql('UPDATE progress SET level = 2');
    await app.account.markNewsSeen(noon); // reads the progress again
    await tester.pumpAndSettle();
    expect(find.text('2. seviyeye geçtin'), findsOneWidget);
    await _tap(tester, find.text('Devam'));
  });

  tradingTest('English', locale: const Locale('en'), (tester, app) async {
    await app.openPortfolio();
    await app.damageLedger();
    expect(
        find.text('Your saved account is damaged and cannot be opened. Freeing '
            'up space on your phone will not fix this.'),
        findsOneWidget);
    await _tap(tester, find.text('Start over'));
    expect(
        find.text('You start again with 100,000 TL. The old account is kept on '
            'your phone, but the game will not open it.'),
        findsOneWidget);
    await _tap(tester, find.text('Cancel'));
  });
}
