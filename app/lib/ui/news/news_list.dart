import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../account_controller.dart';
import '../../app_scope.dart';
import '../../domain/lesson.dart';
import '../../domain/news_feed.dart';
import '../../l10n/app_localizations.dart';
import '../education/lesson_popup.dart';
import '../theme.dart';
import '../widgets/local_time.dart';
import 'news_feed_notifier.dart';
import 'news_row.dart';
import 'news_texts.dart';

/// The rows of [feed] by day. While the player looks at them they count as
/// seen; those that were not before keep their "new" until the list is left.
class NewsList extends StatefulWidget {
  const NewsList({
    super.key,
    required this.feed,
    this.screen,
    this.isOpen = true,
    this.openingCue,
    this.onOpenCompany,
    this.shrinkWrap = false,
  });

  final NewsFeedNotifier feed;

  /// The screen that lesson pop-ups belong to, if the list is in a window above
  /// it.
  final BuildContext? screen;

  /// False while the list is only passing by, as during a swipe.
  final bool isOpen;

  /// Comes before the cue for a rumour.
  final LessonTrigger? openingCue;

  /// Null: the rows do not open anything.
  final ValueChanged<String>? onOpenCompany;
  final bool shrinkWrap;

  @override
  State<NewsList> createState() => _NewsListState();
}

class _NewsListState extends State<NewsList> {
  late AccountController _account;
  bool _isCovered = false;

  /// What had been seen when the list was opened.
  int? _seenAtOpeningMs;

  /// The mark that is being written.
  int? _markingMs;
  bool _openingCued = false;
  bool _rumorCued = false;

  @override
  void initState() {
    super.initState();
    widget.feed.addListener(_feedChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Also after each change of the account.
    _account = AppScope.accountOf(context);
    _isCovered = !(ModalRoute.isCurrentOf(context) ?? true);
    _look();
  }

  @override
  void didUpdateWidget(NewsList old) {
    super.didUpdateWidget(old);
    if (old.feed != widget.feed) {
      old.feed.removeListener(_feedChanged);
      widget.feed.addListener(_feedChanged);
    }
    _look();
  }

  @override
  void dispose() {
    widget.feed.removeListener(_feedChanged);
    super.dispose();
  }

  void _feedChanged() => setState(_look);

  void _look() {
    if (!widget.isOpen) {
      _seenAtOpeningMs = null;
      _openingCued = _rumorCued = false;
      return;
    }
    _seenAtOpeningMs ??= _account.progress
        ?.newsSeenUntilMs(companyId: widget.feed.companyId);
    if (_isCovered) return;
    _markSeen();
    _cueLessons();
  }

  /// The mark is the time of the newest row and never the clock: news that is
  /// downloaded late would be behind it.
  void _markSeen() {
    final feed = widget.feed;
    if (!feed.canMark || !feed.isUnread(_account.progress)) return;
    final newestMs = feed.items.first.timeMs;
    if (newestMs == _markingMs) return;
    _markingMs = newestMs;
    // One that fails is tried again at the next tick.
    unawaited(_account
        .markNewsSeen(newestMs, companyId: feed.companyId)
        .whenComplete(() => _markingMs = null));
  }

  void _cueLessons() {
    // Nothing can be offered yet, and the cues would be used up.
    if (_account.progress == null) return;
    final cues = [
      if (!_openingCued) ?widget.openingCue,
      if (!_rumorCued &&
          widget.feed.items.any((item) => item.kind == FeedKind.rumor))
        LessonTrigger.rumorSeen,
    ];
    _openingCued = true;
    if (cues.isEmpty) return;
    _rumorCued |= cues.contains(LessonTrigger.rumorSeen);
    // A pop-up cannot be opened during a build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final screen = widget.screen ?? context;
      for (final cue in cues) {
        if (screen.mounted) unawaited(maybeShowLesson(screen, cue));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final toLocal = AppScope.toLocalOf(context);
    final feed = widget.feed;
    final universe = feed.snapshot?.universe;
    if (universe == null || feed.items.isEmpty) return const _NoNews();

    final now = toLocal(feed.nowMs);
    // Headings and items.
    final rows = <Object>[];
    DateTime? last;
    for (final item in feed.items) {
      final local = toLocal(item.timeMs);
      // Writing a date takes long, so once per day and not once per row.
      if (last == null || !DateUtils.isSameDay(last, local)) {
        rows.add(dayHeading(l10n, local, now, locale));
      }
      last = local;
      rows.add(item);
    }
    final seenMs = _seenAtOpeningMs ??
        _account.progress?.newsSeenUntilMs(companyId: feed.companyId);
    return ListView.builder(
      shrinkWrap: widget.shrinkWrap,
      itemCount: rows.length + 1,
      itemBuilder: (context, i) {
        if (i == rows.length) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Text(l10n.newsListEnd, style: AppText.caption),
          );
        }
        final row = rows[i];
        if (row is! FeedItem) return _DayHeading('$row');
        final companyId = row.companyId;
        final open = widget.onOpenCompany;
        return NewsRow(
          key: ValueKey(row.id),
          item: row,
          universe: universe,
          nowMs: feed.nowMs,
          isNew: seenMs != null && row.timeMs > seenMs,
          onOpen: open == null ||
                  companyId == null ||
                  companyOf(universe, companyId) == null
              ? null
              : () => open(companyId),
        );
      },
    );
  }
}

class _DayHeading extends StatelessWidget {
  const _DayHeading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: Text(text,
              style: AppText.body.copyWith(
                  fontWeight: FontWeight.w500, color: AppColors.textMuted)),
        ),
      );
}

class _NoNews extends StatelessWidget {
  const _NoNews();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SafeArea(
      top: false,
      child: Center(
        heightFactor: 1,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l10n.newsEmptyTitle,
                  style: AppText.title, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(l10n.newsEmptyBody,
                  style: AppText.body, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}
