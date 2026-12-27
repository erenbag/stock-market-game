import 'package:drift/drift.dart' show QueryExecutor, QueryInterceptor;
import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/data/ledger/audit.dart';
import 'package:stockgame/data/ledger/ledger_database.dart';
import 'package:stockgame/data/ledger/progress_store.dart';
import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/domain/level_condition.dart';

import '../../support/hand_snapshot.dart';
import '../../support/ledger_harness.dart';
import '../../support/trading_desk.dart';

const _day = 86400000;

// Closes of the market days, the first of which is that of [noon].
const _close1 = 1798837190000; // 2027-01-01T20:59:50Z
const _close3 = 1799009990000; // 2027-01-03T20:59:50Z
const _close8 = 1799441990000; // 2027-01-08T20:59:50Z
const _close10 = 1799614790000; // 2027-01-10T20:59:50Z

const _level1 = [
  'al-sat', 'emir-turleri', 'komisyon', 'parayi-bolmek', 'fon-ve-risk', //
];
const _level2 = [
  'mum-grafikleri', 'trend', 'destek-direnc', 'haber', 'tuzak-soylenti', //
  'tuzak-ucuzladi', 'tuzak-zarari-buyutmek', 'temettu',
];

// 1000 shares at 42.10 leave 57 857.90 TL. The portfolio is then worth
// 102 857.90 at 45.00 (+2.9%), 110 857.90 at 53.00 (+10.9%) and 99 957.90 at
// 42.10; the stock is at most 47.8% of it.
const _good2 = 4500;
const _good3 = 5300;
const _bad = 4210;

/// The first tick after the [n]th close.
int _after(int n) => nav1 + (n - 1) * _day;

/// C1 at 42.10 on [noon] and at [closes] on the days from then on. The files
/// end one tick after the last of them.
MarketSnapshot _market(List<int> closes) => handSnapshot(
      windows: [
        ticksFrom(noon, const {
          'C1': [4210, 4210]
        }),
        ticksFrom(_after(closes.length), {
          'C1': [closes.last]
        }),
      ],
      c1d: {
        'C1': [
          for (final (i, c) in closes.indexed)
            Candle(tMs: nav1 - _day + i * _day, o: c, h: c, l: c, c: c),
        ],
      },
    );

/// A new player who has bought 1000 C1 at [noon] and has completed [lessons].
Future<(TradingDesk, ProgressStore)> _player(MarketSnapshot market,
    {List<String> lessons = _level1}) async {
  final desk = await TradingDesk.inMemory(market, level: 1);
  final progress = ProgressStore(desk.db);
  expect(await desk.buy(1000), isA<OrderDone>());
  for (final id in lessons) {
    await progress.completeLesson(id);
  }
  return (desk, progress);
}

Future<List<(Object?, Object?)>> _titles(LedgerDatabase db) async => [
      for (final row
          in await db.rows('SELECT level, attained_ms FROM level_events'))
        (row['level'], row['attained_ms']),
    ];

/// Fails the statement that raises the level.
class _NoLevel extends QueryInterceptor {
  @override
  Future<int> runUpdate(QueryExecutor e, String sql, List<Object?> args) =>
      sql.contains('progress')
          ? throw StateError('injected')
          : super.runUpdate(e, sql, args);
}

