import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../account_controller.dart';
import '../../app_scope.dart';
import '../../domain/away_summary.dart';
import '../../domain/catch_up_result.dart';
import '../../l10n/app_localizations.dart';
import '../app_shell.dart';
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
/// comes again; if the player leaves, the next summary has it. More than
/// [_most] events come as one notice, which tells only how many there are.
class AccountNotices extends StatefulWidget {
  const AccountNotices({super.key, required this.watcher, required this.child});

  final ScreenWatcher watcher;
  final Widget child;

  @override
  State<AccountNotices> createState() => _AccountNoticesState();
}

class _AccountNoticesState extends State<AccountNotices>
    with WidgetsBindingObserver {
  static const _most = 3;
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

  /// The short summary that is being told, and how many of its events were.
  AwaySummary? _summary;
  int _shown = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.watcher.onScreen.addListener(_screenChanged);
    orderMessage.addListener(_orderMessageChanged);
  }

  @override
  void dispose() {
    orderMessage.removeListener(_orderMessageChanged);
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

  /// The message of an order has removed ours, or is closed: ours comes then.
  /// It must not queue behind it in the messenger, which cannot take it out.
  void _orderMessageChanged() {
    if (orderMessage.value != null) _forget();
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
    final current = account.awaySummary;
    final summary =
        current?.presentation == AwayPresentation.notice ? current : null;
    if (summary != null && !identical(summary, _summary)) {
      _summary = summary;
      _shown = 0;
    }
    // Oldest first; the summary has them the other way round.
    final events = [
      ...?summary?.events.reversed.skip(_shown),
      ...account.notices,
    ];
    final isUntold = summary != null && _shown < _countOf(summary);
    final count = events.length + (isUntold ? summary.hiddenEvents : 0);
    if (count > _most) return _Notice(events, count);
    return events.isEmpty ? null : _Notice([events.first], 1);
  }

  static int _countOf(AwaySummary summary) =>
      summary.events.length + summary.hiddenEvents;

  void _showNext() {
    if (_current != null ||
        (orderMessage.value?.isOpen ?? false) ||
        !widget.watcher.onScreen.value ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused) {
      return;
    }
    final notice = _next;
    final universe = AppScope.of(context).snapshot?.universe;
    if (notice == null || universe == null) return;
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    _current = notice;
    unawaited(ScaffoldMessenger.of(context)
        .showSnackBar(messageBar(
          Icons.info_outline,
          AppColors.accent,
          notice.count > 1
              ? l10n.eventsMany('${notice.count}')
              : awayEventText(l10n, universe, notice.events.single, locale),
          button: notice.count > 1
              ? TextButton(
                  style: TextButton.styleFrom(
                      foregroundColor: AppColors.accent,
                      minimumSize: const Size(48, 48)),
                  onPressed: _openPortfolio,
                  child: Text(l10n.awayOpenPortfolio),
                )
              : null,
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
      if (reason == SnackBarClosedReason.action ||
          reason == SnackBarClosedReason.swipe ||
          reason == SnackBarClosedReason.dismiss) {
        _markShown(notice);
      }
      _forget();
      _queue();
    }));
  }

  void _openPortfolio() {
    ScaffoldMessenger.of(context)
        .hideCurrentSnackBar(reason: SnackBarClosedReason.action);
    final navigator = widget.watcher.navigator;
    if (navigator != null) AppShell.openPortfolio(navigator);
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
    final summary = _summary;
    final isOfSummary = summary != null &&
        identical(account.awaySummary, summary) &&
        summary.events.contains(notice.events.first);
    account.markNoticesShown(notice.events);
    if (!isOfSummary) return;
    _shown = notice.count > 1 ? _countOf(summary) : _shown + 1;
    if (_shown == _countOf(summary)) unawaited(account.markAwayShown());
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// One event, or all that wait; [count] has those too that are not listed.
class _Notice {
  _Notice(this.events, this.count);

  final List<AppliedEvent> events;
  final int count;
  bool isShown = false;
}
