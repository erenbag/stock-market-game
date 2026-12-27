import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../account_controller.dart';
import '../../app_scope.dart';
import '../../data/schema.dart';
import '../../domain/away_summary.dart';
import '../../domain/catch_up_result.dart';
import '../../domain/money.dart';
import '../../domain/news_feed.dart';
import '../../l10n/app_localizations.dart';
import '../app_shell.dart';
import '../level/level_names.dart';
import '../news/news_row.dart';
import '../news/news_texts.dart';
import '../theme.dart';
import '../tour/guest_warning.dart';
import '../trade/sheet_widgets.dart';
import '../widgets/change_label.dart';
import '../widgets/local_time.dart';
import 'away_texts.dart';

const int _hourMs = 3600000;
const int _dayMs = 24 * _hourMs;

/// Shows the summary of an absence on whatever screen is open, but never over a
/// sheet or another window: it comes when those are closed. The windows for a
/// new level and for a dividend ask [isExpected] and come after it.
///
/// The absence counts as told when the player closes the window; until then it
/// comes again at every start. One for the whole app, among the observers of
/// its navigator.
class AwayWindow extends NavigatorObserver {
  Route<Object?>? _top;
  AccountController? _account;

  /// The summary that was closed last. It stays in the account if that could
  /// not be stored, and must not open the window over and over.
  AwaySummary? _closed;
  bool _queued = false;

  /// To be called at every change of [account].
  static void accountChanged(BuildContext context, AccountController account) {
    for (final observer in Navigator.of(context).widget.observers) {
      if (observer is AwayWindow) {
        observer
          .._account = account
          .._queue();
      }
    }
  }

  /// Whether the window is open, waits to be opened, or may still come from the
  /// refresh that runs, or waits for the tour or the guest warning.
  static bool isExpected(NavigatorState navigator, AccountController account) =>
      account.awayPending ||
      GuestWarning.isExpected(navigator, account) ||
      navigator.widget.observers
          .any((o) => o is AwayWindow && o._isNew(account.awaySummary));

  bool _isNew(AwaySummary? summary) =>
      summary != null &&
      summary.presentation == AwayPresentation.window &&
      !identical(summary, _closed);

  @override
  void didChangeTop(Route<Object?> topRoute, Route<Object?>? previousTopRoute) {
    _top = topRoute;
    _queue();
  }

  /// The tour and the guest warning come first. The market reset need not be
  /// asked for: there is no summary then.
  bool get _isDue {
    final account = _account;
    final navigator = this.navigator;
    return account != null &&
        navigator != null &&
        !GuestWarning.isExpected(navigator, account) &&
        !account.awayPending &&
        _isNew(account.awaySummary);
  }

  /// After the frame, because the navigator cannot open anything while it
  /// closes something.
  void _queue() {
    if (_queued || !_isDue) return;
    _queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      unawaited(_show());
    });
  }

  Future<void> _show() async {
    final context = navigator?.context;
    final account = _account;
    if (!_isDue ||
        account == null ||
        context == null ||
        _top is! PageRoute) {
      return;
    }
    final openPortfolio = await showDialog<bool>(
      context: context,
      // A stray tap must not use up the window.
      barrierDismissible: false,
      builder: (_) => const _AwayDialog(),
    );
    _closed = account.awaySummary;
    if (openPortfolio ?? false) AppShell.openPortfolio(navigator!);
    await account.markAwayShown();
  }
}

/// Frame 34. Pops with true to open the portfolio.
///
/// The player may leave and come back while it is open: it then shows the new
/// summary, and closes itself if there is none any more.
class _AwayDialog extends StatefulWidget {
  const _AwayDialog();

  @override
  State<_AwayDialog> createState() => _AwayDialogState();
}

class _AwayDialogState extends State<_AwayDialog> {
  AwaySummary? _summary;

