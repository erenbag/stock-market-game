/// Whether the conditions of a level are met, and what each level unlocks.
///
/// The conditions come from config/levels.json (level_rules.g.dart).
library;

import 'dart:math';

import 'day_closes.dart';
import 'level_condition.dart';

/// How far one condition is.
class ConditionProgress {
  const ConditionProgress({
    required this.condition,
    required this.metMs,
    this.heldDays = 0,
  });

  final LevelCondition condition;

  /// Market time at which it was met for the first time, null if it never was.
  /// It stays met whatever happens later.
  final int? metMs;

  /// For [PortfolioHold]: good closes in a row so far, all of them once it is
  /// met. 0 for other conditions.
  final int heldDays;
}

class LevelCheck {
  const LevelCheck({required this.conditions, required this.attainedMs});

  /// In the order of the rule.
  final List<ConditionProgress> conditions;

  /// The latest `metMs`; null until every condition is met.
  final int? attainedMs;
}

/// Checks [rule] on [days], oldest first: the closes since the level before it
/// was attained, or since the ledger was opened. [lessonsDoneMs] is when the
/// last lesson of the level below was completed, null while one is missing.
///
/// Only the first time counts, so more days never change an `attainedMs`.
LevelCheck checkLevel(LevelRule rule, List<DayClose> days,
    {required int startingCashKurus, required int? lessonsDoneMs}) {
  final conditions = [
    for (final condition in rule.conditions)
      switch (condition) {
        PortfolioHold() => _portfolioHold(condition, days, startingCashKurus),
        LessonsDone() =>
          ConditionProgress(condition: condition, metMs: lessonsDoneMs),
      },
  ];
  final met = [for (final c in conditions) ?c.metMs];
  return LevelCheck(
    conditions: List.unmodifiable(conditions),
    attainedMs: met.isEmpty || met.length < conditions.length
        ? null
        : met.reduce(max),
  );
}

ConditionProgress _portfolioHold(
    PortfolioHold condition, List<DayClose> days, int startingCashKurus) {
  var held = 0;
  for (final day in days) {
    held = _isGood(condition, day, startingCashKurus) ? held + 1 : 0;
    if (held == condition.holdDays) {
      return ConditionProgress(
          condition: condition, metMs: day.closeMs, heldDays: held);
    }
  }
  return ConditionProgress(condition: condition, metMs: null, heldDays: held);
}

final BigInt _bpScale = BigInt.from(10000);

/// Products instead of rounded percentages: a kurus below the target is below.
bool _isGood(PortfolioHold condition, DayClose day, int startingCashKurus) {
  final total = BigInt.from(day.totalKurus);
  return total * _bpScale >=
          BigInt.from(startingCashKurus) *
              BigInt.from(10000 + condition.targetBp) &&
      BigInt.from(day.topStockKurus) * _bpScale <=
          total * BigInt.from(condition.maxStockBp);
}

/// Tools that are locked at first.
enum Feature { stopLoss, sectorFund, candleChart, indicators, valuation }

/// The level from which [f] can be used.
int requiredLevel(Feature f) => switch (f) {
      Feature.stopLoss || Feature.sectorFund || Feature.candleChart => 2,
      Feature.indicators || Feature.valuation => 3,
    };

/// Whether a fund of [kind] (as in universe.json) cannot be bought yet at
/// [level]. Only sector funds are ever locked.
bool fundLocked(String kind, int level) =>
    kind == 'sector' && level < requiredLevel(Feature.sectorFund);
