import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../account_controller.dart';
import '../../app_scope.dart';
import '../../domain/away_summary.dart';
import '../../domain/catch_up_result.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';
import '../trade/sheet_widgets.dart';
import 'away_texts.dart';
import 'away_window.dart';

/// Whether a screen is on top, not a sheet or a window. One for the whole app,
/// among the observers of its navigator.
class ScreenWatcher extends NavigatorObserver {
  final _onScreen = ValueNotifier(false);
  ValueListenable<bool> get onScreen => _onScreen;

  @override
  void didChangeTop(Route<Object?> topRoute, Route<Object?>? previousTopRoute) =>
      _onScreen.value = topRoute is PageRoute;
}

/// Tells at the bottom of the screen, one after the other, what the market did
/// to the account while the player is here or was away for less than an hour.
/// Below the [ScaffoldMessenger] and above the navigator of the app.
///
/// A notice counts as shown after [_enough] on a screen that nothing covers, or
/// when the player swipes it away. One that was covered or replaced before that
/// comes again; if the player leaves, the next summary has it.
class AccountNotices extends StatefulWidget {
  const AccountNotices({super.key, required this.watcher, required this.child});

  final ScreenWatcher watcher;
  final Widget child;

  @override
  State<AccountNotices> createState() => _AccountNoticesState();
}

class _AccountNoticesState extends State<AccountNotices>
    with WidgetsBindingObserver {
  static const _enough = Duration(seconds: 2);
  static const _duration = Duration(seconds: 6);

  /// When the platform says that a screen reader or the like is in use: the
  /// text is read out first, and it takes longer to get to it.
  static const _longDuration = Duration(seconds: 20);

  AccountController? _account;

  /// The notice that was handed to the messenger and is not closed.
  _Notice? _current;
  bool _visible = false;
  Timer? _counting;
  bool _queued = false;

  /// The short summary that is being told, how many of its notices were shown,
  /// and whether that was all.
  AwaySummary? _summary;
  int _shown = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.watcher.onScreen.addListener(_screenChanged);
    orderMessages.addListener(_orderMessageShown);
  }

  @override
  void dispose() {
    orderMessages.removeListener(_orderMessageShown);
    widget.watcher.onScreen.removeListener(_screenChanged);
    WidgetsBinding.instance.removeObserver(this);
    _counting?.cancel();
    super.dispose();
  }

  /// Runs at every change of the account.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _account = AppScope.accountOf(context);
    _queue();
  }

  void _screenChanged() {
    _count();
    _queue();
  }

  /// The order's message has removed every other one from the messenger. Ours
  /// comes behind it.
  void _orderMessageShown() {
    _forget();
    _queue();
  }

  /// What was not told yet belongs to the next summary.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      final current = _current;
      _forget();
      if (current == null || current.isShown) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..removeCurrentSnackBar();
    } else if (state == AppLifecycleState.resumed) {
      _queue();
    }
  }

  void _forget() {
    _counting?.cancel();
    _counting = null;
    _current = null;
    _visible = false;
  }

  /// After the frame, and after the windows that open then: they come first.
  void _queue() {
    if (_queued) return;
    _queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => scheduleMicrotask(() {
          _queued = false;
          if (mounted) _showNext();
        }));
  }

  _Notice? get _next {
    final account = _account;
    final navigator = widget.watcher.navigator;
    if (account == null ||
        navigator == null ||
        AwayWindow.isExpected(navigator, account)) {
      return null;
    }
    final summary = account.awaySummary;
    if (summary != null && summary.presentation == AwayPresentation.notice) {
      if (!identical(summary, _summary)) {
        _summary = summary;
        _shown = 0;
      }
      // Oldest first; the summary has them the other way round.
      final events = [...summary.events.reversed];
      if (_shown < events.length) return _Notice(events[_shown]);
      if (_shown == events.length && summary.hiddenEvents > 0) {
        return _Notice.more(summary.hiddenEvents);
      }
    }
    final event = account.notices.firstOrNull;
    return event == null ? null : _Notice(event);
  }

  void _showNext() {
    if (_current != null ||
        !widget.watcher.onScreen.value ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused) {
      return;
    }
    final notice = _next;
    final universe = AppScope.of(context).snapshot?.universe;
    if (notice == null || universe == null) return;
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final event = notice.event;
    _current = notice;
    unawaited(ScaffoldMessenger.of(context)
        .showSnackBar(messageBar(
          Icons.info_outline,
          AppColors.accent,
          event == null
              ? l10n.awayMore('${notice.more}')
              : awayEventText(l10n, universe, event, locale),
          duration: MediaQuery.accessibleNavigationOf(context)
              ? _longDuration
              : _duration,
          // Once for every screen that shows it.
          onVisible: () {
            if (!identical(_current, notice)) return;
            _visible = true;
            _count();
          },
        ))
        .closed
        .then((reason) {
      if (!mounted || !identical(_current, notice)) return;
      if (reason == SnackBarClosedReason.swipe ||
          reason == SnackBarClosedReason.dismiss) {
        _markShown(notice);
      }
      _forget();
      _queue();
    }));
  }

  /// Starts or stops the time that the notice can be seen.
  void _count() {
    final current = _current;
    _counting?.cancel();
    _counting = null;
    if (current == null ||
        current.isShown ||
        !_visible ||
        !widget.watcher.onScreen.value) {
      return;
    }
    _counting = Timer(_enough, () => _markShown(current));
  }

  void _markShown(_Notice notice) {
    final account = _account;
    if (notice.isShown || account == null) return;
    notice.isShown = true;
    final event = notice.event;
    final summary = _summary;
    final isOfSummary = summary != null &&
        identical(account.awaySummary, summary) &&
        (event == null || summary.events.contains(event));
    if (event != null) account.markNoticeShown(event);
    if (!isOfSummary) return;
    _shown++;
    if (_shown == summary.events.length + (summary.hiddenEvents > 0 ? 1 : 0)) {
      unawaited(account.markAwayShown());
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// One event, or how many more there were.
class _Notice {
  _Notice(AppliedEvent this.event) : more = 0;
  _Notice.more(this.more) : event = null;

  final AppliedEvent? event;
  final int more;
  bool isShown = false;
}