  /// Runs at every change of the account.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final summary = AppScope.accountOf(context).awaySummary;
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    if (summary != null) {
      _summary = summary;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
        Navigator.of(context).pop();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final summary = _summary;
    final universe = AppScope.of(context).snapshot?.universe;
    if (summary == null || universe == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final awayMs = summary.awayMs;
    final toldMs = summary.untilMs - summary.sinceMs;
    final portfolio = DialogButton(
      l10n.awayOpenPortfolio,
      onPressed: () => Navigator.of(context).pop(true),
    );
    final ok = DialogButton(
      l10n.awayOk,
      onPressed: () => Navigator.of(context).pop(false),
      background: AppColors.accent,
      foreground: AppColors.onWarning,
    );
    return AlertDialog(
      backgroundColor: AppColors.surface,
      insetPadding: const EdgeInsets.all(24),
      contentPadding: const EdgeInsets.all(24),
      content: SizedBox(
        width: 400, // or what the screen has
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The buttons stay in view.
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                          awayMs == null ? l10n.awaySince : l10n.awayTitle,
                          style: AppText.title),
                    ),
                    if (awayMs != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        awayMs < 2 * _dayMs
                            ? l10n.awayHours('${awayMs ~/ _hourMs}')
                            : l10n.awayDays('${awayMs ~/ _dayMs}'),
                        style:
                            AppText.body.copyWith(color: AppColors.textMuted),
                      ),
                    ],
                    if (summary.afterKurus case final total?)
                      _Value(summary, total),
                    if (summary.newLevel case final level?)
                      _NewLevel(levelName(l10n, level)),
                    // Notices may have told some already.
                    if (awayMs != null || summary.events.isNotEmpty)
                      ..._events(l10n, universe, summary),
                    if (toldMs > 2 * _dayMs &&
                        summary.events.any((e) => e is StopSold))
                      _Note(l10n.awayOldSales),
                    if (summary.news.isNotEmpty) ...[
                      _Heading(l10n.awayNews),
                      for (final item in summary.news)
                        _News(item, universe,
                            isLast: identical(item, summary.news.last)),
                    ],
                    if (toldMs > 7 * _dayMs) _Note(l10n.awayOldNews),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (isLargeText(context)) ...[
              ok,
              const SizedBox(height: 8),
              portfolio,
            ] else
              Row(
                children: [
                  Expanded(child: portfolio),
                  const SizedBox(width: 12),
                  Expanded(child: ok),
                ],
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _events(
      AppLocalizations l10n, Universe universe, AwaySummary summary) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    return [
      _Heading(l10n.awayEvents),
      if (summary.events.isEmpty)
        Text(l10n.awayNoEvents, style: AppText.body),
      for (final event in summary.events)
        _Row(
          child: Text(awayEventText(l10n, universe, event, locale),
              style: AppText.body),
        ),
      if (summary.hiddenEvents > 0)
        Semantics(
          button: true,
          child: InkWell(
            onTap: () => Navigator.of(context).pop(true),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  Flexible(
                    child: Text(l10n.awayMore('${summary.hiddenEvents}'),
                        style: AppText.body.copyWith(
                            fontWeight: FontWeight.w500,
                            color: AppColors.accent)),
                  ),
                  const Icon(Icons.chevron_right,
                      size: 18, color: AppColors.accent),
                ],
              ),
            ),
          ),
        ),
    ];
  }
}

/// The total value and how it changed; without the change if that is unknown.
class _Value extends StatelessWidget {
  const _Value(this.summary, this.totalKurus);

  final AwaySummary summary;
  final int totalKurus;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final bp = summary.differenceBp;
    final change = switch (summary.differenceKurus) {
      null => null,
      0 => l10n.awayUnchanged,
      final kurus => (kurus > 0 ? l10n.awayRose : l10n.awayFell)(
          l10n.moneyTl(formatKurus(kurus.abs(), locale))),
    };
    return MergeSemantics(
      child: Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.bg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.awayValue, style: AppText.caption),
            Text(l10n.moneyTl(formatKurus(totalKurus, locale)),
                style: AppText.title),
            if (change != null)
              Text.rich(
                TextSpan(children: [
                  TextSpan(
                    text: changeText(bp, locale),
                    semanticsLabel: changeSemantics(l10n, bp, locale),
                    style: TextStyle(color: changeColor(bp)),
                  ),
                  TextSpan(text: ' · $change'),
                ]),
                style: AppText.caption.copyWith(fontWeight: FontWeight.w500),
              ),
          ],
        ),
      ),
    );
  }
}

class _NewLevel extends StatelessWidget {
  const _NewLevel(this.name);

  final String name;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.accent),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(AppLocalizations.of(context)!.awayNewLevel(name),
            style: AppText.body.copyWith(fontWeight: FontWeight.w500)),
      );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 4),
        child: Semantics(
          header: true,
          child: Text(text,
              style: AppText.body.copyWith(
                  fontWeight: FontWeight.w500, color: AppColors.textMuted)),
        ),
      );
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(text, style: AppText.caption),
      );
}

class _Row extends StatelessWidget {
  const _Row({required this.child, this.isLast = false});

  final Widget child;
  final bool isLast;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 5),
        decoration: isLast
            ? null
            : const BoxDecoration(
                border:
                    Border(bottom: BorderSide(color: AppColors.surface2))),
        child: child,
      );
}

/// Kind, time and text, without whether it is good or bad.
class _News extends StatelessWidget {
  const _News(this.item, this.universe, {required this.isLast});

  final FeedItem item;
  final Universe universe;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final toLocal = AppScope.toLocalOf(context);
    final nowMs = AppScope.of(context).nowMs();
    final isToday =
        DateUtils.isSameDay(toLocal(item.timeMs), toLocal(nowMs));
    String text({bool spoken = false}) =>
        newsText(l10n, universe, item, locale, toLocal,
            nowMs: nowMs, spoken: spoken);
    return MergeSemantics(
      child: _Row(
        isLast: isLast,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                NewsTag(newsLabel(l10n, item.kind)),
                Text(
                    isToday
                        ? localClock(context, item.timeMs)
                        : localDayTime(context)(item.timeMs),
                    style: AppText.caption),
              ],
            ),
            const SizedBox(height: 4),
            Text(text(),
                semanticsLabel: text(spoken: true), style: AppText.body),
          ],
        ),
      ),
    );
  }
}
