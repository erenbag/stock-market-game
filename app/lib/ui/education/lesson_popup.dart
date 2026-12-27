import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../data/ledger/progress_store.dart';
import '../../data/lesson_loader.dart';
import '../../domain/lesson.dart';
import '../../l10n/app_localizations.dart';
import '../away/away_window.dart';
import '../theme.dart';
import '../tour/guest_warning.dart';
import '../trade/sheet_widgets.dart';
import '../widgets/whole_text.dart';
import 'lesson_screen.dart';

/// Offers the lesson of [trigger] if the player has neither completed it nor
/// seen its pop-up. [context] is that of the screen on which it happened, not
/// of a sheet above it: the pop-up waits until nothing covers that screen.
///
/// There is at most one pop-up each time a screen is opened. Nothing is shown
/// while the progress is not loaded or the first tour runs, nor without a
/// [LessonOffers] on the navigator.
Future<void> maybeShowLesson(
    BuildContext context, LessonTrigger trigger) async {
  await LessonOffers._of(context)?._offer(context, trigger);
}

/// [maybeShowLesson] for something that ends later, such as an order: the
/// screen of [context] may be gone by then, and an event is then offered at the
/// next opening of another one.
ValueChanged<LessonTrigger> lessonCallback(BuildContext context) {
  final offers = LessonOffers._of(context);
  return (trigger) {
    if (context.mounted) {
      unawaited(maybeShowLesson(context, trigger));
    } else {
      offers?._miss(trigger);
    }
  };
}

/// These happen once; the others happen again whenever the screen is opened.
const _events = {
  LessonTrigger.fundOrderPlaced,
  LessonTrigger.firstTrade,
  LessonTrigger.concentrationWarning,
  LessonTrigger.boughtLoser,
  LessonTrigger.dividendPaid,
};

/// Decides for [maybeShowLesson] when a pop-up may come. One for the whole
/// app, among the observers of its navigator.
class LessonOffers extends NavigatorObserver {
  /// Screens that were covered when something happened on them, or on which the
  /// summary of an absence was still to come.
  final _waiting = <Route<Object?>, (BuildContext, Set<LessonTrigger>)>{};

  /// Events whose screen had already had its pop-up or was closed. The next
  /// screen that is opened offers one if it has none of its own.
  final _missed = <LessonTrigger>{};

  /// Lessons offered since the app started, whether or not that was stored, and
  /// those that cannot be because their file is broken.
  final _offered = <String>{};

  /// The screens that have had their pop-up.
  final _used = Expando<bool>();

  static LessonOffers? _of(BuildContext context) =>
      _on(Navigator.of(context));

  static LessonOffers? _on(NavigatorState navigator) =>
      navigator.widget.observers.whereType<LessonOffers>().firstOrNull;

