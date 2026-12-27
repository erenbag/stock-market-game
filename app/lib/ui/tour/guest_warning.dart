import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../account_controller.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';
import '../trade/sheet_widgets.dart';
import 'first_tour.dart';

/// Tells once, after the first trade, that the progress is on this phone only.
/// It comes on whatever screen is open, but never over a sheet or another
/// window, and after the [FirstTour]. The other windows wait for both.
///
/// It counts as seen when the player closes it; until then it comes again at
/// every start. One for the whole app, among the observers of its navigator.
class GuestWarning extends NavigatorObserver {
  GuestWarning(this._tour);

  final FirstTour _tour;
  Route<Object?>? _top;
  AccountController? _account;

  /// The number of the ledger for which it was shown since the app started,
  /// whether or not that could be stored.
  int? _shownFor;
  bool _queued = false;

  /// To be called at every change of [account] and of the tour.
  static void accountChanged(BuildContext context, AccountController account) {
    for (final observer in Navigator.of(context).widget.observers) {
      if (observer is GuestWarning) {
        observer
          .._account = account
          .._queue();
      }
    }
  }

  /// Whether the tour runs or the warning is still to be opened.
  static bool isExpected(NavigatorState navigator, AccountController account) =>
      navigator.widget.observers.any((o) =>
          o is GuestWarning && (o._tour.step != null || o._isDue(account)));

  /// Whether the tour runs.
  static bool isTour(NavigatorState navigator) => navigator.widget.observers
      .any((o) => o is GuestWarning && o._tour.step != null);

  /// During a market reset there is no trade.
  bool _isDue(AccountController? account) =>
      account != null &&
      _shownFor != account.ledgerNumber &&
      _tour.step == null &&
      account.hasTraded &&
      !(account.progress?.guestWarned ?? true);

  @override
  void didChangeTop(Route<Object?> topRoute, Route<Object?>? previousTopRoute) {
    _top = topRoute;
    _queue();
  }

  /// After the frame, because the navigator cannot open anything while it
  /// closes something.
  void _queue() {
    if (_queued || !_isDue(_account)) return;
    _queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      unawaited(_show());
    });
  }

  Future<void> _show() async {
    final account = _account;
    final context = navigator?.context;
    if (account == null ||
        !_isDue(account) ||
        context == null ||
        _top is! PageRoute) {
      return;
    }
    _shownFor = account.ledgerNumber;
    await showDialog<void>(
      context: context,
      // A stray tap must not use up the window.
      barrierDismissible: false,
      builder: (_) => const _GuestDialog(),
    );
    await account.markGuestWarned();
  }
}

/// Frame 37.
class _GuestDialog extends StatelessWidget {
  const _GuestDialog();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      backgroundColor: AppColors.surface,
      scrollable: true,
      insetPadding: const EdgeInsets.all(24),
      title: Text(l10n.guestTitle, style: AppText.title),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.guestNote, style: AppText.body),
          const SizedBox(height: 16),
          DialogButton(
            l10n.guestOk,
            onPressed: () => Navigator.of(context).pop(),
            background: AppColors.accent,
            foreground: AppColors.onWarning,
          ),
        ],
      ),
    );
  }
}
