/// The player's level, lessons and marks in the ledger (docs/veri-modeli.md
/// sections 4 and 6).
library;

import 'dart:math';

import '../../config/level_rules.g.dart' as config;
import '../../domain/catch_up_result.dart';
import '../../domain/day_closes.dart';
import '../../domain/lesson.dart';
import '../../domain/level_condition.dart';
import '../../domain/level_rules.dart';
import '../../domain/market_marker.dart';
import '../market_snapshot.dart';
import 'ledger_carry.dart';
import 'ledger_database.dart';
import 'ledger_rows.dart';

class ProgressState {
  /// The collections are copied and cannot be modified.
  ProgressState({
    required this.level,
    required Map<String, int> lessonsDone,
    required Set<String> popupsSeen,
    this.next,
    required this.nextRule,
    required this.createdMs,
    required this.newsSeenMs,
    required Map<String, int> companyNewsSeenMs,
    required this.levelShown,
    this.awaySinceMs,
    this.awayTotalKurus,
    this.tourDone = false,
    this.guestWarned = false,
    this.awayLeftMs,
    Set<String> awayTold = const {},
  })  : lessonsDone = Map.unmodifiable(lessonsDone),
        awayTold = Set.unmodifiable(awayTold),
        popupsSeen = Set.unmodifiable(popupsSeen),
        companyNewsSeenMs = Map.unmodifiable(companyNewsSeenMs);

  final int level;

  /// Market time at which each completed lesson was done.
  final Map<String, int> lessonsDone;

  /// Lessons whose pop-up was shown, opened or not.
  final Set<String> popupsSeen;

  /// How far the player is with [nextRule]. Null at the last level, and until
  /// the first evaluation.
  final LevelCheck? next;

  /// What the next level takes; null at the last level.
  final LevelRule? nextRule;

  /// Market time at which the ledger was opened.
  final int createdMs;

  /// Time of the newest news item seen in the news tab; null if there is none.
  final int? newsSeenMs;

  /// The same for the list of each company.
  final Map<String, int> companyNewsSeenMs;

  /// The highest level whose window was shown; 1 if there was none.
  final int levelShown;

  /// The market cursor when the player left the app, or up to which the player
  /// has seen what happened; null before the first time.
  final int? awaySinceMs;

  /// The total value at [awaySinceMs]; null if it was unknown.
  final int? awayTotalKurus;

  /// The first tour was finished or skipped. A player who had traded before
  /// there was a tour may not have it.
  final bool tourDone;

  /// The player was told that the progress is on this phone only.
  final bool guestWarned;

  /// The market cursor when the player left the app after [awaySinceMs]; null if
  /// the player has been here again since.
  final int? awayLeftMs;

  /// The events after [awaySinceMs] that a notice has told, see [toldKey].
  final Set<String> awayTold;

  /// News up to this time are not unread, in the news tab or in the list of
  /// [companyId]. For a new player that is a day before the opening.
  int newsSeenUntilMs({String? companyId}) =>
      [newsSeenMs, companyNewsSeenMs[companyId]]
          .nonNulls
          .fold<int?>(null, (a, b) => a == null ? b : max(a, b)) ??
      createdMs - 86400000;

  ProgressState withNext(LevelCheck? next) => ProgressState(
        level: level,
        lessonsDone: lessonsDone,
        popupsSeen: popupsSeen,
        next: next,
        nextRule: nextRule,
        createdMs: createdMs,
        newsSeenMs: newsSeenMs,
        companyNewsSeenMs: companyNewsSeenMs,
        levelShown: levelShown,
        awaySinceMs: awaySinceMs,
        awayTotalKurus: awayTotalKurus,
        tourDone: tourDone,
        guestWarned: guestWarned,
        awayLeftMs: awayLeftMs,
        awayTold: awayTold,
      );
}

/// Reads and writes the progress. Every method is one transaction and throws
/// if the ledger cannot be used; nothing is written then. The ledger must have
/// its starting state.
///
/// Times are those of the market cursor, never of the device.
class ProgressStore {
  ProgressStore(this._db, {this.rules = config.levelRules})
      : _rows = LedgerRows(_db);

  static const _newsSeen = 'news_seen_ms';
  static const _companyNewsSeen = 'news_seen_ms:';
  static const _levelShown = 'level_shown';
  static const _awaySince = 'away_since_ms';
  static const _awayTotal = 'away_total_kurus';
  static const _awayLeft = 'away_left_ms';
  static const _awayTold = 'away_told';
  static const _marketMarker = 'market_marker';
  static const _tourDone = 'tour_done';
  static const _guestWarned = 'guest_warned';

  final LedgerDatabase _db;
  final LedgerRows _rows;

