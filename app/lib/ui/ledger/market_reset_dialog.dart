import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../account_controller.dart';
import '../../app_scope.dart';
import '../../config/game_config.g.dart';
import '../../domain/money.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';
import '../trade/sheet_widgets.dart';

/// Shows the window for a market that has started anew on whatever screen is
/// open, but never over a sheet or another window: it comes when those are
/// closed. The other windows wait for it.
///
/// It stays until the player has a ledger for the new market, and comes again
/// at every start before that. One for the whole app, among the observers of
/// its navigator.
class MarketResetWindow extends NavigatorObserver {
  Route<Object?>? _top;
  AccountController? _account;
  bool _queued = false;

  /// To be called at every change of [account], before the other windows hear
  /// of it.
  static void accountChanged(BuildContext context, AccountController account) {
    for (final observer in Navigator.of(context).widget.observers) {
      if (observer is MarketResetWindow) {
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

  bool get _isDue => _account?.marketReset ?? false;

  /// After the frame, because the navigator cannot open anything while it
  /// closes something.
  void _queue() {
    if (_queued || !_isDue) return;
    _queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      final context = navigator?.context;
      if (!_isDue || context == null || _top is! PageRoute) return;
      unawaited(showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const _MarketResetDialog(),
      ));
    });
  }
}

/// Frame 39. Closes itself when the account belongs to the market again.
class _MarketResetDialog extends StatefulWidget {
  const _MarketResetDialog();

  @override
  State<_MarketResetDialog> createState() => _MarketResetDialogState();
}

class _MarketResetDialogState extends State<_MarketResetDialog> {
  bool _busy = false;
  bool _failed = false;
  bool _closing = false;

  /// Runs at every change of the account.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_closing || AppScope.accountOf(context).marketReset) return;
    _closing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    final started = await AppScope.accountOf(context).startInNewMarket();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failed = !started;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cash = formatQty(GameConfig.startingCashKurus ~/ 100,
        Localizations.localeOf(context).toLanguageTag());
    return PopScope(
      canPop: false,
      child: AlertDialog(
        backgroundColor: AppColors.surface,
        scrollable: true,
        insetPadding: const EdgeInsets.all(24),
        title: Text(l10n.marketResetTitle, style: AppText.title),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.marketResetBody(cash), style: AppText.body),
            if (_failed) ...[
              const SizedBox(height: 12),
              ReasonBox(l10n.marketResetFailed),
            ],
            const SizedBox(height: 16),
            DialogButton(
              l10n.marketResetStart,
              onPressed: _busy || _closing ? null : _start,
              background: AppColors.accent,
              foreground: AppColors.onWarning,
            ),
          ],
        ),
      ),
    );
  }
}