void main() {
  test('the time literals are the closes', () {
    expect(DateTime.utc(2027, 1, 1, 20, 59, 50).millisecondsSinceEpoch, _close1);
    expect(DateTime.utc(2027, 1, 3, 20, 59, 50).millisecondsSinceEpoch, _close3);
    expect(DateTime.utc(2027, 1, 8, 20, 59, 50).millisecondsSinceEpoch, _close8);
    expect(
        DateTime.utc(2027, 1, 10, 20, 59, 50).millisecondsSinceEpoch, _close10);
    expect(_after(3), _close3 + 10000);
  });

  group('levels', () {
    test('3 good days and the 5 lessons give level 2, once', () async {
      final market = _market([_good2, _good2, _good2]);
      final (desk, progress) = await _player(market);
      await desk.catchUp(_after(3));
      final state = await progress.evaluate(market);
      expect(state.level, 2);
      expect(await _titles(desk.db), [(2, _close3)]);
      expect(await desk.db.value('SELECT level FROM progress'), 2);

      final changes = await desk.db.value('SELECT total_changes()');
      expect((await progress.evaluate(market)).level, 2);
      expect((await progress.load(market)).level, 2);
      expect(await desk.db.value('SELECT total_changes()'), changes);
    });

    test('4 lessons do not; the fifth does, at the time it is done', () async {
      final market = _market([_good2, _good2, _good2, _good2]);
      final (desk, progress) =
          await _player(market, lessons: _level1.sublist(0, 4));
      await desk.catchUp(_after(4));
      final state = await progress.evaluate(market);
      expect(state.level, 1);
      expect(state.lessonsDone.keys, _level1.sublist(0, 4));
      expect([for (final c in state.next!.conditions) (c.metMs, c.heldDays)],
          [(_close3, 3), (null, 0)]);
      expect(await _titles(desk.db), isEmpty);

      await progress.completeLesson('fon-ve-risk');
      expect((await progress.evaluate(market)).level, 2);
      expect(await _titles(desk.db), [(2, _after(4))]);
    });

    test('load says how far the player is and raises nothing', () async {
      final market = _market([_good2, _good2, _good2]);
      final (desk, progress) = await _player(market);
      await desk.catchUp(_after(3));
      final state = await progress.load(market);
      expect((state.level, state.next!.attainedMs), (1, _close3));
      expect(state.nextRule!.level, 2);
      expect(state.createdMs, noon);
      expect(await _titles(desk.db), isEmpty);
    });

    test('after 40 days away the title is of the day it was earned', () async {
      final market = _market([
        for (var i = 0; i < 5; i++) _bad,
        for (var i = 5; i < 40; i++) _good2,
      ]);
      final (desk, progress) = await _player(market);
      await desk.catchUp(_after(40));
      expect((await progress.evaluate(market)).level, 2);
      expect(await _titles(desk.db), [(2, _close8)]);
    });

    test('good days before level 2 do not count for level 3', () async {
      final nine = _market(List.filled(9, _good3));
      final (desk, progress) =
          await _player(nine, lessons: [..._level1, ..._level2]);
      await desk.catchUp(_after(9));
      final state = await progress.evaluate(nine);
      expect(state.level, 2);
      expect(state.nextRule!.level, 3);
      expect(state.next!.conditions.first.heldDays, 6);

      final ten = desk.market = _market(List.filled(10, _good3));
      await desk.catchUp(_after(10));
      final last = await progress.evaluate(ten);
      expect(last.level, 3);
      expect((last.next, last.nextRule), (null, null));
      expect(await _titles(desk.db), [(2, _close3), (3, _close10)]);
    });

    test('level 3 waits for the last lesson of level 2', () async {
      final market = _market(List.filled(10, _good3));
      final (desk, progress) = await _player(market,
          lessons: [..._level1, ..._level2.sublist(0, 7)]);
      await desk.catchUp(_after(10));
      final state = await progress.evaluate(market);
      expect(state.level, 2);
      expect([for (final c in state.next!.conditions) (c.metMs, c.heldDays)],
          [(1799614790000, 7), (null, 0)]);
      await progress.completeLesson('temettu');
      expect((await progress.evaluate(market)).level, 3);
      expect(await _titles(desk.db), [(2, _close3), (3, 1799614800000)]);
    });

    test('one visit after a long absence can give both levels', () async {
      final market = _market(List.filled(40, _good3));
      final (desk, progress) =
          await _player(market, lessons: [..._level1, ..._level2]);
      await desk.catchUp(_after(40));
      expect((await progress.evaluate(market)).level, 3);
      expect(await _titles(desk.db), [(2, _close3), (3, _close10)]);
    });

    test('a title is kept when the portfolio falls by 30%', () async {
      final (desk, progress) = await _player(_market([_good2, _good2, _good2]));
      await desk.catchUp(_after(3));
      await progress.evaluate(desk.market);
      // 57 857.90 + 1000 x 12.00 = 69 857.90
      desk.market = _market([_good2, _good2, _good2, 1200, 1200]);
      await desk.catchUp(_after(5));
      final state = await progress.evaluate(desk.market);
      expect(state.level, 2);
      expect(state.next!.conditions.first.heldDays, 0);
      expect(await _titles(desk.db), [(2, _close3)]);
    });

    test('a day counts when the cursor is past its close', () async {
      final market = handSnapshot(windows: [
        ticksFrom(noon, const {
          'C1': [4210]
        }),
        ticksFrom(_close3, const {
          'C1': [4500, 4500]
        }),
      ], c1d: _market([_good2, _good2, _good2]).candles1d.byCompany);
      final (desk, progress) = await _player(market);
      // A trade in this tick would still belong to the day.
      await desk.catchUp(_close3);
      final state = await progress.evaluate(market);
      expect((state.level, state.next!.conditions.first.heldDays), (1, 2));
      await desk.catchUp(_close3 + 10000);
      expect((await progress.evaluate(market)).level, 2);
      expect(await _titles(desk.db), [(2, _close3)]);
    });

    test('a day missing from older files counts when they are newer', () async {
      final all = _market([_good2, _good2, _good2]);
      final (desk, progress) = await _player(all);
      await desk.catchUp(_after(3));
      // These end after the second day.
      expect((await progress.evaluate(_market([_good2, _good2]))).level, 1);
      expect((await progress.evaluate(all)).level, 2);
      expect(await _titles(desk.db), [(2, _close3)]);
    });

    test('a clock 30 days ahead gains one day of 12 hours of data', () async {
      // The files end 12 hours after 22:00 in Turkey on day 3.
      const real = _close3 - 7190000; // 19:00:00 UTC
      final market = handSnapshot(windows: [
        ticksFrom(noon, const {
          'C1': [4210]
        }),
        ticksFrom(real, {'C1': List.filled(4320, 4500)}),
      ], c1d: _market(List.filled(4, _good2)).candles1d.byCompany);
      final (desk, progress) = await _player(market);
      await desk.catchUp(real);
      expect((await progress.evaluate(market)).next!.conditions.first.heldDays,
          2);

      await desk.catchUp(real + 30 * _day);
      expect(await desk.cursor(), real + 43190000);
      final ahead = await progress.evaluate(market);
      expect((ahead.level, ahead.next!.conditions.first.heldDays), (2, 0));

      await desk.catchUp(real + 10000);
      expect((await progress.evaluate(market)).level, 2);
      expect(await _titles(desk.db), [(2, _close3)]);
      expect(await desk.buy(1, at: real + 10000),
          rejectedWith(TradeError.clockBehind));
      expect(await runAudit(desk.db), isEmpty);
    });

    test('an error between the title and the level leaves neither', () async {
      final market = _market([_good2, _good2, _good2]);
      final (desk, progress) = await _player(market);
      await desk.catchUp(_after(3));
      await expectLater(
          desk.db.runWithInterceptor(() => progress.evaluate(market),
              interceptor: _NoLevel()),
          throwsA(predicate((e) => '$e'.contains('injected'))));
      expect(await _titles(desk.db), isEmpty);
      expect(await desk.db.value('SELECT level FROM progress'), 1);
      expect((await progress.evaluate(market)).level, 2);
    });

    test('a level is never earned before the one below it', () async {
      final market = _market([_good2, _good2, _good2]);
      final (desk, _) = await _player(market);
      final progress = ProgressStore(desk.db, rules: const [
        LevelRule(level: 2, conditions: [
          PortfolioHold(targetBp: 200, holdDays: 3, maxStockBp: 5000),
        ]),
        LevelRule(level: 3, conditions: [LessonsDone()]),
      ]);
      // All of them at noon of the first day.
      for (final id in _level2) {
        await progress.completeLesson(id);
      }
      await desk.catchUp(_after(3));
      expect((await progress.evaluate(market)).level, 3);
      expect(await _titles(desk.db), [(2, _close3), (3, _close3)]);
      expect(await runAudit(desk.db), isEmpty);
    });
  });

  group('marks', () {
    late LedgerDatabase db;
    late ProgressStore progress;

    setUp(() async {
      db = await openMemoryLedger();
      progress = ProgressStore(db);
    });

    test('a new ledger has none', () async {
      final state = await progress.loadStored();
      expect(state.level, 1);
      expect(state.lessonsDone, isEmpty);
      expect(state.popupsSeen, isEmpty);
      expect(state.createdMs, 1000);
      expect(state.newsSeenMs, isNull);
      expect(state.companyNewsSeenMs, isEmpty);
      expect(state.levelShown, 1);
      expect(state.next, isNull);
      expect(state.nextRule!.level, 2);
    });

    test('a lesson done twice keeps its first time', () async {
      await db.run('UPDATE market_cursor SET applied_ms = 2000');
      await progress.completeLesson('komisyon');
      await db.run('UPDATE market_cursor SET applied_ms = 3000');
      await progress.completeLesson('komisyon');
      expect((await progress.loadStored()).lessonsDone, {'komisyon': 2000});
    });

    test('a pop-up seen twice keeps its first time', () async {
      await db.run('UPDATE market_cursor SET applied_ms = 2000');
      await progress.markPopupSeen('al-sat');
      await db.run('UPDATE market_cursor SET applied_ms = 3000');
      await progress.markPopupSeen('al-sat');
      expect((await progress.loadStored()).popupsSeen, {'al-sat'});
      expect(await db.value('SELECT seen_ms FROM lesson_popups'), 2000);
    });

    test('an id that is not in the catalogue is not stored', () async {
      await expectLater(progress.completeLesson('x'), throwsArgumentError);
      await expectLater(progress.markPopupSeen('x'), throwsArgumentError);
      final state = await progress.loadStored();
      expect(state.lessonsDone, isEmpty);
      expect(state.popupsSeen, isEmpty);
    });

    test('the seen marks never move back', () async {
      await progress.markNewsSeen(400);
      await progress.markNewsSeen(300);
      expect((await progress.loadStored()).newsSeenMs, 400);
      // Compared as numbers, not as text.
      await progress.markNewsSeen(1000);
      expect((await progress.loadStored()).newsSeenMs, 1000);

      await progress.markNewsSeen(500, companyId: 'BLKS');
      await progress.markNewsSeen(450, companyId: 'BLKS');
      await progress.markNewsSeen(600, companyId: 'SFBT');
      final state = await progress.loadStored();
      expect(state.newsSeenMs, 1000);
      expect(state.companyNewsSeenMs, {'BLKS': 500, 'SFBT': 600});

      await progress.markLevelShown(3);
      await progress.markLevelShown(2);
      expect((await progress.loadStored()).levelShown, 3);
    });

    test('tour and guest warning, whatever value is stored', () async {
      expect((await progress.loadStored()).tourDone, isFalse);
      expect((await progress.loadStored()).guestWarned, isFalse);
      await progress.markTourDone();
      expect((await progress.loadStored()).tourDone, isTrue);
      expect((await progress.loadStored()).guestWarned, isFalse);
      await progress.markGuestWarned();
      expect((await progress.loadStored()).guestWarned, isTrue);
      expect(await db.rows('SELECT * FROM settings ORDER BY "key"'), [
        {'key': 'guest_warned', 'value': '1'},
        {'key': 'tour_done', 'value': '1'},
      ]);
      await db.run("UPDATE settings SET value = 'skipped'");
      expect((await progress.loadStored()).tourDone, isTrue);
      expect((await progress.loadStored()).guestWarned, isTrue);
    });
  });
}
