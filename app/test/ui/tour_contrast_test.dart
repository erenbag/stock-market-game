import 'package:flutter_test/flutter_test.dart';

import '../support/tour_steps.dart';
import '../support/trading_app.dart';

/// On its own, with the test font: the thin letters of Roboto are measured
/// wrongly.
void main() {
  tradingTest('every step has enough contrast', startLevel: 1, tour: true,
      (tester, app) async {
    final handle = tester.ensureSemantics();
    await tester.pumpAndSettle();
    Future<void> check(String sentence, {String button = 'Turu geç'}) async {
      expectStep(sentence, button: button);
      await expectLater(tester, meetsGuideline(textContrastGuideline),
          reason: sentence);
    }

    await check(tourOffice);
    await app.touch(tourMonitor);
    await check(tourMarket);
    await app.touch(tourRow);
    await check(tourStock);
    await app.touch(find.text('AL'));
    await check(tourBuy);
    await app.touch(tourConfirm);
    await check(tourDone, button: 'Tamam');
    await app.touch(find.text('Tamam'));
    expect(find.text(guestTitle), findsOneWidget);
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });
}
