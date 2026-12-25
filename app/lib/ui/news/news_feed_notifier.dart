import 'package:flutter/foundation.dart';

import '../../data/ledger/progress_store.dart';
import '../../data/market_snapshot.dart';
import '../../domain/news_feed.dart';
import '../../market_controller.dart';

/// The news feed of one screen. It is computed once per tick and per change of
/// the market data, for the list and the unread dot together.
class NewsFeedNotifier extends ChangeNotifier {
  /// With [companyId] only the news of that company and of its sector.
  NewsFeedNotifier({
    required this._market,
    required this._ticker,
    this.companyId,
  }) {
    _compute();
    _market.addListener(_update);
    _ticker.addListener(_update);
  }

  final MarketController _market;
  final Listenable _ticker;
  final String? companyId;

  MarketSnapshot? _snapshot;
  List<FeedItem> _items = const [];
  int _nowMs = 0;

  /// What [items] were computed from; null before the first download.
  MarketSnapshot? get snapshot => _snapshot;

  /// Newest first; the same list until the next tick.
  List<FeedItem> get items => _items;

  /// The time of [items], see [MarketController.checkedNowMs].
  int get nowMs => _nowMs;

  /// Whether there is news that the player has not seen. False until it is
  /// known what was seen.
  bool isUnread(ProgressState? progress) =>
      progress != null &&
      hasUnread(_items, seenMs: progress.newsSeenUntilMs(companyId: companyId));

  /// Whether [items] may be marked as seen. A mark cannot be taken back, so one
  /// from a clock that is ahead would hide news for good.
  bool get canMark => _market.clockChecked;

  void _update() {
    _compute();
    notifyListeners();
  }

  void _compute() {
    final snapshot = _snapshot = _market.snapshot;
    _nowMs = _market.checkedNowMs();
    _items = snapshot == null
        ? const []
        : newsFeed(snapshot, _nowMs, companyId: companyId);
  }

  @override
  void dispose() {
    _market.removeListener(_update);
    _ticker.removeListener(_update);
    super.dispose();
  }
}
