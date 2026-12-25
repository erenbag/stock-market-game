import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stockgame/l10n/app_localizations.dart';
import 'package:stockgame/ui/profile/privacy_screen.dart';

import '../support/trading_app.dart';

const _address = 'https://erenbag.github.io/stock-market-game/gizlilik.html';

Future<void> _pump(WidgetTester tester, PrivacyScreen screen,
        {Locale locale = const Locale('tr')}) =>
    tester.pumpWidget(MaterialApp(
      locale: locale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: screen,
    ));

/// Headings (with a # in front) and paragraphs of the screen, from the top.
List<String> _screenTexts(WidgetTester tester) => [
      for (final text in tester.widgetList<Text>(find.descendant(
          of: find.byType(SelectionArea), matching: find.byType(Text))))
        '${text.style!.fontWeight == FontWeight.w700 ? '# ' : ''}${text.data}',
    ];

/// The same of the page on the web, from its first section on.
List<String> _pageTexts() {
  final page = File('../web/gizlilik.html').readAsStringSync();
  return [
    for (final block in RegExp(r'<(h2|h3|p)>(.*?)</\1>', dotAll: true)
        .allMatches(page, page.indexOf('<h2>')))
      (block[1] == 'p' ? '' : '# ') +
          block[2]!
              .replaceAll(RegExp('<[^>]+>'), '')
              .replaceAll('&gt;', '>')
              .replaceAll('&lt;', '<')
              .replaceAll('&amp;', '&'),
  ];
}

void main() {
  testWidgets('the screen and the web page say the same', (tester) async {
    await _pump(tester, const PrivacyScreen());
    final page = [
      // The brackets stop the publication of the page.
      for (final text in _pageTexts())
        text.replaceAll('[[', '').replaceAll(']]', ''),
    ];
    expect(page, hasLength(40));
    expect(page.first, '# Kısaca');
    expect(_screenTexts(tester), page);
  });

  testWidgets('name, contact and date, once they are chosen', (tester) async {
    await _pump(
        tester,
        const PrivacyScreen(
            controller: 'Örnek Kişi',
            contact: 'oyun@example.com',
            date: '2027-01-04'));
    final texts = _screenTexts(tester);
    expect(texts[texts.indexOf('# Kim?') + 2], 'Örnek Kişi');
    expect(texts[texts.indexOf('# İletişim') + 1], 'oyun@example.com');
    expect(texts[texts.indexOf('# Tarih') + 1], '4 Ocak 2027');
    expect(find.text('Yayından önce doldurulacak'), findsNothing);
  });

  testWidgets('name, contact and date, not chosen yet', (tester) async {
    await _pump(
        tester, const PrivacyScreen(controller: '', contact: '', date: ''));
    final texts = _screenTexts(tester);
    expect(texts[texts.indexOf('# Kim?') + 2], 'Yayından önce doldurulacak');
    expect(texts[texts.indexOf('# İletişim') + 1], 'Yayından önce doldurulacak');
    expect(texts[texts.indexOf('# Tarih') + 1], 'Yayından önce doldurulacak');
  });

  testWidgets('in English', (tester) async {
    await _pump(tester, const PrivacyScreen(contact: '', date: '2027-01-04'),
        locale: const Locale('en'));
    final texts = _screenTexts(tester);
    expect(texts.first, '# In short');
    expect(texts.last, 'January 4, 2027');
    expect(texts, contains('To be filled in before the release'));
    expect(
        texts[texts.indexOf('# Testers') + 1],
        endsWith('It is used only for the test. '
            'It is deleted when the test and the store approval are over.'));
  });

  for (final width in [800.0, 320.0]) {
    testWidgets('the whole address can be copied, $width dp wide',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 640);
      addTearDown(tester.view.reset);
      final copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));
      await _pump(tester, const PrivacyScreen());
      await tester.ensureVisible(find.text(_address));
      await tester.pumpAndSettle();
      // Hold the first letter, then move the finger to the last one.
      final letters = tester.renderObject<RenderParagraph>(find.descendant(
          of: find.text(_address), matching: find.byType(RichText)));
      Offset letter(int index) => letters.localToGlobal(letters
          .getBoxesForSelection(
              TextSelection(baseOffset: index, extentOffset: index + 1))
          .single
          .toRect()
          .center);
      final finger = await tester.startGesture(letter(0));
      await tester.pump(const Duration(seconds: 1));
      await finger.moveTo(letter(_address.length - 1));
      await tester.pump();
      await finger.up();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kopyala'));
      await tester.pumpAndSettle();
      expect(copied, [_address]);
    });
  }

  for (final scale in [1.0, 2.0]) {
    tradingTest('opens from the profile, text at $scale',
        lessonPopups: false, textScale: scale, (tester, app) async {
      final h = tester.ensureSemantics();
      tester.view.physicalSize = const Size(320, 640);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Profil'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Gizlilik'), 100,
          scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await tester.tap(find.text('Gizlilik'));
      await tester.pumpAndSettle();
      expect(find.byType(PrivacyScreen), findsOneWidget);
      expect(tester.getSemantics(find.text('Kısaca')),
          isSemantics(label: 'Kısaca', isHeader: true));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      // Every line fits the width, down to the last one.
      for (final text in tester.widgetList<Text>(find.descendant(
          of: find.byType(SelectionArea), matching: find.byType(Text)))) {
        final box = tester.getRect(find.byWidget(text));
        expect(box.left, greaterThanOrEqualTo(16), reason: text.data);
        expect(box.right, lessThanOrEqualTo(304), reason: text.data);
      }
      await tester.ensureVisible(find.text('Tarih'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(PrivacyScreen), findsNothing);
      h.dispose();
    });
  }
}
