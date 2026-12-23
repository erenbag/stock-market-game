import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:stockgame/main.dart';
import 'package:stockgame/market_controller.dart';

import 'support/fake_market_source.dart';
import 'support/trading_app.dart';

void main() {
  testWidgets('opens on the office in Turkish', (tester) async {
    final controller = MarketController(source: FakeSource());
    addTearDown(controller.dispose);
    await tester.pumpWidget(StockGameApp(
        controller: controller, account: idleAccount(controller)));
    await tester.pumpAndSettle();

    expect(find.text('Seviye 1 · Stajyer · Ev masası'), findsOneWidget);

    final context = tester.element(find.byType(Scaffold).first);
    expect(Localizations.localeOf(context), const Locale('tr'));
  });
}
