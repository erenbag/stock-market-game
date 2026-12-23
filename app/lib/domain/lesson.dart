/// The lesson catalogue and the shape of a lesson.
///
/// The catalogue (ids, levels, triggers) is code; the texts are one JSON file
/// per lesson and language in assets/lessons, read by `LessonLoader`. The ids
/// are stored in the player's ledger, so they never change.
library;

import '../data/schema.dart' show Candle;

/// What the player meets for the first time when a lesson is offered.
enum LessonTrigger {
  stockScreen,
  fundOrderPlaced,
  firstTrade,
  concentrationWarning,
  fundList,
  candleChart,
  newsTab,
  rumorSeen,
  boughtLoser,
  dividendPaid,
  valuationTable,
  indicators,
}

/// One row of the catalogue.
class LessonInfo {
  const LessonInfo(
    this.id, {
    required this.level,
    this.trigger,
    this.needsRealLife = true,
  });

  final String id;

  /// The level whose lessons this one belongs to.
  final int level;

  /// Null: the lesson is only reached from the list.
  final LessonTrigger? trigger;

  /// The lesson must say how real life differs from the game.
  final bool needsRealLife;
}

/// All lessons in the order they are shown.
const List<LessonInfo> lessonCatalog = [
  LessonInfo('al-sat', level: 1, trigger: LessonTrigger.stockScreen),
  LessonInfo('emir-turleri', level: 1, trigger: LessonTrigger.fundOrderPlaced),
  LessonInfo('komisyon', level: 1, trigger: LessonTrigger.firstTrade),
  LessonInfo(
    'parayi-bolmek',
    level: 1,
    trigger: LessonTrigger.concentrationWarning,
    needsRealLife: false,
  ),
  LessonInfo('fon-ve-risk', level: 1, trigger: LessonTrigger.fundList),
  LessonInfo(
    'mum-grafikleri',
    level: 2,
    trigger: LessonTrigger.candleChart,
    needsRealLife: false,
  ),
  LessonInfo('trend', level: 2),
  LessonInfo('destek-direnc', level: 2),
  LessonInfo('haber', level: 2, trigger: LessonTrigger.newsTab),
  LessonInfo('tuzak-soylenti', level: 2, trigger: LessonTrigger.rumorSeen),
  LessonInfo('tuzak-ucuzladi', level: 2, trigger: LessonTrigger.boughtLoser),
  LessonInfo('tuzak-zarari-buyutmek', level: 2),
  LessonInfo('temettu', level: 2, trigger: LessonTrigger.dividendPaid),
  LessonInfo('fk', level: 3, trigger: LessonTrigger.valuationTable),
  LessonInfo('pd-dd', level: 3),
  LessonInfo('ortalama-rsi', level: 3, trigger: LessonTrigger.indicators),
  LessonInfo('cesitlendirme', level: 3),
];

/// The mini task at the end of a lesson: a question with three options.
class LessonTask {
  const LessonTask({
    required this.question,
    required this.options,
    required this.answer,
    required this.why,
  });

  final String question;
  final List<String> options;

  /// Index of the right option.
  final int answer;

  /// One explanation per option, in the same order.
  final List<String> why;
}

/// The texts of one lesson in one language.
class Lesson {
  const Lesson({
    required this.id,
    required this.title,
    required this.popup,
    required this.body,
    required this.exampleText,
    required this.exampleCandles,
    required this.task,
    required this.realLife,
  });

  final String id;
  final String title;

  /// The one sentence shown when the lesson is offered.
  final String popup;

  /// Paragraphs.
  final List<String> body;
  final String exampleText;

  /// Hand-written candles to draw, never market prices; empty without a
  /// drawing. Prices are in kurus and `tMs` is only the position (0, 1, 2...).
  final List<Candle> exampleCandles;
  final LessonTask task;

  /// How real life differs from the game; null if the lesson has no such note.
  final String? realLife;
}
