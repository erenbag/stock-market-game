import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../account_controller.dart';
import '../../l10n/app_localizations.dart';
import '../monitor/monitor_screen.dart';
import '../stock/stock_screen.dart';
import '../theme.dart';
import '../trade/sheet_widgets.dart';

/// What the player does next in the [FirstTour].
enum TourStep { office, market, stock, buy, done }

/// Leads a new player over the real screens to a first real purchase.
///
/// It runs for a ledger without a trade, from the moment on which something can
/// be bought, until the player has read the last sentence or skips it. A fund
/// order that fills ends it without that sentence. The step is where the player
/// is, so going back needs no care. Only its end is stored: if the app is closed
/// before that, it starts over.
///
/// One for the whole app; [observer] belongs among those of its navigator.
class FirstTour extends ChangeNotifier {
  FirstTour({required this._account, required this._nowMs}) {
    _account?.addListener(_update);
  }

  /// The name of the route on which the purchase is confirmed.
  static const buyRouteName = '/buy';

  /// Null only in tests of screens without an account.
  final AccountController? _account;
  final int Function() _nowMs;

  late final NavigatorObserver observer = _TourObserver(this);

  TourStep _place = TourStep.office;
  bool _running = false;
  bool _bought = false;

  /// For this run of the app, whether or not that could be stored.
  bool _ended = false;

  /// The ledger to which all this belongs.
  int _ledger = 0;

  /// What the listeners know.
  TourStep? _told;
  bool _disposed = false;

  /// Null while there is no tour.
  TourStep? get step => !_running
      ? null
      : _bought
          ? TourStep.done
          : _place;

  /// The tour of the app, if there is one. [context] hears of its changes.
  static FirstTour? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TourScope>()?.notifier;

  /// Ends the tour, before the purchase or after the last sentence.
  void skip() {
    if (!_running) return;
    _running = false;
    _ended = true;
    if (!_bought) unawaited(_account?.markTourDone());
    _tell();
  }

  /// To be called when the player goes to another tab: who does that has read
  /// the last sentence. Before the purchase it changes nothing.
  void tabChanged() {
    if (step == TourStep.done) scheduleMicrotask(skip);
  }

  /// At every change of the account and of the screen.
  void _update() {
    final account = _account;
    if (_disposed || account == null) return;
    if (_ledger != account.ledgerNumber) {
      _ledger = account.ledgerNumber;
      _running = _bought = _ended = false;
    }
    if (_ended) return;
    if (account.marketReset || !_bought && _isDamaged(account)) {
      _running = false;
    } else if (!_running) {
      _running = _canStart(account);
    } else if (!_bought && account.hasTraded) {
      _bought = account.hasBoughtStock;
      _running = _bought;
      _ended = !_bought;
      // If this fails, the trade says the same at the next start.
      unawaited(account.markTourDone());
    }
    _tell();
  }

  bool _isDamaged(AccountController account) =>
      account.tradeBlock(_nowMs()) == TradeBlock.ledgerDamaged;

  bool _canStart(AccountController account) {
    final progress = account.progress;
    return progress != null &&
        !progress.tourDone &&
        !account.hasTraded &&
        account.canTrade(_nowMs());
  }

  void _tell() {
    if (step == _told) return;
    _told = step;
    notifyListeners();
  }

  void _topChanged(Route<Object?> route) {
    _place = switch (route.settings.name) {
      _ when route.isFirst => TourStep.office,
      MonitorScreen.routeName => TourStep.market,
      StockScreen.routeName => TourStep.stock,
      buyRouteName => TourStep.buy,
      _ => _place,
    };
    // The navigator may be in the middle of a build.
    scheduleMicrotask(_update);
  }

  /// Whoever opens another screen has read the last sentence.
  void _pushed(Route<Object?> route) {
    if (step == TourStep.done && route is PageRoute) scheduleMicrotask(skip);
  }

  @override
  void dispose() {
    _disposed = true;
    _account?.removeListener(_update);
    super.dispose();
  }
}

class _TourObserver extends NavigatorObserver {
  _TourObserver(this._tour);

  final FirstTour _tour;

  @override
  void didPush(Route<Object?> route, Route<Object?>? previousRoute) =>
      _tour._pushed(route);

  @override
  void didChangeTop(Route<Object?> topRoute, Route<Object?>? previousTopRoute) =>
      _tour._topChanged(topRoute);
}

/// Provides the [FirstTour] to the widgets below.
class TourScope extends InheritedNotifier<FirstTour> {
  const TourScope({super.key, required FirstTour tour, required super.child})
      : super(notifier: tour);
}

