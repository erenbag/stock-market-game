/// What a player has to do to reach a level.
///
/// The rules themselves are generated from config/levels.json. A new kind of
/// condition is a class here and a row in CONDITION_TYPES of
/// scripts/sync_config.py; the class is sealed, so every switch over the
/// conditions stops compiling until it handles the new kind.
library;

sealed class LevelCondition {
  const LevelCondition();
}

/// The portfolio closes [holdDays] market days in a row at the target return or
/// above it, with no single stock above [maxStockBp] of the total.
class PortfolioHold extends LevelCondition {
  const PortfolioHold({
    required this.targetBp,
    required this.holdDays,
    required this.maxStockBp,
  });

  /// Return since the start, in basis points of the starting cash (200 = 2%).
  final int targetBp;
  final int holdDays;

  /// Largest allowed share of one stock, in basis points of the total value.
  final int maxStockBp;
}

/// All lessons of the level below are completed.
class LessonsDone extends LevelCondition {
  const LessonsDone();
}

/// Reaching [level] takes all of [conditions] together.
class LevelRule {
  const LevelRule({required this.level, required this.conditions});

  final int level;
  final List<LevelCondition> conditions;
}
