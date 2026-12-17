import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:stockgame/main.dart';

void main() {
  testWidgets('shows game name and tagline in English', (tester) async {
    await tester.pumpWidget(const StockGameApp(locale: Locale('en')));
    await tester.pumpAndSettle();

    expect(find.text('borsa-oyunu'), findsOneWidget);
    expect(find.text('Learn by playing a fictional stock market'), findsOneWidget);

    final context = tester.element(find.byType(Scaffold));
    expect(Localizations.localeOf(context), const Locale('en'));
  });
}
