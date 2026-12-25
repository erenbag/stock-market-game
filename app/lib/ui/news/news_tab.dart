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
class NewsTab extends StatelessWidget {
  const NewsTab({super.key, required this.feed, required this.index});

  final NewsFeedNotifier feed;
  final int index;

  @override
  Widget build(BuildContext context) {
    final tabs = DefaultTabController.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([feed, tabs]),
      builder: (context, _) => feed.snapshot == null
          ? AppScope.of(context).status == MarketStatus.loading
              ? const LoadingState()
              : const EmptyState()
          : NewsList(
              feed: feed,
              screen: context,
              isOpen: tabs.index == index,
              openingCue: LessonTrigger.newsTab,
              onOpenCompany: (id) => Navigator.pushNamed(
                  context, StockScreen.routeName,
                  arguments: id),
            ),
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