  /// To be called when the summary of an absence may no longer be expected.
  /// Offers what waited on the open screen, after the windows that open at the
  /// end of this frame.
  static void retry(NavigatorState navigator) {
    final offers = _on(navigator);
    if (offers == null || offers._waiting.isEmpty) return;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => offers._waiting.keys
          .where((route) => route.isCurrent)
          .toList()
          .forEach(offers._offerWaiting))
      ..ensureVisualUpdate();
  }

  static LessonInfo _lessonOf(LessonTrigger trigger) =>
      lessonCatalog.firstWhere((l) => l.trigger == trigger);

  bool _isNew(LessonTrigger trigger, ProgressState progress) {
    final id = _lessonOf(trigger).id;
    return !_offered.contains(id) &&
        !progress.popupsSeen.contains(id) &&
        !progress.lessonsDone.containsKey(id);
  }

  Future<void> _offer(BuildContext context, LessonTrigger trigger) async {
    final account = AppScope.accountOf(context);
    final progress = account.progress;
    final route = ModalRoute.of(context);
    if (progress == null || route == null) return;
    final isNew = _isNew(trigger, progress);
    // What happens in the tour is offered later, on another screen.
    if (GuestWarning.isTour(route.navigator!)) {
      if (isNew) _miss(trigger);
      return;
    }
    if (_used[route] ?? false) {
      if (isNew) _miss(trigger);
      return;
    }
    // The warning or the summary opens in a moment, on this screen.
    bool mustWait() =>
        !route.isCurrent ||
        GuestWarning.isExpected(route.navigator!, account) ||
        AwayWindow.isExpected(route.navigator!, account);
    if (mustWait()) {
      if (isNew) _wait(route, context, trigger);
      return;
    }
    _missed.removeWhere((t) => !_isNew(t, progress));
    final next = isNew
        ? trigger
        : _events.contains(trigger)
            ? null
            : _missed.firstOrNull;
    if (next == null) return;

    // Before the text is there, so that a second trigger does not come too.
    _used[route] = true;
    final Lesson lesson;
    try {
      lesson = await LessonLoader(DefaultAssetBundle.of(context)).load(
          _lessonOf(next), Localizations.localeOf(context).languageCode);
    } on LessonFormatException {
      _used[route] = null;
      _offered.add(_lessonOf(next).id);
      // There may be another one behind it.
      return context.mounted ? _offer(context, trigger) : null;
    }
    if (!context.mounted) return _miss(next);
    if (mustWait()) {
      _used[route] = null;
      return _wait(route, context, next);
    }
    _offered.add(lesson.id);
    _missed.remove(next);
    final open = await showDialog<bool>(
      context: context,
      barrierLabel: AppLocalizations.of(context)!.windowClose,
      builder: (_) => _LessonDialog(lesson),
    );
    unawaited(account.markPopupSeen(lesson.id));
    if (open == true && context.mounted) {
      unawaited(Navigator.pushNamed(context, LessonScreen.routeName,
          arguments: lesson.id));
    }
  }

  void _miss(LessonTrigger trigger) {
    if (_events.contains(trigger)) _missed.add(trigger);
  }

  void _wait(
      Route<Object?> route, BuildContext context, LessonTrigger trigger) {
    // A screen that is sliding away does not come back.
    if (!route.isActive) return _miss(trigger);
    _waiting.putIfAbsent(route, () => (context, {})).$2.add(trigger);
  }

  @override
  void didPop(Route<Object?> route, Route<Object?>? previousRoute) {
    _waiting.remove(route)?.$2.forEach(_miss);
    retry(navigator!);
  }

  void _offerWaiting(Route<Object?> route) {
    final waiting = _waiting.remove(route);
    if (waiting == null) return;
    final (context, triggers) = waiting;
    for (final trigger in triggers) {
      if (context.mounted) {
        unawaited(_offer(context, trigger));
      } else {
        _miss(trigger);
      }
    }
  }
}

/// Tells [maybeShowLesson] that what [child] shows has been opened.
class LessonCue extends StatefulWidget {
  const LessonCue({super.key, required this.trigger, required this.child});

  final LessonTrigger trigger;
  final Widget child;

  @override
  State<LessonCue> createState() => _LessonCueState();
}

class _LessonCueState extends State<LessonCue> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(maybeShowLesson(context, widget.trigger));
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Frame 25. Pops with true to open the lesson.
class _LessonDialog extends StatelessWidget {
  const _LessonDialog(this.lesson);

  final Lesson lesson;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final later = DialogButton(
      l10n.lessonPopupLater,
      onPressed: () => Navigator.of(context).pop(false),
    );
    final open = DialogButton(
      l10n.lessonPopupOpen,
      onPressed: () => Navigator.of(context).pop(true),
      background: AppColors.accent,
      foreground: AppColors.onWarning,
    );
    return AlertDialog(
      backgroundColor: AppColors.surface,
      scrollable: true,
      insetPadding: const EdgeInsets.all(24),
      title: WholeText(lesson.title, style: AppText.title),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          WholeText(lesson.popup, style: AppText.body),
          const SizedBox(height: 16),
          if (isLargeText(context)) ...[
            open,
            const SizedBox(height: 8),
            later,
          ] else
            Row(
              children: [
                Expanded(child: later),
                const SizedBox(width: 12),
                Expanded(child: open),
              ],
            ),
        ],
      ),
    );
  }
}
