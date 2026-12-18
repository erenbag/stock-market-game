// NFR-01: office -> monitor transition must take <= 500 ms (worst of 10).
// Measured from the tap until the market list is on screen and the route
// transition has finished (no frame scheduled any more). Each pump
// completes a full frame, so no extra endOfFrame wait is needed (it would
// never resolve under the test binding).
// Run on a device in profile mode:
//   flutter drive --profile --driver=test_driver/integration_test.dart \
//     --target=integration_test/monitor_transition_test.dart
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

/// Pumps until no frame is scheduled or [limit] passes. Unlike
/// pumpAndSettle it does not wait forever on an endless spinner.
Future<void> _settle(WidgetTester tester,
    {Duration limit = const Duration(seconds: 3)}) async {
  final watch = Stopwatch()..start();
  do {
    await tester.pump(const Duration(milliseconds: 16));
  } while (tester.binding.hasScheduledFrame && watch.elapsed < limit);
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('NFR-01 monitor transition <= 500 ms', (tester) async {
    final semantics = tester.ensureSemantics();
    app.main();
    await tester.pump();

    // Wait for the real market data: open the monitor until rows appear.
    final rowFinder = find.byWidgetPredicate(_isMarketRow);
    final deadline = DateTime.now().add(const Duration(seconds: 90));
    var ready = false;
    while (!ready && DateTime.now().isBefore(deadline)) {
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.bySemanticsLabel(_monitorLabel));
      await _settle(tester);
      ready = rowFinder.evaluate().isNotEmpty;
      await tester.binding.handlePopRoute();
      await _settle(tester);
    }
    expect(ready, isTrue, reason: 'market rows did not appear within 90 s');

    final values = <int>[];
    for (var i = 0; i < _runs; i++) {
      final watch = Stopwatch()..start();
      await tester.tap(find.bySemanticsLabel(_monitorLabel));
      do {
        await tester.pump(const Duration(milliseconds: 16));
      } while ((rowFinder.evaluate().isEmpty ||
              tester.binding.hasScheduledFrame) &&
          watch.elapsedMilliseconds < 5000);
      watch.stop();
      values.add(watch.elapsedMilliseconds);
      await tester.binding.handlePopRoute();
      await _settle(tester);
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
