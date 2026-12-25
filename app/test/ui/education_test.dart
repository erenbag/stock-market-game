import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stockgame/account_controller.dart';

import '../support/lesson_bundle.dart';
import '../support/trading_app.dart';

Future<void> _openList(WidgetTester tester) async {
  await tester.tap(find.text('Eğitim'));
  await tester.pumpAndSettle();
}

Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(target, 100,
      scrollable: find.byType(Scrollable).last);
  await tester.pumpAndSettle();
}

Future<void> _answer(WidgetTester tester, String option) async {
  await _scrollTo(tester, find.text(option));
  await tester.ensureVisible(find.text(option));
  await tester.pumpAndSettle();
  await tester.tap(find.text(option));
  await tester.pumpAndSettle();
}

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

void main() {
  group('the list', () {
    tradingTest('has the level, its lessons and the next one', height: 2000,
        startLevel: 1, (tester, app) async {
      await _openList(tester);
      expect(find.text('Seviyen'), findsOneWidget);
      expect(find.text('Seviye 1 · Stajyer'), findsOneWidget);
      expect(find.text('Sonraki: Yatırımcı'), findsOneWidget);
      for (final text in [
        '1. seviye', '0/5 ders', //
        '2. seviye', '0/8 ders',
        '3. seviye', '0/4 ders',
        'Al-sat', 'Komisyon', 'Tuzak: “Ucuzladı”', 'Çeşitlendirme',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(find.byKey(const ValueKey('lesson-al-sat')), findsOneWidget);
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('lesson-al-sat')),
              matching: find.text('Sıradaki ders')),
          findsOneWidget);
      expect(find.text('Sıradaki ders'), findsOneWidget);
      expect(find.text('Tamamlandı'), findsNothing);

      await app.account.completeLesson('al-sat');
      await app.account.completeLesson('komisyon');
      await tester.pump();
      expect(find.text('2/5 ders'), findsOneWidget);
      expect(find.text('Tamamlandı'), findsNWidgets(2));
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('lesson-emir-turleri')),
              matching: find.text('Sıradaki ders')),
          findsOneWidget);
    });

    tradingTest('the last level has no next one', (tester, app) async {
      await _openList(tester);
      expect(find.text('Seviye 3 · Uzman'), findsOneWidget);
      expect(find.textContaining('Sonraki'), findsNothing);
    });

    tradingTest('reads its rows as one button', (tester, app) async {
      final h = tester.ensureSemantics();
      await app.account.completeLesson('al-sat');
      await _openList(tester);
      expect(find.bySemanticsLabel(RegExp(r'^Al-sat\nTamamlandı$')),
          findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'^Emir türleri\nSıradaki ders$')),
          findsOneWidget);
      h.dispose();
    });

    tradingTest('claims nothing while the account is not there', offline: true,
        (tester, app) async {
      await _openList(tester);
      expect(find.text('Al-sat'), findsOneWidget);
      expect(find.text('5 ders'), findsOneWidget);
      expect(find.text('0/5 ders'), findsNothing);
      expect(find.text('Sıradaki ders'), findsNothing);
      expect(find.textContaining('Stajyer'), findsNothing);
    });

    tradingTest('works with a broken lesson file', height: 2000,
        bundle: LessonBundle(broken: {'komisyon'}), (tester, app) async {
      await _openList(tester);
      expect(find.text('Al-sat'), findsOneWidget);
      expect(find.text('Komisyon'), findsNothing);
      expect(find.text('Ders açılamadı'), findsOneWidget);
      await tester.tap(find.text('Ders açılamadı'));
      await tester.pumpAndSettle();
      expect(
          find.text('Bu dersin metni okunamadı. Öbür dersleri okuyabilirsin.'),
          findsOneWidget);
      await _back(tester);
      await tester.tap(find.text('Al-sat'));
      await tester.pumpAndSettle();
      expect(find.text('Mini görev', skipOffstage: false), findsOneWidget);
    });
  });

  group('a lesson', () {
    tradingTest('a wrong answer explains and can be tried again; '
        'the right one completes', height: 2000, startLevel: 1,
        (tester, app) async {
      await _openList(tester);
      await tester.tap(find.text('Komisyon'));
      await tester.pumpAndSettle();
      for (final text in [
        '1. seviye', 'Komisyon', 'Örnek', 'Mini görev',
        'Bir yanıta dokun.', 'Unutma: gerçek hayatta', //
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }

      await _answer(tester, '10 TL');
      expect(
          find.text('Yanlış. 10 TL, tek bir işlemin komisyonudur. '
              'Sen 10 işlem yaptın.', findRichText: true),
          findsOneWidget);
      expect(find.text('Yeniden deneyebilirsin.'), findsOneWidget);
      expect(app.account.progress!.lessonsDone, isEmpty);

      await _answer(tester, '1.000 TL');
      expect(find.textContaining('Oran yüzde 1 olsaydı', findRichText: true),
          findsOneWidget);
      expect(find.textContaining('tek bir işlemin', findRichText: true),
          findsNothing);

      await _answer(tester, '100 TL');
      expect(find.textContaining('Doğru. 10.000 TL', findRichText: true),
          findsOneWidget);
      expect(find.text('Ders tamamlandı · 1. seviyede 1/5 ders'),
          findsOneWidget);
      expect(find.text('Yeniden deneyebilirsin.'), findsNothing);
      expect(app.account.progress!.lessonsDone.keys, ['komisyon']);

      // It stays answered.
      await _answer(tester, '10 TL');
      expect(find.textContaining('Doğru. 10.000 TL', findRichText: true),
          findsOneWidget);

      await _back(tester);
      expect(find.text('1/5 ders'), findsOneWidget);
    });

    tradingTest('that is done says so and can be done again', height: 2000,
        startLevel: 1, (tester, app) async {
      await app.account.completeLesson('komisyon');
      await app.openLesson('komisyon');
      expect(find.text('Ders tamamlandı · 1. seviyede 1/5 ders'),
          findsOneWidget);
      expect(find.text('Bir yanıta dokun.'), findsOneWidget);
      await _answer(tester, '10 TL');
      expect(find.text('Yeniden deneyebilirsin.'), findsOneWidget);
    });

    tradingTest('without a note on real life has no heading for one',
        height: 2000, (tester, app) async {
      await app.openLesson('parayi-bolmek');
      expect(find.text('Mini görev'), findsOneWidget);
      expect(find.text('Unutma: gerçek hayatta'), findsNothing);
    });

    tradingTest('an unknown one is not a crash', (tester, app) async {
      await app.openLesson('yok');
      expect(find.text('Ders bulunamadı'), findsOneWidget);
    });
  });

  group('a lesson that cannot be stored says why', () {
    tradingTest('without internet and an account; later it can be tried again',
        height: 2000, startLevel: 1, offline: true, (tester, app) async {
      await _openList(tester);
      await tester.tap(find.text('Komisyon'));
      await tester.pumpAndSettle();
      await _answer(tester, '100 TL');
      expect(find.textContaining('Doğru. ', findRichText: true),
          findsOneWidget);
      expect(
          find.text('Ders tamamlandı olarak kaydedilemedi: hesabın henüz '
              'açılmadı. İnternet bağlantını kontrol edip tekrar dene.'),
          findsOneWidget);
      expect(find.textContaining('Ders tamamlandı ·'), findsNothing);

      app.connect();
      await tester.tap(find.text('Tekrar dene'));
      await tester.pumpAndSettle();
      expect(find.text('Ders tamamlandı · 1. seviyede 1/5 ders'),
          findsOneWidget);
      expect(find.text('Tekrar dene'), findsNothing);
      expect(app.account.progress!.lessonsDone.keys, ['komisyon']);
    });

    tradingTest('once the account is there it is stored without a tap',
        height: 2000, startLevel: 1, offline: true, (tester, app) async {
      await app.openLesson('komisyon');
      await _answer(tester, '100 TL');
      expect(find.textContaining('hesabın henüz açılmadı'), findsOneWidget);
      app.connect();
      await app.market.refreshNow();
      await app.account.idle;
      await tester.pumpAndSettle();
      expect(find.text('Ders tamamlandı · 1. seviyede 1/5 ders'),
          findsOneWidget);
      expect(app.account.progress!.lessonsDone.keys, ['komisyon']);
    });

    tradingTest('that is tried once; a full disk then is the new reason',
        height: 2000, startLevel: 1, offline: true, (tester, app) async {
      await app.openLesson('komisyon');
      await _answer(tester, '100 TL');
      app.account.failNextLesson = true;
      app.connect();
      await app.market.refreshNow();
      await app.account.idle;
      await tester.pumpAndSettle();
      expect(app.account.failNextLesson, isFalse); // it was tried
      // The next write would work, so a second try would have stored it.
      app.account.closeTrading(null);
      await tester.pumpAndSettle();
      expect(app.account.progress!.lessonsDone, isEmpty);
      expect(find.textContaining('Telefonunda yer açıp'), findsOneWidget);
    });

    tradingTest('a wrong answer is not stored when the account comes',
        height: 2000, startLevel: 1, offline: true, (tester, app) async {
      await app.openLesson('komisyon');
      await _answer(tester, '10 TL');
      app.connect();
      await app.market.refreshNow();
      await app.account.idle;
      await tester.pumpAndSettle();
      expect(app.account.progress!.lessonsDone, isEmpty);
    });

    tradingTest('when the write fails', height: 2000, startLevel: 1,
        (tester, app) async {
      await app.openLesson('komisyon');
      app.account.failNextLesson = true;
      await _answer(tester, '100 TL');
      expect(
          find.text('Ders tamamlandı olarak kaydedilemedi. Telefonunda yer '
              'açıp tekrar dene.'),
          findsOneWidget);
      await tester.tap(find.text('Tekrar dene'));
      await tester.pumpAndSettle();
      expect(find.text('Ders tamamlandı · 1. seviyede 1/5 ders'),
          findsOneWidget);
    });

    tradingTest('when the account is from a newer version', height: 2000,
        offline: true, (tester, app) async {
      app.account.closeTrading(TradeBlock.appOutdated);
      await app.openLesson('komisyon');
      await _answer(tester, '100 TL');
      expect(
          find.text('Ders tamamlandı olarak kaydedilemedi: hesap kaydın '
              'uygulamanın daha yeni bir sürümüne ait. Uygulamayı güncelle.'),
          findsOneWidget);
      expect(find.text('Tekrar dene'), findsNothing);
    });
  });

  group('a drawing', () {
    tradingTest('of one candle is filled, labelled and read out',
        height: 2000, (tester, app) async {
      final h = tester.ensureSemantics();
      await app.openLesson('mum-grafikleri');
      expect(
          find.bySemanticsLabel('Örnek mum, yükseliş: açılış 40,00, en yüksek '
              '43,00, en düşük 39,00, kapanış 42,00'),
          findsOneWidget);
      expect(
          find.byKey(const ValueKey('lesson-candles')),
          paints
            ..rect(
                color: const Color(0xFF4ADE80), style: PaintingStyle.fill));
      h.dispose();
    });

    tradingTest('of several has falling ones filled too', height: 2000,
        (tester, app) async {
      final h = tester.ensureSemantics();
      await app.openLesson('haber');
      expect(
          find.bySemanticsLabel('Örnek grafik, 4 mum. 1. mum yükseliş, kapanış '
              '50,00. 2. mum yükseliş, kapanış 53,00. 3. mum düşüş, kapanış '
              '52,80. 4. mum yükseliş, kapanış 53,00.'),
          findsOneWidget);
      expect(
          find.byKey(const ValueKey('lesson-candles')),
          paints
            ..rect(color: const Color(0xFF4ADE80), style: PaintingStyle.fill)
            ..rect(color: const Color(0xFF4ADE80), style: PaintingStyle.fill)
            ..rect(color: const Color(0xFFEF4444), style: PaintingStyle.fill)
            ..rect(color: const Color(0xFF4ADE80), style: PaintingStyle.fill));
      h.dispose();
    });
  });

  tradingTest('English screen text around a lesson', height: 2000,
      startLevel: 1, locale: const Locale('en'), (tester, app) async {
    await tester.tap(find.text('Learn'));
    await tester.pumpAndSettle();
    expect(find.text('Level 1 · Intern'), findsOneWidget);
    expect(find.text('0/5 lessons'), findsOneWidget);
    // The lessons themselves are only in Turkish for now.
    await tester.tap(find.text('Komisyon'));
    await tester.pumpAndSettle();
    expect(find.text('Mini task'), findsOneWidget);
  });
}
