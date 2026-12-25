import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/ui/education/lesson_screen.dart';
import 'package:stockgame/ui/theme.dart';

import '../support/lesson_bundle.dart';
import '../support/level_market.dart';
import '../support/trading_app.dart';
import '../support/trading_desk.dart' show noon;

Finder get _sheet => find.byType(BottomSheet);
Finder get _window => find.byType(AlertDialog);
Finder _in(Finder window, String text) =>
    find.descendant(of: window, matching: find.text(text));

Finder _on(Finder window, Finder child) =>
    find.descendant(of: window, matching: child);

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

Future<void> _openSheet(WidgetTester tester) =>
    _tap(tester, find.textContaining(RegExp('^(Seviye|Level) . · .* · ')));

void _expectAll(Finder window, List<String> texts) {
  for (final text in texts) {
    expect(_in(window, text), findsOneWidget, reason: text);
  }
}

const _resets = 'Bir gün hedefin altında ya da tek hissede %50 sınırının '
    'üstünde kapanırsa gün sayısı sıfırdan başlar.';

void main() {
  group('the level window', () {
    tradingTest('of a new player', startLevel: 1, (tester, app) async {
      await _openSheet(tester);
      _expectAll(_sheet, [
        'Seviye 1 · Stajyer',
        'Sonraki seviye: Yatırımcı · Küçük ofis',
        'Hedef değer',
        '₺100.000,00 / ₺102.000,00',
        'Hedefe ₺2.000,00 var.',
        'Art arda gün',
        '0/3 gün',
        'Hedefin üstünde kapanan piyasa günleri. Gün, saat 00.00 olunca '
            'kapanır.',
        'En büyük hissenin payı',
        '%0,0',
        'Tamam: en çok %50 olabilir.',
        '1. seviye dersleri',
        '0/5 ders',
        'Kalan: Al-sat, Emir türleri, Komisyon, Parayı bölmek, Fon ve risk '
            'değeri',
        _resets,
        'Derslere git',
      ]);
    });

    tradingTest('two good days and four lessons later', startLevel: 1,
        market: levelMarket, (tester, app) async {
      await app.buy(1000);
      for (final id in levelOneLessons.take(4)) {
        await app.account.completeLesson(id);
      }
      await app.jumpTo(close3);
      await _openSheet(tester);
      _expectAll(_sheet, [
        '₺102.857,90 / ₺102.000,00',
        'Tamam: toplam değerin hedefin üstünde.',
        '2/3 gün',
        '%43,7',
        'Tamam: en çok %50 olabilir.',
        '4/5 ders',
        'Kalan: Fon ve risk değeri',
      ]);
    });

    tradingTest('too much in one stock', startLevel: 1, (tester, app) async {
      await app.buy(1300);
      await _openSheet(tester);
      _expectAll(_sheet, ['%54,7', 'En çok %50 olabilir.']);
      final bars = tester.widgetList<LinearProgressIndicator>(_on(
          _sheet, find.byType(LinearProgressIndicator)));
      expect([for (final bar in bars) bar.color], [
        AppColors.accent, AppColors.accent, //
        AppColors.warning, AppColors.accent,
      ]);
    });

    tradingTest('with a stock whose price is missing', startLevel: 1,
        (tester, app) async {
      app.sql("INSERT INTO positions VALUES ('GONE', 'stock', 10, 1000)");
      await app.buy(1);
      await _openSheet(tester);
      _expectAll(_sheet, [
        '— / ₺102.000,00',
        'Toplam değerin şu an hesaplanamıyor: bir fiyat eksik.',
        '—',
        'En çok %50 olabilir.',
      ]);
    });

    final few = LessonBundle();
    tradingTest('reads only the lessons that it names', startLevel: 1,
        bundle: few, (tester, app) async {
      for (final id in levelOneLessons.take(3)) {
        await app.account.completeLesson(id);
      }
      await tester.pump();
      await _openSheet(tester);
      expect(_in(_sheet, 'Kalan: Parayı bölmek, Fon ve risk değeri'),
          findsOneWidget);
      expect(few.asked, ['parayi-bolmek', 'fon-ve-risk']);
    });

    tradingTest('names the lessons of the new level when it rises below it',
        startLevel: 1, market: levelMarket, (tester, app) async {
      await almostLevelTwo(app);
      await _openSheet(tester);
      await app.account.completeLesson('fon-ve-risk');
      await tester.pumpAndSettle();
      _expectAll(_sheet, ['Seviye 2 · Yatırımcı', '0/8 ders']);
      expect(_on(_sheet, find.textContaining('Kalan: Mum grafikleri, ')),
          findsOneWidget);
    });

    tradingTest('a condition that was met stays met', startLevel: 1,
        market: () => levelMarket(later: 4000), (tester, app) async {
      await almostLevelTwo(app);
      await _openSheet(tester);
      _expectAll(_sheet, [
        '₺97.857,90 / ₺102.000,00',
        '3/3 gün',
        'Tamam: portföyün düşse de bu şart kaybolmaz.',
        '4/5 ders',
      ]);
      expect(_in(_sheet, 'Tamam: 3 gün sağlandı.'), findsNWidgets(2));
      expect(_in(_sheet, _resets), findsNothing);
    });

    tradingTest('all lessons done', startLevel: 1, (tester, app) async {
      for (final id in levelOneLessons) {
        await app.account.completeLesson(id);
      }
      await tester.pump();
      await _openSheet(tester);
      _expectAll(_sheet, ['5/5 ders', 'Tamam: bütün dersler bitti.']);
    });

    tradingTest('says so when the days are not counted yet', startLevel: 1,
        (tester, app) async {
      app.account.hideCheck = true;
      await _openSheet(tester);
      _expectAll(_sheet, ['—/3 gün', '0/5 ders']);
      expect(_in(_sheet, 'Şu an en yüksek seviyedesin.'), findsNothing);
    });

    tradingTest('follows the price', startLevel: 1,
        market: () => tradingMarket(c1: {2: 4500}), (tester, app) async {
      await app.buy(1000);
      await _openSheet(tester);
      expect(_in(_sheet, '₺99.957,90 / ₺102.000,00'), findsOneWidget);
      await app.tickAt(noon + 20000);
      expect(_in(_sheet, '₺102.857,90 / ₺102.000,00'), findsOneWidget);
    });

    tradingTest('of the last level', (tester, app) async {
      await _openSheet(tester);
      _expectAll(_sheet, [
        'Seviye 3 · Uzman',
        'Büyük ofis',
        'Şu an en yüksek seviyedesin.',
        'Seviyen kalıcıdır; portföyün düşse de değişmez.',
        'Açık araçların',
        'Zarar kes',
        'Sektör fonları',
        'Mum grafiği',
        'Göstergeler',
        'Değer tablosu',
      ]);
      expect(_in(_sheet, 'Hedef değer'), findsNothing);
      await _tap(tester, _in(_sheet, 'Tamam'));
      expect(_sheet, findsNothing);
    });

    tradingTest('leads to the lessons from the monitor too', startLevel: 1,
        (tester, app) async {
      await app.buy(10);
      await app.openPortfolio();
      final locked = find.byKey(const ValueKey('stop-C1'));
      await tester.ensureVisible(locked);
      await _tap(tester, locked);
      await _tap(tester, find.text('Derslere git'));
      expect(_sheet, findsNothing);
      expect(find.text('← Ofis'), findsNothing);
      expect(find.text('Sıradaki ders'), findsOneWidget);
    });

    tradingTest('opens from the lesson list; the profile has the level too',
        startLevel: 2, (tester, app) async {
      await _tap(tester, find.text('Eğitim'));
      await _tap(tester, find.text('Seviyen'));
      expect(_in(_sheet, '₺100.000,00 / ₺110.000,00'), findsOneWidget);
      expect(_in(_sheet, '0/7 gün'), findsOneWidget);
      await _back(tester);
      await _tap(tester, find.text('Profil'));
      expect(find.text('2 · Yatırımcı'), findsOneWidget);
    });

    tradingTest('English', startLevel: 1, locale: const Locale('en'),
        (tester, app) async {
      await _openSheet(tester);
      _expectAll(_sheet, [
        'Next level: Investor · Small office',
        '₺100,000.00 / ₺102,000.00',
        '0/3 days',
        'OK: 50% at most.',
        'Go to the lessons',
      ]);
    });
  });

  group('a new level', () {
    tradingTest('reached under an open sheet is shown when that closes',
        startLevel: 1, market: levelMarket, (tester, app) async {
      await almostLevelTwo(app);
      await app.openStock();
      await app.openSheet('AL');
      await app.account.completeLesson('fon-ve-risk');
      await tester.pumpAndSettle();
      expect(app.account.progress!.level, 2);
      expect(_window, findsNothing);
      await _back(tester);
      expect(_sheet, findsNothing);
      _expectAll(_window, [
        '2. seviyeye geçtin',
        'Yeni unvanın: Yatırımcı',
        'Küçük ofis',
        'Açılan araçlar',
        'Zarar kes',
        'Sektör fonları',
        'Mum grafiği',
      ]);
      expect(_in(_window, 'Göstergeler'), findsNothing);
      expect(app.account.progress!.levelShown, 1);
      await _tap(tester, find.text('Devam'));
      expect(_window, findsNothing);
      expect(app.account.progress!.levelShown, 2);
      await _back(tester);
      expect(_window, findsNothing);
      expect(find.text('Seviye 2 · Yatırımcı · Küçük ofis'), findsOneWidget);
    });

    tradingTest('comes again after a restart until it was seen', onFile: true,
        startLevel: 2, levelUp: true, (tester, app) async {
      await tester.pumpAndSettle();
      expect(_in(_window, '2. seviyeye geçtin'), findsOneWidget);
      await app.restart();
      await tester.pumpAndSettle();
      expect(_in(_window, '2. seviyeye geçtin'), findsOneWidget);
      await _back(tester); // counts as seen
      expect(_window, findsNothing);
      await app.restart();
      await tester.pumpAndSettle();
      expect(_window, findsNothing);
    });

    tradingTest('two at once are one window', levelUp: true,
        (tester, app) async {
      await tester.pumpAndSettle();
      _expectAll(_window, [
        '3. seviyeye geçtin',
        'Yeni unvanın: Uzman',
        'Büyük ofis',
        'Zarar kes',
        'Sektör fonları',
        'Mum grafiği',
        'Göstergeler',
        'Değer tablosu',
      ]);
      await _tap(tester, find.text('Devam'));
      expect(_window, findsNothing);
      expect(app.account.progress!.levelShown, 3);
    });

    tradingTest('is not shown over and over when that cannot be stored',
        startLevel: 2, levelUp: true, (tester, app) async {
      app.account.failLevelShown = true;
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Devam'));
      expect(app.account.progress!.levelShown, 1);
      await app.openStock();
      await app.tickAt(noon + 10000);
      await tester.pumpAndSettle();
      expect(_window, findsNothing);
    });

    tradingTest('waits for the first evaluation', startLevel: 2,
        levelUp: true, hideCheck: true, (tester, app) async {
      await tester.pumpAndSettle();
      expect(app.account.progress!.level, 2);
      expect(_window, findsNothing);
      app.account.hideCheck = false;
      await app.buy(1);
      await tester.pumpAndSettle();
      expect(_in(_window, '2. seviyeye geçtin'), findsOneWidget);
      await _tap(tester, find.text('Devam'));
      expect(_window, findsNothing);
    });

    for (final (name, close) in [
      ('Devam', (WidgetTester t) => _tap(t, find.text('Devam'))),
      ('the back button', _back),
    ]) {
      tradingTest('a tap beside the window does not close it, $name does',
          startLevel: 2, levelUp: true, (tester, app) async {
        await tester.pumpAndSettle();
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        expect(_window, findsOneWidget);
        expect(app.account.progress!.levelShown, 1);
        await close(tester);
        expect(_window, findsNothing);
        expect(app.account.progress!.levelShown, 2);
      });
    }

    tradingTest('waits for the dividend pop-up in the office', startLevel: 1,
        lessonPopups: true,
        market: () => levelMarket(dividends: const [
              DividendRecord(
                  companyId: 'C1',
                  announceMs: close3 - 86400000,
                  exMs: close3 + 120000,
                  amountPerShareKurus: 85),
            ]), (tester, app) async {
      await almostLevelTwo(app);
      await app.jumpTo(close3 + 120000);
      await tester.pumpAndSettle();
      expect(_in(_window, 'Temettü'), findsOneWidget);
      await app.account.completeLesson('fon-ve-risk');
      await tester.pumpAndSettle();
      expect(app.account.progress!.level, 2);
      expect(_window, findsOneWidget);
      expect(_in(_window, 'Temettü'), findsOneWidget);
      await _tap(tester, find.text('Şimdi değil'));
      expect(_in(_window, '2. seviyeye geçtin'), findsOneWidget);
      await _tap(tester, find.text('Devam'));
      expect(_window, findsNothing);
    });

    tradingTest('waits for an open lesson pop-up', startLevel: 1,
        market: levelMarket, lessonPopups: true, (tester, app) async {
      await almostLevelTwo(app);
      await _tap(tester, find.bySemanticsLabel('Monitör'));
      await _tap(tester, find.text('Haber'));
      expect(_in(_window, 'Haber'), findsOneWidget);
      await app.account.completeLesson('fon-ve-risk');
      await tester.pumpAndSettle();
      expect(_window, findsOneWidget);
      expect(_in(_window, 'Haber'), findsOneWidget);
      await _tap(tester, find.text('Şimdi değil'));
      expect(_in(_window, '2. seviyeye geçtin'), findsOneWidget);
      await _tap(tester, find.text('Devam'));
      expect(_window, findsNothing);
    });

    tradingTest('comes over the lesson that a pop-up opened', startLevel: 1,
        market: levelMarket, lessonPopups: true, (tester, app) async {
      await almostLevelTwo(app);
      await _tap(tester, find.bySemanticsLabel('Monitör'));
      await _tap(tester, find.text('Haber'));
      await app.account.completeLesson('fon-ve-risk');
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Dersi aç'));
      expect(find.byType(LessonScreen), findsOneWidget);
      expect(_in(_window, '2. seviyeye geçtin'), findsOneWidget);
      await _tap(tester, find.text('Devam'));
      expect(find.byType(LessonScreen), findsOneWidget);
    });

    MarketSnapshot dividendMarket() => tradingMarket(dividends: const [
          DividendRecord(
              companyId: 'C1',
              announceMs: noon - 86400000,
              exMs: noon + 60000,
              amountPerShareKurus: 85),
        ]);
    tradingTest('holds a lesson pop-up back until it is closed', startLevel: 2,
        levelUp: true, lessonPopups: true, market: dividendMarket,
        (tester, app) async {
      await tester.pumpAndSettle();
      await app.buy(10);
      await app.jumpTo(noon + 60000);
      await tester.pumpAndSettle();
      expect(app.account.hasDividend, isTrue);
      expect(_window, findsOneWidget);
      expect(_in(_window, '2. seviyeye geçtin'), findsOneWidget);
      await _tap(tester, find.text('Devam'));
      expect(_in(_window, 'Temettü'), findsOneWidget);
      await _tap(tester, find.text('Şimdi değil'));
      expect(_window, findsNothing);
    });

    tradingTest('English', startLevel: 2, levelUp: true,
        locale: const Locale('en'), (tester, app) async {
      await tester.pumpAndSettle();
      _expectAll(_window, [
        'You reached level 2',
        'Your new title: Investor',
        'Small office',
        'Newly unlocked tools',
        'Stop-loss',
        'Sector funds',
        'Candle chart',
      ]);
      await _tap(tester, find.text('Continue'));
    });
  });
}
