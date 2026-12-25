import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stockgame/ui/office/office_picture.dart';

import '../support/level_market.dart';
import '../support/trading_app.dart';

/// The app bundle with a small office, which looks like the home desk.
class _WithSmallOffice extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) =>
      rootBundle.load(key.replaceFirst('small_office', 'home_desk'));
}

/// Lets the pictures load, which takes real time.
Future<void> _loadPictures(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
  }
}

/// The pictures that are drawn, by file.
List<String> _drawn(WidgetTester tester) => [
      for (final image in tester.widgetList<RawImage>(find.byType(RawImage)))
        if (image.image != null) image.debugImageLabel!.split('/').last,
    ];

void main() {
  test('the picture of each level', () {
    expect(officeAsset(1), 'assets/office/home_desk.png');
    expect(officeAsset(2), 'assets/office/small_office.png');
    expect(officeAsset(3), 'assets/office/big_office.png');
    expect(officeAsset(4), 'assets/office/big_office.png');
  });

  for (final (level, chip) in [
    (1, 'Seviye 1 · Stajyer · Ev masası'),
    (2, 'Seviye 2 · Yatırımcı · Küçük ofis'),
    (3, 'Seviye 3 · Uzman · Büyük ofis'),
  ]) {
    tradingTest('level $level is on the chip', startLevel: level,
        (tester, app) async {
      expect(find.text(chip), findsOneWidget);
    });
  }

  tradingTest('English chip', startLevel: 2, locale: const Locale('en'),
      (tester, app) async {
    expect(find.text('Level 2 · Investor · Small office'), findsOneWidget);
  });

  tradingTest('shows the picture of the level', startLevel: 2,
      bundle: _WithSmallOffice(), (tester, app) async {
    await _loadPictures(tester);
    expect(_drawn(tester), ['small_office.png']);
  });

  tradingTest('shows the home desk while that picture is not in the app',
      startLevel: 2, (tester, app) async {
    await _loadPictures(tester);
    expect(_drawn(tester), ['home_desk.png']);
    expect(tester.takeException(), isNull);
  });

  tradingTest('the new level window shows the new office', startLevel: 1,
      levelUp: true, market: levelMarket, bundle: _WithSmallOffice(),
      (tester, app) async {
    await almostLevelTwo(app);
    await app.account.completeLesson('fon-ve-risk');
    await tester.pumpAndSettle();
    await _loadPictures(tester);
    final window = tester.widget<Image>(find.descendant(
        of: find.byType(AlertDialog), matching: find.byType(Image)));
    expect((window.image as AssetImage).assetName,
        'assets/office/small_office.png');
  });

  tradingTest('claims no level while the account is not there', offline: true,
      (tester, app) async {
    expect(find.text('Seviye —'), findsOneWidget);
    await tester.tap(find.text('Seviye —'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
  });

  tradingTest('only the monitor and the chip can be tapped', startLevel: 1,
      (tester, app) async {
    final h = tester.ensureSemantics();
    final office = [
      for (final node in tester.semantics.simulatedAccessibilityTraversal())
        if (node.getSemanticsData().hasAction(SemanticsAction.tap)) node.label,
    ];
    expect(office.where((l) => !l.startsWith(RegExp('Ofis|Eğitim|Profil'))),
        unorderedEquals(['Monitör', 'Seviye 1 · Stajyer · Ev masası']));
    h.dispose();
  });
}