/// The sentence of the tour on the screen of [step], or the last one after the
/// purchase. Nothing without a tour.
class TourCard extends StatelessWidget {
  const TourCard(this.step, {super.key, this.short = false});

  final TourStep step;

  /// Only the button, where the keyboard leaves no room.
  final bool short;

  @override
  Widget build(BuildContext context) {
    final tour = FirstTour.maybeOf(context);
    final current = tour?.step;
    if (tour == null || current == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final isDone = current == TourStep.done;
    final sentence = switch (isDone ? TourStep.done : step) {
      TourStep.office => l10n.tourOffice,
      TourStep.market => l10n.tourMarket,
      TourStep.stock => l10n.tourStock,
      TourStep.buy => l10n.tourBuy,
      TourStep.done => l10n.tourDone,
    };
    final text = Semantics(
      container: true,
      liveRegion: true,
      child: Text(sentence,
          style: AppText.body.copyWith(fontWeight: FontWeight.w500)),
    );
    final button = TextButton(
      onPressed: tour.skip,
      style: TextButton.styleFrom(
        foregroundColor: AppColors.accent,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 12),
      ),
      child: Text(isDone ? l10n.tourOk : l10n.tourSkip),
    );
    return Visibility(
      // It keeps its place, so that nothing below it jumps: on the stock screen
      // while the sheet has its own, and in the sheet that is closing.
      visible: switch (step) {
        TourStep.stock => current != TourStep.buy,
        TourStep.buy => !isDone,
        _ => true,
      },
      maintainSize: true,
      maintainAnimation: true,
      maintainState: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Material(
          color: AppColors.surface,
          elevation: 4,
          shape: const RoundedRectangleBorder(
            side: BorderSide(color: AppColors.accent, width: 2),
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
          child: Padding(
            padding: const EdgeInsets.only(left: 14, right: 4),
            child: short
                ? Align(alignment: Alignment.centerRight, child: button)
                : isLargeText(context)
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 12, right: 10),
                            child: text,
                          ),
                          Align(
                              alignment: Alignment.centerRight, child: button),
                        ],
                      )
                    : Row(
                        children: [
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: text,
                            ),
                          ),
                          button,
                        ],
                      ),
          ),
        ),
      ),
    );
  }
}

/// Tells the tour when the player goes to another tab of the
/// [DefaultTabController] above.
class TourTabs extends StatefulWidget {
  const TourTabs({super.key, required this.child});

  final Widget child;

  @override
  State<TourTabs> createState() => _TourTabsState();
}

class _TourTabsState extends State<TourTabs> {
  TabController? _tabs;
  FirstTour? _tour;
  int _index = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tour = FirstTour.maybeOf(context);
    final tabs = DefaultTabController.of(context);
    if (tabs == _tabs) return;
    _tabs?.removeListener(_changed);
    _tabs = tabs..addListener(_changed);
    _index = tabs.index;
  }

  void _changed() {
    if (_tabs!.index == _index) return;
    _index = _tabs!.index;
    _tour?.tabChanged();
  }

  @override
  void dispose() {
    _tabs?.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Draws a frame around what is to be tapped at [step], [gap] away from it, and
/// scrolls it into sight when that step comes. The layout stays as it is.
class TourTarget extends StatefulWidget {
  const TourTarget(this.step, {super.key, this.gap = 3, required this.child});

  final TourStep step;
  final double gap;
  final Widget child;

  @override
  State<TourTarget> createState() => _TourTargetState();
}

class _TourTargetState extends State<TourTarget> {
  bool _isNext = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wasNext = _isNext;
    _isNext = FirstTour.maybeOf(context)?.step == widget.step;
    if (!_isNext || wasNext) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // The frame too, with some room around it.
      final box = context.findRenderObject()! as RenderBox;
      box.showOnScreen(
          rect: (Offset.zero & box.size).inflate(widget.gap + 3 + 6));
    });
  }

  @override
  Widget build(BuildContext context) => Stack(
        clipBehavior: Clip.none,
        fit: StackFit.passthrough,
        children: [
          widget.child,
          if (_isNext)
            Positioned.fill(
              left: -widget.gap - 3,
              top: -widget.gap - 3,
              right: -widget.gap - 3,
              bottom: -widget.gap - 3,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.accent, width: 3),
                    borderRadius: BorderRadius.circular(12 + widget.gap),
                  ),
                ),
              ),
            ),
        ],
      );
}
