import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stockgame/ui/widgets/whole_text.dart';

import '../support/trading_app.dart';

final _ratio = RegExp('F/K|PD/DD|P/E|P/B');

/// The paragraphs on screen, as they are laid out, in which a ratio could
/// break at its slash.
List<String> _breakable(WidgetTester tester) => [
      for (final paragraph
          in tester.allRenderObjects.whereType<RenderParagraph>())
        if (paragraph.text.toPlainText(includeSemanticsLabels: false)
            case final text when _ratio.hasMatch(text))
          text,
    ];

void main() {
  testWidgets('a ratio stays on one line at every width', (tester) async {
    const text = 'Bu hissede F/K kaçtır? (PD/DD) ise 1,67 eder.';
    var lines = 0;
    for (var width = 90.0; width < 700; width += 7) {
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
              width: width,
              child: const WholeText(text, style: TextStyle(fontSize: 14))),
        ),
      ));
      final paragraph =
          tester.renderObject<RenderParagraph>(find.byType(RichText));
      final shown = paragraph.text.toPlainText(includeSemanticsLabels: false);
      for (final ratio in RegExp('F/.?K|PD/.?DD').allMatches(shown)) {
        final tops = {
          for (final box in paragraph.getBoxesForSelection(TextSelection(
              baseOffset: ratio.start, extentOffset: ratio.end)))
            box.top,
        };
        expect(tops, hasLength(1), reason: '${ratio[0]} at $width');
        lines++;
      }
    }
    expect(lines, greaterThan(100));
  });

  testWidgets('it is found and read as it was written', (tester) async {
    final h = tester.ensureSemantics();
    await tester.pumpWidget(const Directionality(
      textDirection: TextDirection.ltr,
      child: WholeText('F/K oranı, fiyat / kazanç, 1/2 ve al/sat'),
    ));
    expect(find.text('F/K oranı, fiyat / kazanç, 1/2 ve al/sat'),
        findsOneWidget);
    expect(find.textContaining('F/K oranı'), findsOneWidget);
    expect(tester.getSemantics(find.byType(WholeText)).label,
        'F/K oranı, fiyat / kazanç, 1/2 ve al/sat');
    // Only capitals on both sides are held together.
    final shown = tester
        .renderObject<RenderParagraph>(find.byType(RichText))
        .text
        .toPlainText(includeSemanticsLabels: false);
    expect(shown, 'F/\u2060K oranı, fiyat / kazanç, 1/2 ve al/sat');
    h.dispose();
  });

  for (final (id, title, wrong) in [
    ('fk', 'F/K oranı', ['0,08', '300']),
    ('pd-dd', 'PD/DD oranı', ['0,67', '10']),
  ]) {
    tradingTest('the lesson $id', height: 4000, (tester, app) async {
      final h = tester.ensureSemantics();
      await app.openLesson(id);
      expect(find.text(title), findsOneWidget);
      expect(_breakable(tester), isEmpty);
      // The explanations too.
      for (final answer in wrong) {
        await tester.tap(find.text(answer));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.close), findsOneWidget);
        expect(_breakable(tester), isEmpty);
      }
      expect(find.bySemanticsLabel(RegExp('\u2060')), findsNothing);
      h.dispose();
    });
  }

  tradingTest('the list of lessons', height: 3000,
      (tester, app) async {
    await tester.tap(find.text('Eğitim'));
    await tester.pumpAndSettle();
    expect(find.text('F/K oranı'), findsOneWidget);
    expect(_breakable(tester), isEmpty);
  });

  tradingTest('the lesson window', height: 1600, lessonPopups: true,
      (tester, app) async {
    await app.account.markPopupSeen('haber');
    await tester.pump();
    await _openValues(tester);
    expect(
        find.descendant(
            of: find.byType(AlertDialog), matching: find.text('F/K oranı')),
        findsOneWidget);
    expect(_breakable(tester), isEmpty);
    await tester.tap(find.text('Şimdi değil'));
    await tester.pumpAndSettle();
  });

  for (final (locale, level) in [('tr', 2), ('tr', 3), ('en', 2), ('en', 3)]) {
    tradingTest('the value table in $locale, level $level', textScale: 2,
        height: 3000,
        startLevel: level,
        locale: Locale(locale), (tester, app) async {
      await _openValues(tester);
      expect(_breakable(tester), isEmpty);
    });
  }
}

Future<void> _openValues(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel(RegExp(r'^Monit(ö|o)r$')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(
      find.text('Değer').evaluate().isEmpty ? 'Value' : 'Değer'));
  await tester.pumpAndSettle();
}
