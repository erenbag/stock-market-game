import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../account_controller.dart';
import '../../app_scope.dart';
import '../../data/ledger/ledger_store.dart' show newClientOrderId;
import '../../domain/account.dart';
import '../../l10n/app_localizations.dart';
import '../../market_controller.dart';
import '../theme.dart';
import 'sheet_widgets.dart';

/// How a sheet sends its one order and shows how that ended.
mixin OrderSheet<T extends StatefulWidget> on State<T> {
  /// One sheet is one order: whatever is tried again or changed after a
  /// refusal, the ledger writes at most one order with this id.
  final String orderId = newClientOrderId(Random.secure());

  /// From the tap on the button until the order has ended or was called off.
  bool busy = false;

  /// The account when the order was sent, null while none is running. The sheet
  /// shows it: the order itself changes the account, and the sheet would judge
  /// it a second time.
  AccountState? _accountBefore;

  /// Why the last try was refused, until the next one or another input, or
  /// until a tick at which the reason has passed.
  TradeError? refusal;
  int _refusals = 0;

  /// For the [ReasonBox]: a new one for every refusal, so that the same reason
  /// is read out and scrolled into sight again.
  Key get reasonKey => ValueKey(_refusals);

  /// That of the screen below.
  Listenable get ticker;

  /// Whether the order as it is entered could go through now.
  bool couldSubmit(MarketController market, AccountController controller);

  AccountState? shownAccount(AccountController controller) =>
      _accountBefore ?? controller.account;

  @override
  void initState() {
    super.initState();
    ticker.addListener(_dropPassedRefusal);
  }

  @override
  void dispose() {
    ticker.removeListener(_dropPassedRefusal);
    super.dispose();
  }

  void inputChanged() => setState(() => refusal = null);

  /// These refusals are about a moment. They go once the order could go through
  /// again; the others stay until the player does something.
  void _dropPassedRefusal() {
    final passes = switch (refusal) {
      TradeError.noPrice ||
      TradeError.eventsPending ||
      TradeError.clockBehind =>
        true,
      _ => false,
    };
    if (passes &&
        couldSubmit(AppScope.of(context), AppScope.accountOf(context))) {
      setState(() => refusal = null);
    }
  }

  /// Asks [confirm], if there is one, and sends the order. A finished order
  /// closes the sheet and shows [doneText]; a refusal is shown in the sheet, or
  /// as a message once the sheet is gone.
  ///
  /// [onDone] comes last and only after a finished order.
  ///
  /// The callbacks other than [confirm] may run when the sheet is gone.
  Future<void> submitOrder({
    Future<bool?> Function()? confirm,
    required Future<OrderResult> Function(AccountController account) send,
    required String? Function(OrderResult result) doneText,
    required String Function(TradeError error) refusalText,
    void Function(OrderResult result)? onDone,
  }) async {
    if (busy) return;
    // The sheet may be gone when the order ends; these are not.
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context);
    final account = AppScope.accountOf(context);
    setState(() {
      busy = true;
      refusal = null;
    });

    if (confirm != null) {
      final goOn = await confirm();
      if (!mounted) return;
      if (goOn != true) {
        setState(() => busy = false);
        return;
      }
    }

    setState(() => _accountBefore = account.account);
    final result = await send(account);
    // Not when the player has just dismissed the sheet and it slides away: a
    // pop would then close the screen below.
    final isOpen = mounted && (route?.isCurrent ?? false);
    if (result is OrderRejected) {
      if (mounted) {
        setState(() {
          busy = false;
          _accountBefore = null;
          refusal = result.error;
          _refusals++;
        });
      }
      if (!isOpen) {
        showOrderMessage(messenger, Icons.info_outline, AppColors.text,
            l10n.tradeNotDone(refusalText(result.error)));
      }
      return;
    }
    if (isOpen) navigator.pop();
    final text = doneText(result);
    if (text != null) {
      showOrderMessage(messenger, Icons.check, AppColors.up, text);
    }
    onDone?.call(result);
  }
}