  /// One rule for each level from 2 on.
  final List<LevelRule> rules;

  /// What is stored, without [ProgressState.next]. Cheap, however many trades
  /// there are.
  Future<ProgressState> loadStored() => _db.transaction(_readStored);

  /// The progress with the check of the next level; raises nothing.
  Future<ProgressState> load(MarketSnapshot s) => _db.transaction(() async {
        final stored = await _readStored();
        return stored.withNext((await _check(s, stored))?.check);
      });

  /// Raises the level as often as the conditions allow, then does what [load]
  /// does. Needs the market events applied up to the cursor.
  ///
  /// It looks at every close since the last title, so it does not matter when
  /// or how often it is called. Only closes that [s] covers are seen: with
  /// newer files it has to be called again.
  Future<ProgressState> evaluate(MarketSnapshot s) =>
      _db.transaction(() async {
        while (true) {
          final stored = await _readStored();
          final result = await _check(s, stored);
          final metMs = result?.check.attainedMs;
          if (result == null || metMs == null) {
            return stored.withNext(result?.check);
          }
          // Lessons can be done before the level below is reached.
          await _rows.writeLevel(stored.level + 1, max(metMs, result.sinceMs));
        }
      });

  /// Does nothing if the lesson is done already.
  Future<void> completeLesson(String id) => _db.transaction(() async {
        _checkLesson(id);
        await _rows.writeLessonDone(id, await _rows.readCursor());
      });

  /// Does nothing if the pop-up was seen already.
  Future<void> markPopupSeen(String id) => _db.transaction(() async {
        _checkLesson(id);
        await _rows.writePopupSeen(id, await _rows.readCursor());
      });

  /// News up to [seenMs] have been seen, in the news tab or in the list of
  /// [companyId]. Never moves back.
  Future<void> markNewsSeen(int seenMs, {String? companyId}) =>
      _db.transaction(() => _rows.raiseSetting(
          companyId == null ? _newsSeen : '$_companyNewsSeen$companyId',
          seenMs));

  /// The window for reaching [level] has been shown. Never moves back.
  Future<void> markLevelShown(int level) =>
      _db.transaction(() => _rows.raiseSetting(_levelShown, level));

  /// The first tour was finished or skipped.
  Future<void> markTourDone() =>
      _db.transaction(() => _rows.writeSetting(_tourDone, 1));

  /// The player has seen the guest warning.
  Future<void> markGuestWarned() =>
      _db.transaction(() => _rows.writeSetting(_guestWarned, 1));

  /// The player knows everything up to [sinceMs], a time of the cursor, when
  /// the total value was [totalKurus]. [leftMs] is when the player left, null
  /// if the player is here. Does nothing if a later time is stored.
  Future<void> markAway(int sinceMs, int? totalKurus, {int? leftMs}) =>
      _db.transaction(() async {
        final storedMs = (await _rows.readIntSettings())[_awaySince];
        if (storedMs != null && storedMs > sinceMs) return;
        await _rows.writeSetting(_awaySince, sinceMs);
        await _rows.writeSetting(_awayTotal, totalKurus);
        await _rows.writeSetting(_awayLeft, leftMs);
        await _writeTold((await _readTold()).where((key) =>
            (int.tryParse(key.split(':').first) ?? sinceMs) > sinceMs));
      });

  /// The player was here and has left again before being told what happened
  /// since [ProgressState.awaySinceMs].
  Future<void> markLeftUntold() =>
      _db.transaction(() => _rows.writeSetting(_awayLeft, null));

  /// Notices have told [events]. They are kept until [markAway] passes them.
  Future<void> markTold(Iterable<AppliedEvent> events) =>
      _db.transaction(() async => _writeTold(
          {...await _readTold(), for (final event in events) toldKey(event)}));

  /// The same for an event that was applied and for that event read from the
  /// ledger. It begins with the time of the event.
  static String toldKey(AppliedEvent event) => switch (event) {
        DividendApplied(:final timeMs, :final companyId) =>
          '$timeMs:dividend:$companyId',
        FundOrderFilled(:final timeMs, :final order) ||
        FundOrderVoided(:final timeMs, :final order) =>
          '$timeMs:fund:${order.id}',
        StopSold(:final timeMs, :final order) ||
        StopVoided(:final timeMs, :final order) =>
          '$timeMs:stop:${order.id}',
      };

  Future<Set<String>> _readTold() async => {
        ...?(await _rows.readSettings())[_awayTold]?.split(' '),
      };

  Future<void> _writeTold(Iterable<String> keys) =>
      _rows.writeSetting(_awayTold, keys.isEmpty ? null : keys.join(' '));

