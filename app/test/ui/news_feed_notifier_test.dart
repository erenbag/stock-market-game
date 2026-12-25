import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/data/ledger/progress_store.dart';
import 'package:stockgame/data/market_repository.dart';
import 'package:stockgame/market_controller.dart';
import 'package:stockgame/ui/news/news_feed_notifier.dart';

import '../support/fake_market_source.dart';
import '../support/news_market.dart';
import '../support/trading_desk.dart' show noon;

class _Ticks extends ChangeNotifier {
  void tick() => notifyListeners();
}

ProgressState _progress({int? tab, Map<String, int> companies = const {}}) =>
    ProgressState(
        level: 1,
        lessonsDone: const {},
        popupsSeen: const {},
        nextRule: null,
        createdMs: noon,
        newsSeenMs: tab,
        companyNewsSeenMs: companies,
        levelShown: 1);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('computed once per tick, and never ahead of the clock', () async {
    var now = noon;
    final market = MarketController(
        source: FakeSource(
            cached: newsMarket([newsAt(20, 'fundamental', 'recall')]),
            deviceNowMs: () => now));
    addTearDown(market.dispose);
    final ticks = _Ticks();
    final feed = NewsFeedNotifier(market: market, ticker: ticks);
    expect(feed.snapshot, isNull);
    await market.start();
    expect(feed.snapshot, same(market.snapshot));
    var told = 0;
    feed.addListener(() => told++);
    now = noon + 20000;
    expect(feed.items, isEmpty); // not before the tick
    ticks.tick();
    expect(told, 1);
    expect(feed.items.single.timeMs, noon + 20000);
    expect(feed.items, same(feed.items));
    now = noon + 10000; // the clock was corrected
    ticks.tick();
    expect(feed.items, isEmpty);
    feed.dispose();
    ticks.tick();
    expect(told, 2);
  });

  test('at a cold start nothing from after the data was made', () async {
    final source = FakeSource(
        cached: newsMarket([
          newsAt(-60, 'major', 'breakthrough'),
          newsAt(3600, 'fundamental', 'recall'),
        ], generatedAtMs: noon),
        deviceNowMs: () => noon + 7200000); // 2 h ahead
    final refresh = source.refreshGate = Completer<RefreshResult>();
    final market = MarketController(source: source);
    addTearDown(market.dispose);
    final feed = NewsFeedNotifier(market: market, ticker: _Ticks());
    addTearDown(feed.dispose);
    final seen = _progress(tab: noon - 60000);
    unawaited(market.start());
    await pumpEventQueue();
    expect([for (final i in feed.items) i.timeMs], [noon - 60000]);
    expect((feed.isUnread(seen), feed.canMark), (false, false));

    source.clock.offsetMs = 5000 - 7200000; // the server knows better
    refresh.complete(RefreshResult.unchanged);
    await pumpEventQueue();
    expect([for (final i in feed.items) i.timeMs], [noon - 60000]);
    expect((feed.nowMs, feed.isUnread(seen), feed.canMark),
        (noon + 5000, false, true));
  });

  test('up to when news counts as seen', () {
    // A day before the opening, 2026-12-31 12:00 UTC.
    expect(_progress().newsSeenUntilMs(), 1798718400000);
    expect(_progress().newsSeenUntilMs(companyId: 'BLKS'), 1798718400000);
    final both = _progress(tab: noon + 5, companies: {'A': noon + 9, 'B': noon});
    expect(both.newsSeenUntilMs(), noon + 5);
    expect(both.newsSeenUntilMs(companyId: 'A'), noon + 9);
    expect(both.newsSeenUntilMs(companyId: 'B'), noon + 5);
    expect(both.newsSeenUntilMs(companyId: 'C'), noon + 5);
    final one = _progress(companies: {'A': noon + 9});
    expect(one.newsSeenUntilMs(), 1798718400000);
    expect(one.newsSeenUntilMs(companyId: 'A'), noon + 9);
  });
}
