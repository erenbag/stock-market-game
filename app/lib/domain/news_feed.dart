/// The news list: `news.json`, earnings reports and dividend announcements in
/// one feed.
///
/// The published files reach 12 to 18 hours into the future. Everything in a
/// [FeedItem], what it says about other items included, is out by the time the
/// feed was asked for.
library;

import '../data/market_snapshot.dart';
import '../data/schema.dart';

const int _dayMs = 86400000;
const int _keepMs = 7 * _dayMs;
const int _keepLongTermMs = 21 * _dayMs;

enum FeedKind {
  fundamental,
  major,
  longTerm,
  rumor,
  rumorConfirmed,
  rumorDenied,
  sector,
  earnings,
  dividend,

  /// A kind this version of the app does not know.
  unknown,
}

/// One row of the news list. It carries data, not text.
class FeedItem {
  const FeedItem({
    required this.id,
    required this.timeMs,
    required this.kind,
    this.templateId,
    this.companyId,
    this.sectorId,
    this.netIncomeKurus,
    this.previousNetIncomeKurus,
    this.amountPerShareKurus,
    this.exMs,
    this.about,
    this.outcome,
  });

  final String id;

  /// When it came out; for a dividend that is the announcement.
  final int timeMs;
  final FeedKind kind;

  /// Null for earnings and dividends.
  final String? templateId;
  final String? companyId;
  final String? sectorId;

  /// Earnings: the week's net income, negative for a loss, and that of the
  /// report before it, when that is still published.
  final int? netIncomeKurus;
  final int? previousNetIncomeKurus;

  /// Dividends: shares held before [exMs], which may be ahead, are entitled.
  final int? amountPerShareKurus;
  final int? exMs;

  /// The rumour this item confirms or denies, when still listed.
  final FeedItem? about;

  /// On a rumour: [FeedKind.rumorConfirmed] or [FeedKind.rumorDenied] once that
  /// item is visible. Until then nothing tells that one will come.
  final FeedKind? outcome;
}

/// Newest first, at the same time by id. Nothing after [nowMs]; older than 7
/// days only long-term news, up to 21 days. With [companyId] only the news of
/// that company and of its sector.
List<FeedItem> newsFeed(MarketSnapshot s, int nowMs, {String? companyId}) {
  final sectorId = companyId == null
      ? null
      : s.universe.companies
          .where((c) => c.id == companyId)
          .firstOrNull
          ?.sectorId;
  bool listed(int timeMs, String? company, String? sector,
          {int keepMs = _keepMs}) =>
      timeMs <= nowMs &&
      timeMs >= nowMs - keepMs &&
      (companyId == null ||
          company == companyId ||
          (company == null && sector != null && sector == sectorId));

  final ids = <String>{};
  final news = [
    for (final n in [...s.news]..sort(_oldestFirst))
      if (listed(n.timeMs, n.companyId, n.sectorId,
          keepMs: _kindOf(n) == FeedKind.longTerm ? _keepLongTermMs : _keepMs))
        // Of rows with the same id the oldest one stays.
        if (ids.add(n.id)) n,
  ];
  // From here on only listed news is looked at, so no link can lead to an item
  // that is not out yet.
  // Two follow-ups of one rumour: the later one replaces the earlier.
  final outcomes = {
    for (final n in news)
      if (_isFollowUp(n)) n.followUpOf: _kindOf(n),
  };
  final rumors = {
    for (final n in news)
      if (_kindOf(n) == FeedKind.rumor)
        n.id: _newsItem(n, outcome: outcomes[n.id]),
  };

  return [
    for (final n in news)
      if (_kindOf(n) == FeedKind.rumor)
        rumors[n.id]!
      else
        _newsItem(n, about: _isFollowUp(n) ? rumors[n.followUpOf] : null),
    for (final e in s.corporate.earnings)
      if (listed(e.timeMs, e.companyId, null))
        FeedItem(
          id: 'earnings-${e.timeMs}-${e.companyId}',
          timeMs: e.timeMs,
          kind: FeedKind.earnings,
          companyId: e.companyId,
          netIncomeKurus: e.netIncomeKurus,
          previousNetIncomeKurus:
              _reportBefore(e, s.corporate.earnings)?.netIncomeKurus,
        ),
    for (final d in s.corporate.dividends)
      // A dividend rounded to 0 pays nothing; older files have some.
      if (d.amountPerShareKurus > 0 && listed(d.announceMs, d.companyId, null))
        FeedItem(
          id: 'dividend-${d.exMs}-${d.companyId}',
          timeMs: d.announceMs,
          kind: FeedKind.dividend,
          companyId: d.companyId,
          amountPerShareKurus: d.amountPerShareKurus,
          exMs: d.exMs,
        ),
  ]..sort((a, b) {
      final byTime = b.timeMs.compareTo(a.timeMs);
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });
}

/// Whether [feed] has something that came out after [seenMs].
bool hasUnread(List<FeedItem> feed, {required int seenMs}) =>
    feed.any((f) => f.timeMs > seenMs);

/// By time, then id. The kind only decides between rows that share both.
int _oldestFirst(NewsItem a, NewsItem b) {
  var c = a.timeMs.compareTo(b.timeMs);
  if (c == 0) c = a.id.compareTo(b.id);
  if (c == 0) c = a.kind.compareTo(b.kind);
  return c;
}

FeedItem _newsItem(NewsItem n, {FeedItem? about, FeedKind? outcome}) =>
    FeedItem(
      id: n.id,
      timeMs: n.timeMs,
      kind: _kindOf(n),
      templateId: n.templateId,
      companyId: n.companyId,
      sectorId: n.sectorId,
      about: about,
      outcome: outcome,
    );

bool _isFollowUp(NewsItem n) =>
    n.followUpOf != null &&
    switch (_kindOf(n)) {
      FeedKind.rumorConfirmed || FeedKind.rumorDenied => true,
      _ => false,
    };

FeedKind _kindOf(NewsItem n) => switch (n.kind) {
      'fundamental' => FeedKind.fundamental,
      'major' => FeedKind.major,
      'long_term' => FeedKind.longTerm,
      'rumor' => FeedKind.rumor,
      'rumor_confirmed' => FeedKind.rumorConfirmed,
      'rumor_denied' => FeedKind.rumorDenied,
      'sector' => FeedKind.sector,
      _ => FeedKind.unknown,
    };

/// The latest report of the same company before [report].
EarningsRecord? _reportBefore(
    EarningsRecord report, List<EarningsRecord> all) {
  EarningsRecord? before;
  for (final e in all) {
    if (e.companyId == report.companyId &&
        e.timeMs < report.timeMs &&
        (before == null || e.timeMs > before.timeMs)) {
      before = e;
    }
  }
  return before;
}
