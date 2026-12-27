import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../data/schema.dart';
import '../../domain/news_feed.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';
import '../widgets/local_time.dart';
import 'news_texts.dart';

/// One item of the feed: label, time, text, and for the end of a rumour the
/// rumour. Screen readers hear one sentence.
class NewsRow extends StatelessWidget {
  const NewsRow({
    super.key,
    required this.item,
    required this.universe,
    required this.nowMs,
    required this.isNew,
    this.onOpen,
  });

  final FeedItem item;
  final Universe universe;
  final int nowMs;

  /// Out since the player last looked.
  final bool isNew;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final toLocal = AppScope.toLocalOf(context);
    String text(FeedItem item, {bool spoken = false}) =>
        newsText(l10n, universe, item, locale, toLocal,
            nowMs: nowMs, spoken: spoken);
    String when(int ms) =>
        relativeDayTime(l10n, toLocal(ms), toLocal(nowMs), locale);

    final label = newsLabel(l10n, item.kind);
    final about = item.about;
    final aboutTitle =
        about == null ? null : l10n.newsFirstRumor(when(about.timeMs));
    final outcome = switch (item.outcome) {
      FeedKind.rumorConfirmed => l10n.newsLaterConfirmed,
      FeedKind.rumorDenied => l10n.newsLaterDenied,
      _ => null,
    };
    return Semantics(
      container: true,
      excludeSemantics: true,
      button: onOpen == null ? null : true,
      onTap: onOpen,
      label: [
        label,
        when(item.timeMs),
        if (isNew) l10n.newsNew,
        text(item, spoken: true),
        ?aboutTitle,
        if (about != null) text(about, spoken: true),
        ?outcome,
      ].join(', '),
      child: InkWell(
        onTap: onOpen,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.surface2)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        NewsTag(label),
                        Text(localClock(context, item.timeMs),
                            style: AppText.caption),
                      ],
                    ),
                  ),
                  if (isNew) ...[const SizedBox(width: 8), _New(l10n.newsNew)],
                ],
              ),
              const SizedBox(height: 4),
              Text(text(item), style: AppText.body),
              if (about != null)
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.only(left: 10),
                  decoration: const BoxDecoration(
                    border: Border(
                        left: BorderSide(color: AppColors.outline, width: 2)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(aboutTitle!, style: AppText.caption),
                      Text(text(about), style: AppText.caption),
                    ],
                  ),
                ),
              if (outcome != null) ...[
                const SizedBox(height: 4),
                Text(outcome,
                    style: AppText.caption.copyWith(
                        fontWeight: FontWeight.w500, color: AppColors.text)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The label with the kind of a news item.
class NewsTag extends StatelessWidget {
  const NewsTag(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.outline),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(text,
            style: AppText.caption.copyWith(
                fontWeight: FontWeight.w500, color: AppColors.text)),
      );
}

class _New extends StatelessWidget {
  const _New(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: AppColors.accent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(text,
            style: AppText.caption.copyWith(
                fontWeight: FontWeight.w700, color: AppColors.onWarning)),
      );
}

/// Says without a number that there is unread news. The words for it belong to
/// what the dot is on.
class UnreadDot extends StatelessWidget {
  const UnreadDot({super.key, this.size = 8, this.border});

  final double size;
  final BoxBorder? border;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: AppColors.warning,
            shape: BoxShape.circle,
            border: border,
          ),
        ),
      );
}
