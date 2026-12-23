import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/config/level_rules.g.dart';
import 'package:stockgame/domain/level_condition.dart';

void main() {
  // The numbers come from config/levels.json and may change, so only the shape
  // of the generated list is checked here.
  test('the generated rules start at level 2, without a gap', () {
    expect(levelRules.first.level, 2);
    for (var i = 1; i < levelRules.length; i++) {
      expect(levelRules[i].level, levelRules[i - 1].level + 1);
    }
    for (final rule in levelRules) {
      expect(rule.conditions, isNotEmpty);
    }
  });

  test('a rule keeps its numbers and the order of its conditions', () {
    // Not const, so that the constructors run.
    // ignore_for_file: prefer_const_constructors
    final rule = LevelRule(level: 2, conditions: [
      PortfolioHold(targetBp: 200, holdDays: 3, maxStockBp: 5000),
      LessonsDone(),
    ]);
    expect(rule.level, 2);
    expect(rule.conditions, hasLength(2));
    final hold = rule.conditions.first as PortfolioHold;
    expect(hold.targetBp, 200);
    expect(hold.holdDays, 3);
    expect(hold.maxStockBp, 5000);
    expect(rule.conditions.last, isA<LessonsDone>());
  });
}
