import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/domain/news_feed.dart';

import '../support/fixture_snapshot.dart';
import '../support/hand_snapshot.dart';

const _now = 1000000000000;

/// 7 and 21 days before [_now].
const _weekAgo = 999395200000;
const _threeWeeksAgo = 998185600000;

const _universe = Universe(
  sectors: [
    Sector(id: 'tech', nameKey: 'sector_tech', risk: 6),
    Sector(id: 'energy', nameKey: 'sector_energy', risk: 4),
  ],
  companies: [
    Company(
        id: 'BLKS',
        name: 'Bulutkuşu Yazılım',
        sectorId: 'tech',
        sharesOutstanding: 120000000),
    Company(
        id: 'GNSK',
        name: 'Güneşköy Enerji',
        sectorId: 'energy',
        sharesOutstanding: 400000000),
  ],
  funds: [],
);

/// Parsed like a row of `news.json`, so that kinds are the published texts.
NewsItem _news(String id, int timeMs, String kind,
        {String? company = 'BLKS', String? sector, String? followUpOf}) =>
    NewsItem.fromJson({
      'id': id,
      'time_ms': timeMs,
      'kind': kind,
      'template_id': 'template_$id',
      'company_id': company,
      'sector_id': sector,
      'params': <String, dynamic>{},
      'follow_up_of': ?followUpOf,
    });

EarningsRecord _earnings(int timeMs, int netIncome,
        {String company = 'BLKS'}) =>
    EarningsRecord(
        companyId: company,
        timeMs: timeMs,
        netIncomeKurus: netIncome,
        bookValuePerShareKurus: 2400);

DividendRecord _dividend(int announceMs, int exMs,
        {int amount = 85, String company = 'BLKS'}) =>
    DividendRecord(
        companyId: company,
        announceMs: announceMs,
        exMs: exMs,
        amountPerShareKurus: amount);

MarketSnapshot _market({
  List<NewsItem> news = const [],
  List<EarningsRecord> earnings = const [],
  List<DividendRecord> dividends = const [],
}) =>
    handSnapshot(
        universe: _universe,
        news: news,
        earnings: earnings,
        dividends: dividends);

List<String> _ids(List<FeedItem> feed) => [for (final f in feed) f.id];

