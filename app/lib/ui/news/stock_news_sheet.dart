import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';
import '../trade/sheet_frame.dart';
import 'news_feed_notifier.dart';
import 'news_list.dart';
import 'news_row.dart';

/// Frame 22: the news of the company called [name] and of its sector. [screen]
/// is that of the stock and owns [feed].
Future<void> showStockNews(BuildContext screen,
        {required String name, required NewsFeedNotifier feed}) =>
    showAppSheet(
      screen,
      (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                        AppLocalizations.of(context)!.newsOfCompany(name),
                        style: AppText.title),
                  ),
                ),
                const CloseButton(color: AppColors.textMuted),
              ],
            ),
          ),
          Flexible(
              child: NewsList(feed: feed, screen: screen, shrinkWrap: true)),
        ],
      ),
    );

/// Opens that window; has a dot while there is unread news in it.
class StockNewsButton extends StatelessWidget {
  const StockNewsButton({super.key, required this.name, required this.feed});

  final String name;
  final NewsFeedNotifier feed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final progress = AppScope.accountOf(context).progress;
    return ListenableBuilder(
      listenable: feed,
      builder: (context, _) {
        final unread = feed.isUnread(progress);
        return OutlinedButton(
          onPressed: () => showStockNews(context, name: name, feed: feed),
          // The shape of the button would cut the dot.
          clipBehavior: Clip.none,
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.accent,
            side: const BorderSide(color: AppColors.accent),
            shape: const StadiumBorder(),
            // On the outline of the button, which is smaller than its tap
            // target.
            backgroundBuilder: (context, _, child) => Stack(
              fit: StackFit.passthrough,
              clipBehavior: Clip.none,
              children: [
                ?child,
                if (unread)
                  Positioned(
                    top: -1,
                    right: 2,
                    child: UnreadDot(
                      key: const ValueKey('stock-news-dot'),
                      size: 12,
                      border: Border.all(color: AppColors.surface, width: 2),
                    ),
                  ),
              ],
            ),
          ),
          child: Text(l10n.stockNews,
              semanticsLabel: unread ? l10n.newsUnreadSemantics : null),
        );
      },
    );
  }
}
