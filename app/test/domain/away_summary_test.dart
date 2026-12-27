import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/domain/away_summary.dart';
import 'package:stockgame/domain/catch_up_result.dart';
import 'package:stockgame/domain/news_feed.dart';

import '../support/trading_desk.dart' show noon;

const _hour = 3600000;

/// 10 shares of [company] sold by a stop-loss at 39.50.
StopSold _sold(int timeMs, {String company = 'C1'}) => StopSold(
      timeMs,
      order: StopOrder(
        id: 1,
        clientOrderId: 'stop',
        instrumentId: company,
        qty: 10,
        triggerPriceKurus: 4000,
        status: StopOrderStatus.triggered,
        createdMs: noon,
        closedMs: timeMs,
      ),
      trade: TradeRecord(
        id: 2,
        clientOrderId: 'stop:1',
        timeMs: timeMs,
        kind: InstrumentKind.stock,
        instrumentId: company,
        side: TradeSide.sell,
        qty: 10,
        priceKurus: 3950,
        grossKurus: 39500,
        commissionKurus: 40,
        source: TradeSource.stopLoss,
        stopOrderId: 1,
      ),
    );

DividendApplied _paid(int timeMs) => DividendApplied(timeMs,
    companyId: 'C1', qtyHeld: 10, amountPerShareKurus: 85, amountKurus: 850);

FeedItem _news(String id, int timeMs, {String? company = 'C1'}) => FeedItem(
    id: id, timeMs: timeMs, kind: FeedKind.fundamental, companyId: company);

AwaySummary _away(
  int awayMs, {
  int? before,
  int? after,
  List<AppliedEvent> events = const [],
  List<FeedItem> feed = const [],
  Set<String> held = const {},
  int? newLevel,
}) =>
    buildAwaySummary(
      sinceMs: noon,
      untilMs: noon + awayMs,
      beforeKurus: before,
      afterKurus: after,
      events: events,
      feed: feed,
      companyIds: held,
      newLevel: newLevel,
    );

void main() {
  group('presentation', () {
    final sale = [_sold(noon + 10000)];
    for (final (name, awayMs, events, expected) in [
      ('59 min 50 s with a sale', 3590000, sale, AwayPresentation.notice),
      ('60 min with a sale', 3600000, sale, AwayPresentation.window),
      ('no time at all', 0, <AppliedEvent>[], AwayPresentation.none),
      ('7 h 59 min 50 s', 28790000, <AppliedEvent>[], AwayPresentation.none),
      ('8 h', 28800000, <AppliedEvent>[], AwayPresentation.window),
      ('31 days', 2678400000, <AppliedEvent>[], AwayPresentation.window),
    ]) {
      test('$name: ${expected.name}',
          () => expect(_away(awayMs, events: events).presentation, expected));
    }

    test('neither a new level nor news opens it', () {
      final summary = _away(7 * _hour,
          newLevel: 2, held: {'C1'}, feed: [_news('n', noon + 10000)]);
      expect(summary.presentation, AwayPresentation.none);
    });
  });

  test('the change of the total', () {
    final fall = _away(2 * _hour, before: 9999958, after: 9997318);
    expect((fall.differenceKurus, fall.differenceBp), (-2640, -3));
    final rise = _away(2 * _hour, before: 10000000, after: 10050000);
    expect((rise.differenceKurus, rise.differenceBp), (50000, 50));
  });

  test('is unknown when one of the two is', () {
    for (final summary in [
      _away(2 * _hour, before: 9999958),
      _away(2 * _hour, after: 9997318),
    ]) {
      expect(summary.differenceKurus, isNull);
      expect(summary.differenceBp, isNull);
    }
  });

  group('when the player left', () {
    AwaySummary of(int? leftMs, {bool traded = false}) => buildAwaySummary(
          sinceMs: noon,
          untilMs: noon + 9 * _hour,
          leftMs: leftMs,
          traded: traded,
          beforeKurus: 10000000,
          afterKurus: 10050000,
          events: [_sold(noon + 10000)],
          feed: const [],
          companyIds: const {},
        );

    for (final (name, summary, awayMs, difference, presentation) in [
      ('at the mark', of(noon), 32400000, 50000, AwayPresentation.window),
      ('later', of(noon + 7 * _hour), 7200000, null, AwayPresentation.window),
      ('30 min ago', of(noon + 30600000), 1800000, null,
          AwayPresentation.notice),
      ('unknown', of(null), null, 50000, AwayPresentation.window),
      ('unknown, with an order', of(null, traded: true), null, null,
          AwayPresentation.window),
      ('before an order', of(noon, traded: true), null, null,
          AwayPresentation.window),
    ]) {
      test(name, () {
        expect(summary.awayMs, awayMs);
        expect(summary.differenceKurus, difference);
        expect(summary.presentation, presentation);
      });
    }
  });

  test('the newest 5 of 7 events, newest first', () {
    final summary = _away(8 * _hour,
        events: [for (var i = 1; i <= 7; i++) _paid(noon + i * 10000)]);
    expect([for (final e in summary.events) (e.timeMs - noon) ~/ 1000],
        [70, 60, 50, 40, 30]);
    expect(summary.hiddenEvents, 2);
    expect(_away(_hour, events: [_paid(noon + 1)]).hiddenEvents, 0);
  });

  group('news', () {
    List<String> ids(AwaySummary s) => [for (final n in s.news) n.id];

    test('the newest 3 of 5, newest first', () {
      final feed = [
        for (var i = 5; i >= 1; i--) _news('n$i', noon + i * 10000),
      ];
      expect(ids(_away(8 * _hour, held: {'C1'}, feed: feed)),
          ['n5', 'n4', 'n3']);
    });

    test('only of companies that are held or were sold', () {
      final feed = [
        _news('sector', noon + 40000, company: null),
        _news('other', noon + 30000, company: 'C3'),
        _news('sold', noon + 20000, company: 'C2'),
        _news('held', noon + 10000),
      ];
      expect(
          ids(_away(8 * _hour,
              held: {'C1'},
              feed: feed,
              events: [_sold(noon + 20000, company: 'C2')])),
          ['sold', 'held']);
    });

    test('also of one whose sale is not among the listed events', () {
      final summary = _away(8 * _hour, feed: [
        _news('sold', noon + 90000, company: 'C2')
      ], events: [
        _sold(noon + 10000, company: 'C2'),
        for (var i = 2; i <= 7; i++) _paid(noon + i * 10000),
      ]);
      expect(ids(summary), ['sold']);
    });

    test('only what came out during the absence', () {
      final feed = [
        _news('later', noon + 8 * _hour + 1),
        _news('last', noon + 8 * _hour),
        _news('first', noon + 1),
        _news('before', noon),
      ];
      expect(ids(_away(8 * _hour, held: {'C1'}, feed: feed)),
          ['last', 'first']);
    });
  });
}
