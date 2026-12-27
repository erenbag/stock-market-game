import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../account_controller.dart';
import '../../l10n/app_localizations.dart';
import '../away/away_window.dart';
import '../office/office_picture.dart';
import '../theme.dart';
import '../trade/sheet_widgets.dart';
import 'level_names.dart';
import 'tool_list.dart';

/// Shows the window for a new level on whatever screen is open, but never over
/// a sheet, a question or a lesson pop-up: it comes when those are closed, and
/// after the summary of an absence. A lesson pop-up in turn waits for this
/// window, as for any other.
///
/// The level counts as shown when the player closes the window; until then it
/// comes again at every start. One for the whole app, among the observers of
/// its navigator.
class LevelUpWindow extends NavigatorObserver {
  Route<Object?>? _top;
  AccountController? _account;

  /// The highest level shown since the app started, whether or not that could
  /// be stored.
  int _shown = 1;
  bool _queued = false;

  /// To be called at every change of [account].
  static void accountChanged(BuildContext context, AccountController account) {
    final level = account.progress?.level;
    for (final observer in Navigator.of(context).widget.observers) {
      if (observer is LevelUpWindow) {
        // A level never goes back, so this is that of a new ledger.
        if (level != null && level < observer._shown) observer._shown = 1;
        observer
          .._account = account
          .._queue();
      }
    }
  }

  @override
  void didChangeTop(Route<Object?> topRoute, Route<Object?>? previousTopRoute) {
    _top = topRoute;
    _queue();
  }

  /// The last level that was shown and the one to show; null if there is none.
  (int, int)? get _due {
    final progress = _account?.progress;
    if (progress == null) return null;
    // The first evaluation may raise the level once more in a moment.
    if (progress.next == null && progress.nextRule != null) return null;
    final shown = max(_shown, progress.levelShown);
    return progress.level > shown ? (shown, progress.level) : null;
  }

  /// After the frame, because what closes a window may open a screen next.
  void _queue() {
    if (_queued || _due == null) return;
    _queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      unawaited(_show());
    });
  }

  Future<void> _show() async {
    final due = _due;
    final context = navigator?.context;
    if (due == null ||
        context == null ||
        _top is! PageRoute ||
        AwayWindow.isExpected(navigator!, _account!)) {
      return;
    }
    final (from, level) = due;
    _shown = level;
    await showDialog<void>(
      context: context,
      // A stray tap must not use up the window.
      barrierDismissible: false,
      builder: (_) => _LevelUpDialog(from: from, level: level),
    );
    await _account?.markLevelShown(level);
  }
}

/// Frame 27.
class _LevelUpDialog extends StatelessWidget {
  const _LevelUpDialog({required this.from, required this.level});

  final int from;
  final int level;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      backgroundColor: AppColors.surface,
      scrollable: true,
      insetPadding: const EdgeInsets.all(24),
      content: SizedBox(
        width: 400, // or what the screen has
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.levelUpReached('$level'),
                style: AppText.caption, textAlign: TextAlign.center),
            Semantics(
              header: true,
              child: Text(l10n.levelUpTitle(levelName(l10n, level)),
                  style: AppText.title, textAlign: TextAlign.center),
            ),
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                height: 150,
                child: OfficePicture(level: level, fit: BoxFit.cover),
              ),
            ),
            const SizedBox(height: 8),
            Text(officeName(l10n, level),
                style: AppText.body.copyWith(fontWeight: FontWeight.w500),
                textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ToolList(l10n.levelUpTools, above: from, level: level),
            const SizedBox(height: 16),
            DialogButton(
              l10n.levelUpContinue,
              onPressed: () => Navigator.of(context).pop(),
              background: AppColors.accent,
              foreground: AppColors.onWarning,
            ),
          ],
        ),
      ),
    );
  }
}
