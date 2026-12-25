import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../domain/lesson.dart';
import '../../l10n/app_localizations.dart';
import '../../market_controller.dart';
import '../stock/stock_screen.dart';
import '../widgets/empty_state.dart';
import 'news_feed_notifier.dart';
import 'news_list.dart';
import 'news_row.dart';

/// Frame 21: the news of the whole market. It is the tab [index] of the
/// [DefaultTabController] above, and open only once that has settled on it.
class NewsTab extends StatefulWidget {
  const NewsTab({super.key, required this.feed, required this.index});

  final NewsFeedNotifier feed;
  final int index;

  @override
  State<NewsTab> createState() => _NewsTabState();
}

/// Rebuilds when the tab is opened or left and when the first data is there.
/// The list follows the ticks itself.
class _NewsTabState extends State<NewsTab> {
  Listenable? _changes;
  late TabController _tabs;
  late (bool isOpen, bool hasData) _shown;

  (bool, bool) get _now =>
      (_tabs.index == widget.index, widget.feed.snapshot != null);

  void _listen() {
    _changes?.removeListener(_changed);
    _changes = Listenable.merge([widget.feed, _tabs])..addListener(_changed);
    _shown = _now;
  }

  void _changed() {
    if (_now != _shown) setState(() => _shown = _now);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tabs = DefaultTabController.of(context);
    _listen();
  }

  @override
  void didUpdateWidget(NewsTab old) {
    super.didUpdateWidget(old);
    _listen();
  }

  @override
  void dispose() {
    _changes?.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (isOpen, hasData) = _shown;
    if (!hasData) {
      return Builder(
        builder: (context) =>
            AppScope.of(context).status == MarketStatus.loading
                ? const LoadingState()
                : const EmptyState(),
      );
    }
    return NewsList(
      feed: widget.feed,
      isOpen: isOpen,
      openingCue: LessonTrigger.newsTab,
      onOpenCompany: (id) =>
          Navigator.pushNamed(context, StockScreen.routeName, arguments: id),
    );
  }
}

/// The label of that tab, with a dot while there is unread news.
class NewsTabLabel extends StatelessWidget {
  const NewsTabLabel({super.key, required this.feed, required this.index});

  final NewsFeedNotifier feed;
  final int index;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tabs = DefaultTabController.of(context);
    final progress = AppScope.accountOf(context).progress;
    return ListenableBuilder(
      listenable: Listenable.merge([feed, tabs]),
      builder: (context, _) {
        // The open list marks the news itself.
        final unread = tabs.index != index && feed.isUnread(progress);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Text(l10n.monitorTabNews,
                semanticsLabel: unread ? l10n.newsUnreadSemantics : null),
            if (unread)
              const Positioned(
                top: 0,
                right: -12,
                child: UnreadDot(key: ValueKey('news-tab-dot')),
              ),
          ],
        );
      },
    );
  }
}
