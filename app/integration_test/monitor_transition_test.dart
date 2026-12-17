// NFR-01: office -> monitor transition must take <= 500 ms (worst of 10).
// Run on a device in profile mode:
//   flutter drive/test --profile integration_test/monitor_transition_test.dart
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:stockgame/main.dart' as app;

const _monitorLabel = 'Monitör';
const _runs = 10;
const _maxMs = 500;

bool _isMarketRow(Widget w) {
  final key = w.key;
  return key is ValueKey<String> && key.value.startsWith('row-');
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('NFR-01 monitor transition <= 500 ms', (tester) async {
    final semantics = tester.ensureSemantics();
    app.main();
    await tester.pump();

    // Wait for the real market data: open the monitor until rows appear.
    final rowFinder = find.byWidgetPredicate(_isMarketRow);
    final deadline = DateTime.now().add(const Duration(seconds: 60));
    var ready = false;
    while (!ready && DateTime.now().isBefore(deadline)) {
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(find.bySemanticsLabel(_monitorLabel));
      await tester.pumpAndSettle();
      ready = rowFinder.evaluate().isNotEmpty;
      if (!ready) {
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
    }
    expect(ready, isTrue, reason: 'market rows did not appear within 60 s');
    await tester.pageBack();
    await tester.pumpAndSettle();

    final values = <int>[];
    for (var i = 0; i < _runs; i++) {
      final watch = Stopwatch()..start();
      await tester.tap(find.bySemanticsLabel(_monitorLabel));
      // Pump frames until the first market row is visible.
      while (rowFinder.evaluate().isEmpty) {
        await tester.pump(const Duration(milliseconds: 16));
        if (watch.elapsedMilliseconds > 5000) break;
      }
      await WidgetsBinding.instance.endOfFrame;
      watch.stop();
      values.add(watch.elapsedMilliseconds);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }

    final maxMs = values.reduce((a, b) => a > b ? a : b);
    binding.reportData = <String, dynamic>{
      'monitor_transition_ms': values,
      'max_ms': maxMs,
    };
    // ignore: avoid_print
    print('NFR-01 max=$maxMs values=$values');
    semantics.dispose();
    expect(maxMs, lessThanOrEqualTo(_maxMs));
  });
}