void main() {
  group('nothing from the future', () {
    test('news at now is shown, 1 ms later is not', () {
      final s = _market(news: [
        _news('now', _now, 'fundamental'),
        _news('later', 1000000000001, 'fundamental'),
        _news('later_long', 1000000000001, 'long_term'),
        _news('later_unknown', 1000000000001, 'merger'),
      ]);
      expect(_ids(newsFeed(s, _now)), ['now']);
    });

    test('earnings at now are shown, 1 ms later they are not', () {
      final s =
          _market(earnings: [_earnings(_now, 100), _earnings(_now + 1, 120)]);
      final feed = newsFeed(s, _now);
      expect(feed, hasLength(1));
      expect(feed.single.netIncomeKurus, 100);
    });

    test('a dividend counts from its announcement, not its ex date', () {
      final s = _market(dividends: [
        _dividend(_now, 1000172800000),
        _dividend(1000000000001, 1000172800001, amount: 90),
      ]);
      final item = newsFeed(s, _now).single;
      expect(item.kind, FeedKind.dividend);
      expect(item.timeMs, _now);
      expect(item.exMs, 1000172800000);
      expect(item.amountPerShareKurus, 85);
      expect(item.companyId, 'BLKS');
      expect(item.templateId, isNull);
    });
  });

  test('a dividend of 0 is no news', () {
    final s = _market(
        dividends: [_dividend(_now - 5, 1000172800000, amount: 0)]);
    expect(newsFeed(s, _now), isEmpty);
  });

  group('how far back', () {
    test('7 days for everything but long-term news', () {
      final s = _market(news: [
        _news('edge', _weekAgo, 'fundamental'),
        _news('old', 999395199999, 'fundamental'),
        _news('old_unknown', 999395199999, 'merger'),
      ], earnings: [
        _earnings(_weekAgo, 120),
        _earnings(999395199999, 100, company: 'GNSK'),
      ], dividends: [
        _dividend(_weekAgo, 999568000000),
        _dividend(999395199999, 999567999999, amount: 90),
      ]);
      final feed = newsFeed(s, _now);
      expect([for (final f in feed) f.timeMs],
          [999395200000, 999395200000, 999395200000]);
      expect({for (final f in feed) f.kind},
          {FeedKind.fundamental, FeedKind.earnings, FeedKind.dividend});
    });

    test('21 days for long-term news', () {
      final s = _market(news: [
        _news('edge', _threeWeeksAgo, 'long_term'),
        _news('old', 998185599999, 'long_term'),
      ]);
      expect(_ids(newsFeed(s, _now)), ['edge']);
    });
  });

  group('follow-ups', () {
    for (final (kind, expected) in [
      ('rumor_denied', FeedKind.rumorDenied),
      ('rumor_confirmed', FeedKind.rumorConfirmed),
    ]) {
      test('$kind marks the rumour only once it is out', () {
        final s = _market(news: [
          _news('r', _now - 1000, 'rumor'),
          _news('f', _now + 1, kind, followUpOf: 'r'),
        ]);
        final before = newsFeed(s, _now);
        expect(_ids(before), ['r']);
        expect(before.single.kind, FeedKind.rumor);
        expect(before.single.outcome, isNull);
        expect(before.single.about, isNull);

        final after = newsFeed(s, _now + 1);
        expect(_ids(after), ['f', 'r']);
        expect(after[0].kind, expected);
        expect(after[0].about, same(after[1]));
        expect(after[0].outcome, isNull);
        expect(after[1].outcome, expected);
        expect(after[1].about, isNull);
      });
    }

    test('without a listed rumour the follow-up stands alone', () {
      final s = _market(news: [
        _news('old', 999395199999, 'rumor'),
        _news('future', _now + 1, 'rumor'),
        _news('no_link', _now - 4, 'rumor_denied'),
        _news('gone', _now - 3, 'rumor_denied', followUpOf: 'x'),
        _news('of_old', _now - 2, 'rumor_confirmed', followUpOf: 'old'),
        _news('of_future', _now - 1, 'rumor_confirmed', followUpOf: 'future'),
      ]);
      final feed = newsFeed(s, _now);
      expect(_ids(feed), ['of_future', 'of_old', 'gone', 'no_link']);
      expect([for (final f in feed) f.about], [null, null, null, null]);
    });

    test('of two for one rumour the later one counts, in any file order', () {
      final rumor = _news('r', _now - 9, 'rumor');
      final confirmed =
          _news('z', _now - 5, 'rumor_confirmed', followUpOf: 'r');
      final denied = _news('b', _now - 4, 'rumor_denied', followUpOf: 'r');
      // At the time of [denied], with a greater id.
      final last = _news('c', _now - 4, 'rumor_confirmed', followUpOf: 'r');
      FeedKind? outcome(List<NewsItem> news) =>
          newsFeed(_market(news: news), _now).last.outcome;
      expect(outcome([rumor, confirmed, denied]), FeedKind.rumorDenied);
      expect(outcome([denied, confirmed, rumor]), FeedKind.rumorDenied);
      expect(outcome([rumor, denied, last]), FeedKind.rumorConfirmed);
      expect(outcome([last, denied, rumor]), FeedKind.rumorConfirmed);
    });

    test('are linked in the list of one company', () {
      final s = _market(news: [
        _news('r', _now - 2, 'rumor'),
        _news('f', _now - 1, 'rumor_denied', followUpOf: 'r'),
        _news('gr', _now - 2, 'rumor', company: 'GNSK'),
        _news('gf', _now - 1, 'rumor_confirmed',
            company: 'GNSK', followUpOf: 'gr'),
      ]);
      final feed = newsFeed(s, _now, companyId: 'BLKS');
      expect(_ids(feed), ['f', 'r']);
      expect(feed[0].about, same(feed[1]));
      expect(feed[1].outcome, FeedKind.rumorDenied);
    });

    test('a link between other kinds is ignored', () {
      final s = _market(news: [
        _news('a', _now - 4, 'fundamental'),
        _news('b', _now - 3, 'rumor'),
        _news('c', _now - 2, 'rumor_denied', followUpOf: 'a'),
        _news('d', _now - 1, 'merger', followUpOf: 'b'),
      ]);
      for (final f in newsFeed(s, _now)) {
        expect(f.about, isNull, reason: f.id);
        expect(f.outcome, isNull, reason: f.id);
      }
    });
  });

  test('newest first, at the same time by id, always the same', () {
    final s = _market(news: [
      _news('b', 999999999000, 'fundamental'),
      _news('c', _now, 'major'),
      _news('a', 999999999000, 'fundamental'),
    ]);
    expect(_ids(newsFeed(s, _now)), ['c', 'a', 'b']);
    expect(_ids(newsFeed(s, _now)), ['c', 'a', 'b']);
  });

  group('a repeated id', () {
    test('is listed once, the earliest row', () {
      final first = _news('f', _now - 5, 'rumor_confirmed');
      final second = _news('f', _now - 4, 'rumor_denied');
      for (final news in [
        [first, second],
        [second, first],
      ]) {
        final item = newsFeed(_market(news: news), _now).single;
        expect(item.timeMs, 999999999995);
        expect(item.kind, FeedKind.rumorConfirmed);
      }
    });

    test('of another kind is not shown as the rumour', () {
      final rumor = _news('x', _now - 4, 'rumor');
      final other = _news('x', _now - 5, 'fundamental');
      for (final news in [
        [rumor, other],
        [other, rumor],
      ]) {
        final item = newsFeed(_market(news: news), _now).single;
        expect(item.kind, FeedKind.fundamental);
        expect(item.timeMs, 999999999995);
      }
    });

    test('that is not out yet or too old does not hide the listed row', () {
      final s = _market(news: [
        _news('a', _now + 1, 'fundamental'),
        _news('a', _now - 1, 'major'),
        _news('b', 999395199999, 'fundamental'),
        _news('b', _now - 2, 'major'),
      ]);
      expect([for (final f in newsFeed(s, _now)) f.timeMs],
          [999999999999, 999999999998]);
    });
  });

  test('the file order does not matter', () {
    final news = [
      _news('a', _now - 1, 'fundamental'),
      _news('b', _now - 1, 'major'),
      _news('c', _now - 1, 'rumor_denied', followUpOf: 'e'),
      _news('d', _now - 2, 'rumor_confirmed', followUpOf: 'e'),
      _news('e', _now - 3, 'rumor'),
      _news('d', _now - 4, 'fundamental'),
      _news('f', _now - 5, 'sector', company: null, sector: 'tech'),
    ];
    final earnings = [_earnings(_now - 6, 120), _earnings(_now - 7, 100)];
    final dividends = [
      _dividend(_now - 8, 1000172800000),
      _dividend(_now - 8, 1000172800000, company: 'GNSK'),
    ];
    for (var seed = 0; seed < 50; seed++) {
      final r = Random(seed);
      final feed = newsFeed(
          _market(
              news: [...news]..shuffle(r),
              earnings: [...earnings]..shuffle(r),
              dividends: [...dividends]..shuffle(r)),
          _now);
      expect(_ids(feed), [
        'a', 'b', 'c', 'e', 'd', 'f', //
        'earnings-999999999994-BLKS', 'earnings-999999999993-BLKS',
        'dividend-1000172800000-BLKS', 'dividend-1000172800000-GNSK',
      ], reason: 'seed $seed');
      expect(feed[2].about, same(feed[3]));
      expect(feed[3].outcome, FeedKind.rumorDenied);
      expect(feed[4].kind, FeedKind.fundamental);
      expect(feed[6].previousNetIncomeKurus, 100);
    }
  });

  test('every row has its own id', () {
    final s = _market(earnings: [
      _earnings(_now, 100),
      _earnings(_now, 100, company: 'GNSK'),
      _earnings(_now - 1, 100),
    ], dividends: [
      _dividend(_now, 1000172800000),
      _dividend(_now, 1000172800001),
    ]);
    expect(_ids(newsFeed(s, _now)).toSet(), hasLength(5));
  });

  test('a company sees its own news and that of its sector', () {
    final s = _market(news: [
      _news('blks', _now - 1, 'fundamental'),
      _news('gnsk', _now - 2, 'fundamental', company: 'GNSK'),
      _news('tech', _now - 3, 'sector', company: null, sector: 'tech'),
      _news('energy', _now - 4, 'sector', company: null, sector: 'energy'),
      _news('market', _now - 5, 'merger', company: null),
    ], earnings: [
      _earnings(_now - 6, 100),
      _earnings(_now - 6, 200, company: 'GNSK'),
    ], dividends: [
      _dividend(_now - 7, 1000172800000),
      _dividend(_now - 7, 1000172800000, company: 'GNSK', amount: 90),
    ]);
    final feed = newsFeed(s, _now, companyId: 'BLKS');
    expect([for (final f in feed) f.timeMs],
        [999999999999, 999999999997, 999999999994, 999999999993]);
    expect(feed[0].id, 'blks');
    expect(feed[1].kind, FeedKind.sector);
    expect(feed[1].sectorId, 'tech');
    expect(feed[2].netIncomeKurus, 100);
    expect(feed[3].amountPerShareKurus, 85);
    expect(newsFeed(s, _now), hasLength(9));
  });

  test('a company the universe does not know has only its own news', () {
    final s = _market(news: [
      _news('new', _now - 1, 'fundamental', company: 'NEWC'),
      _news('tech', _now - 2, 'sector', company: null, sector: 'tech'),
      _news('market', _now - 3, 'merger', company: null),
    ]);
    expect(_ids(newsFeed(s, _now, companyId: 'NEWC')), ['new']);
  });

  group('previous earnings', () {
    test('come from the report before, of the same company', () {
      final s = _market(earnings: [
        _earnings(_now - 1, 120),
        _earnings(_now - 2, 999, company: 'GNSK'),
        _earnings(_now - 3, 100),
      ]);
      final feed = newsFeed(s, _now);
      expect([for (final f in feed) f.netIncomeKurus], [120, 999, 100]);
      expect([for (final f in feed) f.previousNetIncomeKurus],
          [100, null, null]);
    });

    test('are found when they are too old for the list', () {
      final s = _market(earnings: [
        _earnings(999395199997, 80),
        _earnings(999395199998, -100),
        _earnings(_weekAgo, 120),
      ]);
      final item = newsFeed(s, _now).single;
      expect(item.netIncomeKurus, 120);
      expect(item.previousNetIncomeKurus, -100);
    });
  });

  test('every published kind, and an unknown one', () {
    const kinds = [
      ('fundamental', FeedKind.fundamental),
      ('major', FeedKind.major),
      ('long_term', FeedKind.longTerm),
      ('rumor', FeedKind.rumor),
      ('rumor_confirmed', FeedKind.rumorConfirmed),
      ('rumor_denied', FeedKind.rumorDenied),
      ('sector', FeedKind.sector),
      ('merger', FeedKind.unknown),
      // Not a kind of news.json, so without the numbers its text needs.
      ('earnings', FeedKind.unknown),
    ];
    final s = _market(news: [
      for (final (i, (text, _)) in kinds.indexed) _news('n$i', _now - i, text),
    ]);
    final feed = newsFeed(s, _now);
    expect([for (final f in feed) f.kind], [for (final (_, k) in kinds) k]);
    expect(feed.first.templateId, 'template_n0');
  });

  test('hasUnread', () {
    final feed = newsFeed(
        _market(news: [
          _news('a', 400, 'fundamental'),
          _news('b', 500, 'fundamental'),
        ]),
        600);
    expect(hasUnread(feed, seenMs: 500), isFalse);
    expect(hasUnread(feed, seenMs: 499), isTrue);
    expect(hasUnread(const [], seenMs: 0), isFalse);
  });

  test('files of the old model, without follow-ups', () {
    // 2027-01-01 12:00 UTC; the files go on for another 18 hours.
    const now = 1798804800000;
    final s = fixtureSnapshot();
    expect(s.news.last.timeMs, greaterThan(now));
    final feed = newsFeed(s, now);
    expect(feed.first.id, '1798800610000-ZYTD-recall');
    expect(feed.where((f) => f.kind == FeedKind.unknown), isEmpty);
    expect(feed.where((f) => f.kind == FeedKind.earnings), isNotEmpty);
    expect(feed.where((f) => f.about != null || f.outcome != null), isEmpty);
  });
}
