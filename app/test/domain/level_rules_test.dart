import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/domain/day_closes.dart';
import 'package:stockgame/domain/level_condition.dart';
import 'package:stockgame/domain/level_rules.dart';

const _hold = PortfolioHold(targetBp: 200, holdDays: 3, maxStockBp: 5000);
const _rule = LevelRule(level: 2, conditions: [_hold, LessonsDone()]);

/// Closes at 1000, 2000, 3000, ...
List<DayClose> _days(List<int> totals, {int top = 0}) => [
      for (final (i, total) in totals.indexed)
        DayClose(
            closeMs: (i + 1) * 1000, totalKurus: total, topStockKurus: top),
    ];

LevelCheck _check(List<DayClose> days,
        {LevelRule rule = _rule, int? lessons = 500, int cash = 10000000}) =>
    checkLevel(rule, days, startingCashKurus: cash, lessonsDoneMs: lessons);

ConditionProgress _portfolio(LevelCheck c) =>
    c.conditions.singleWhere((p) => p.condition is PortfolioHold);

const _good = 10200000;
const _bad = 10199999;

void main() {
  test('the target is the smallest total that counts', () {
    expect(targetTotalKurus(_hold, 10000000), 10200000);
    expect(targetTotalKurus(_hold, 101), 104); // 103.02
    expect(reachesTarget(_hold, 104, 101), isTrue);
    expect(reachesTarget(_hold, 103, 101), isFalse);
  });

  test('the share of a stock is rounded so that it agrees with the limit', () {
    expect(stockShareBp(_hold, 2338, 10000), 2338);
    expect(stockShareBp(_hold, 5000, 10000), 5000);
    expect(stockShareBp(_hold, 500001, 1000000), 5010); // above, not "50.0"
    expect(stockShareBp(_hold, 5470, 10000), 5470);
    expect(stockShareBp(_hold, 0, 10000), 0);
  });

  group('portfolio hold', () {
    test('counts closes at the target or above', () {
      final three = _check(_days([10199999, 10200000, 10250000]));
      expect(_portfolio(three).heldDays, 2);
      expect(_portfolio(three).metMs, isNull);
      expect(three.attainedMs, isNull);

      final four = _check(_days([10199999, 10200000, 10250000, 10300000]));
      expect(_portfolio(four).metMs, 4000);
      expect(_portfolio(four).heldDays, 3);
      expect(four.attainedMs, 4000);
    });

    test('stays met when the value falls later', () {
      final c = _check(_days([_good, _good, _good, 7000000, _good]));
      expect(_portfolio(c).metMs, 3000);
      expect(_portfolio(c).heldDays, 3);
      expect(c.attainedMs, 3000);
    });

    test('is met at the first close that completes it', () {
      final c = _check(_days([_good, _good, _good, _good, _good]));
      expect(_portfolio(c).metMs, 3000);
      expect(_portfolio(c).heldDays, 3);
    });

    test('one bad close starts the count again', () {
      final c = _check(_days([_good, _good, _bad, _good, _good]));
      expect(_portfolio(c).heldDays, 2);
      expect(_portfolio(c).metMs, isNull);
      expect(_portfolio(_check(_days([_good, _good, _bad]))).heldDays, 0);
    });

    test('a stock may be exactly half of the total, not a kurus more', () {
      final half = _check(_days([_good, _good, _good], top: 5100000));
      expect(_portfolio(half).metMs, 3000);
      final more = _check(_days([_good, _good, _good], top: 5100001));
      expect(_portfolio(more).metMs, isNull);
      expect(_portfolio(more).heldDays, 0);
    });

    test('a missing day neither counts nor resets', () {
      final c = _check(const [
        DayClose(closeMs: 1000, totalKurus: _good, topStockKurus: 0),
        DayClose(closeMs: 2000, totalKurus: _good, topStockKurus: 0),
        DayClose(closeMs: 4000, totalKurus: _good, topStockKurus: 0),
      ]);
      expect(_portfolio(c).metMs, 4000);
    });

    test('no days yet', () {
      final c = _check(const []);
      expect(_portfolio(c).heldDays, 0);
      expect(c.attainedMs, isNull);
    });

    test('compares exactly where 64 bit products would wrap', () {
      // 1.02 x 5 000 000 000 000 000 = 5 100 000 000 000 000; times 10 000 is
      // more than 2^63.
      const cash = 5000000000000000;
      const target = 5100000000000000;
      expect(
          _portfolio(_check(_days([target, target, target]), cash: cash)).metMs,
          3000);
      expect(
          _portfolio(_check(_days([target, target, target - 1]), cash: cash))
              .metMs,
          isNull);
    });
  });

  group('all conditions together', () {
    test('the level is attained at the later of the two', () {
      expect(_check(_days([_good, _good, _good]), lessons: 7500).attainedMs,
          7500);
      expect(_check(_days([_good, _good, _good]), lessons: 2500).attainedMs,
          3000);
    });

    test('a met portfolio waits for the lessons', () {
      final c = _check(_days([_good, _good, _good, _bad]), lessons: null);
      expect(_portfolio(c).metMs, 3000);
      expect(c.attainedMs, isNull);
    });

    test('progress is in the order of the rule', () {
      final c = _check(_days([_good]), lessons: 700);
      expect(c.conditions.map((p) => p.condition).toList(), _rule.conditions);
      expect(c.conditions.last.metMs, 700);
    });

    test('a rule with lessons only does not look at the portfolio', () {
      const rule = LevelRule(level: 2, conditions: [LessonsDone()]);
      expect(_check(_days([_bad]), rule: rule, lessons: 700).attainedMs, 700);
      expect(_check(const [], rule: rule, lessons: 700).attainedMs, 700);
      expect(_check(const [], rule: rule, lessons: null).attainedMs, isNull);
    });

    test('a rule with the portfolio only does not look at the lessons', () {
      const rule = LevelRule(level: 2, conditions: [_hold]);
      expect(
          _check(_days([_good, _good, _good]), rule: rule, lessons: null)
              .attainedMs,
          3000);
      expect(
          _check(_days([_good, _good, _good]), rule: rule, lessons: 9000)
              .attainedMs,
          3000);
    });
  });

  test('an evaluation on every day finds the same moment as a late one', () {
    const totals = [_good, _good, _bad, _good, _good, _good, _bad, _bad];
    int? first;
    for (var n = 1; n <= totals.length && first == null; n++) {
      first = _check(_days(totals.sublist(0, n))).attainedMs;
      if (first != null) expect(n, 6);
    }
    expect(first, 6000);
    expect(_check(_days(totals)).attainedMs, 6000);
  });

  test('levels of the tools', () {
    expect(requiredLevel(Feature.stopLoss), 2);
    expect(requiredLevel(Feature.sectorFund), 2);
    expect(requiredLevel(Feature.candleChart), 2);
    expect(requiredLevel(Feature.indicators), 3);
    expect(requiredLevel(Feature.valuation), 3);
  });

  test('only sector funds are locked, up to level 2', () {
    expect(fundLocked('sector', 1), isTrue);
    expect(fundLocked('sector', 2), isFalse);
    expect(fundLocked('sector', 3), isFalse);
    expect(fundLocked('money_market', 1), isFalse);
    expect(fundLocked('balanced', 1), isFalse);
  });
}