  /// Gives a new ledger its starting state at [marketMs], the marker of its
  /// market and what the player brings along from another one; all of it or
  /// nothing.
  Future<void> start(
          {required int marketMs,
          String? marketMarker,
          CarriedProgress? carried}) =>
      _db.transaction(() async {
        await _db.ensureInitialized(marketMs: marketMs);
        if (marketMarker != null) {
          await _rows.writeSetting(_marketMarker, marketMarker);
        }
        if (carried == null) return;
        for (var level = await _rows.readLevel() + 1;
            level <= carried.level;
            level++) {
          await _rows.writeLevel(level, marketMs);
        }
        for (final id in carried.lessons) {
          await _rows.writeLessonDone(id, marketMs);
        }
        for (final id in carried.popups) {
          await _rows.writePopupSeen(id, marketMs);
        }
        for (final MapEntry(:key, :value) in carried.settings.entries) {
          await _rows.writeSetting(key, value);
        }
      });

  /// Whether the ledger belongs to the market of [s]. One without a marker
  /// takes that market, if it can be told.
  Future<MarketMatch> checkMarket(MarketSnapshot s) =>
      _db.transaction(() async {
        final stored = (await _rows.readSettings())[_marketMarker];
        if (stored != null) return matchMarket(stored, s);
        final marker = marketMarker(s);
        if (marker == null) return MarketMatch.unknown;
        await _rows.writeSetting(_marketMarker, marker);
        return MarketMatch.same;
      });

  /// What [start] gives to the ledger of the next market: nothing about news,
  /// absences or anything else that happened in this one.
  Future<CarriedProgress> loadCarried() => _db.transaction(() async {
        final settings = await _rows.readSettings();
        return CarriedProgress(
          level: await _rows.readLevel(),
          lessons: [...(await _rows.readLessonsDone()).keys],
          popups: [...await _rows.readPopupsSeen()],
          settings: {
            for (final key in const [_levelShown, _tourDone, _guestWarned])
              key: ?settings[key],
            // The new ledger has no trade, which is how a new player looks.
            if (!settings.containsKey(_tourDone) && await _rows.hasTrade())
              _tourDone: '1',
          },
        );
      });

  /// The row could never be removed again. The id stays out of the error,
  /// which goes to the device log.
  static void _checkLesson(String id) {
    if (!lessonCatalog.any((l) => l.id == id)) {
      throw ArgumentError('not a lesson of the catalogue');
    }
  }

  Future<ProgressState> _readStored() async {
    final level = await _rows.readLevel();
    final settings = await _rows.readIntSettings();
    final marks = await _rows.readSettings();
    return ProgressState(
      level: level,
      lessonsDone: await _rows.readLessonsDone(),
      popupsSeen: await _rows.readPopupsSeen(),
      nextRule: rules.where((r) => r.level == level + 1).firstOrNull,
      createdMs: (await _rows.readOpening()).createdMs,
      newsSeenMs: settings[_newsSeen],
      companyNewsSeenMs: {
        for (final MapEntry(:key, :value) in settings.entries)
          if (key.startsWith(_companyNewsSeen))
            key.substring(_companyNewsSeen.length): value,
      },
      levelShown: settings[_levelShown] ?? 1,
      awaySinceMs: settings[_awaySince],
      awayTotalKurus: settings[_awayTotal],
      tourDone: marks.containsKey(_tourDone),
      guestWarned: marks.containsKey(_guestWarned),
      awayLeftMs: settings[_awayLeft],
      awayTold: await _readTold(),
    );
  }

  /// The check of the next level and the time from which its closes count: the
  /// title below it, or the opening. Null at the last level.
  Future<({LevelCheck check, int sinceMs})?> _check(
      MarketSnapshot s, ProgressState stored) async {
    final rule = stored.nextRule;
    if (rule == null) return null;
    final sinceMs =
        await _rows.readAttainedMs(stored.level) ?? stored.createdMs;
    final days = dayCloses(
      snapshot: s,
      trades: await _rows.readTrades(),
      cash: await _rows.readBalances(),
      afterMs: sinceMs,
      // A title is for good, so it is given for final closes only: a trade in
      // the tick of the cursor could still change the close at it.
      cursorMs: await _rows.readCursor() - 1,
    );
    final lessons = [
      for (final lesson in lessonCatalog)
        if (lesson.level == stored.level) stored.lessonsDone[lesson.id],
    ];
    return (
      check: checkLevel(
        rule,
        days,
        startingCashKurus: (await _rows.readOpening()).startingCashKurus,
        lessonsDoneMs: lessons.contains(null)
            ? null
            : lessons.nonNulls.fold<int>(stored.createdMs, max),
      ),
      sinceMs: sinceMs,
    );
  }
}
