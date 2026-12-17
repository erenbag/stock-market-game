import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:stockgame/main.dart';
import 'package:stockgame/market_controller.dart';

import 'ui/app_shell_test.dart' show FakeSource;

void main() {
  testWidgets('opens on the office in English', (tester) async {
    final controller = MarketController(source: FakeSource());
    addTearDown(controller.dispose);
    await tester.pumpWidget(
        StockGameApp(controller: controller, locale: const Locale('en')));
    await tester.pumpAndSettle();

    expect(find.text('Level 1 · Intern · Home desk'), findsOneWidget);

    final context = tester.element(find.byType(Scaffold).first);
    expect(Localizations.localeOf(context), const Locale('en'));
  });
}
