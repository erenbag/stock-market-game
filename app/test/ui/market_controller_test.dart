import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/data/market_repository.dart';
import 'package:stockgame/market_controller.dart';

import '../support/fake_market_source.dart';
import '../support/fixture_snapshot.dart';

void main() {
  testWidgets('a resume during the initial cache load does not start a refresh',
      (tester) async {
    final source = FakeSource(
      cached: fixtureSnapshot(),
      results: [RefreshResult.unchanged],
    )..loadGate = Completer<void>();
    final c = MarketController(source: source);
    addTearDown(c.dispose);

    final started = c.start();
    await tester.pump();
    expect(source.loadCalls, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(source.refreshCalls, 0);

    source.loadGate!.complete();
    await started;
    expect(source.refreshCalls, 1);
  });
}
