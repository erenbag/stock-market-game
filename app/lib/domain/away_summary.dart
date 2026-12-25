/// What happened while the player was away. It carries data, not text.
library;

import 'dart:math';

import 'catch_up_result.dart';
import 'market_playback.dart';
import 'news_feed.dart';
import 'trade_math.dart';

const int _shownEvents = 5;
const int _shownNews = 3;

/// How the summary is shown: not at all, as a short notice, or as a window.
enum AwayPresentation { none, notice, window }

class AwaySummary {
  /// The lists are copied and cannot be modified.
  AwaySummary({
    required this.sinceMs,
    required this.untilMs,
    required this.beforeKurus,
    required this.afterKurus,
    required List<AppliedEvent> events,
    required this.hiddenEvents,
    required List<FeedItem> news,
    required this.newLevel,
    required this.presentation,
  })  : events = List.unmodifiable(events),
        news = List.unmodifiable(news);

  /// The market cursor when the player left and now. The device clock has no
  /// part in it.
  final int sinceMs;
  final int untilMs;

  /// The total value at those times; null when a price was unknown.
  final int? beforeKurus;
  final int? afterKurus;

  /// The newest events that moved money or closed an order, newest first.
  final List<AppliedEvent> events;

  /// How many older ones there are.
  final int hiddenEvents;

  /// Newest first.
  final List<FeedItem> news;

  /// The level reached whose window has not been shown yet.
  final int? newLevel;
  final AwayPresentation presentation;

  /// The change of the total, a gain or a loss: no money comes from outside.
  /// Null when one of the two is unknown.
  int? get differenceKurus => switch ((beforeKurus, afterKurus)) {
        (final before?, final after?) => after - before,
        _ => null,
      };

  int? get differenceBp => switch ((beforeKurus, afterKurus)) {
        (final before?, final after?) => changeBp(after, before),
        _ => null,
      };
}

/// The summary of the time after [sinceMs] up to [untilMs]. [events] are those
/// of that time, oldest first. Of [feed], which is newest first, it takes the
/// news of that time about [companyIds], the companies held now, and about
/// those that a stop-loss sold.
AwaySummary buildAwaySummary({
  required int sinceMs,
  required int untilMs,
  int? beforeKurus,
  int? afterKurus,
  required List<AppliedEvent> events,
  required List<FeedItem> feed,
  required Set<String> companyIds,
  int? newLevel,
}) {
  final companies = {
    ...companyIds,
    for (final event in events)
      if (event is StopSold) event.trade.instrumentId,
  };
  final awayMs = untilMs - sinceMs;
  return AwaySummary(
    sinceMs: sinceMs,
    untilMs: untilMs,
    beforeKurus: beforeKurus,
    afterKurus: afterKurus,
    events: [...events.reversed.take(_shownEvents)],
    hiddenEvents: max(0, events.length - _shownEvents),
    news: [
      ...feed
          .where((item) =>
              item.timeMs > sinceMs &&
              item.timeMs <= untilMs &&
              companies.contains(item.companyId))
          .take(_shownNews),
    ],
    newLevel: newLevel,
    presentation: events.isEmpty
        ? (awayMs < 8 * hourMs
            ? AwayPresentation.none
            : AwayPresentation.window)
        : (awayMs < hourMs ? AwayPresentation.notice : AwayPresentation.window),
  );
}
