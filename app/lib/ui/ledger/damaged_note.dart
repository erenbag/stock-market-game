import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../account_controller.dart';
import '../../app_scope.dart';
import '../../config/game_config.g.dart';
import '../../domain/money.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';
import '../trade/sheet_widgets.dart';

/// Puts a damaged ledger aside and opens a new account, after a question, or
/// says that the ledger turned out to be sound. Part of the [ReasonBox] that
/// says why.
class StartOverButton extends StatefulWidget {
  const StartOverButton({super.key});

  @override
  State<StartOverButton> createState() => _StartOverButtonState();
}

class _StartOverButtonState extends State<StartOverButton> {
  bool _busy = false;
  bool _failed = false;

  Future<void> _startOver() async {
    final account = AppScope.accountOf(context);
    final navigator = Navigator.of(context, rootNavigator: true);
    setState(() {
      _busy = true;
      _failed = false;
    });
    final goOn = await showDialog<bool>(
      context: context,
      barrierLabel: AppLocalizations.of(context)!.windowClose,
      builder: (_) => const _StartOverDialog(),
    );
    final result = goOn == true ? await account.startOver() : null;
    // Not a snack bar, which would be behind an open sheet.
    if (result == StartOver.kept && !account.marketReset && navigator.mounted) {
      unawaited(showDialog<void>(
        context: navigator.context,
        barrierLabel: AppLocalizations.of(navigator.context)!.windowClose,
        builder: (_) => const _KeptDialog(),
      ));
    }
    // Gone with the box when it worked.
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failed = result == StartOver.failed;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_failed)
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.only(left: 28, top: 8),
              child: Text(l10n.startOverFailed, style: reasonText),
            ),
          ),
        ReasonButton(l10n.startOver, onPressed: _busy ? null : _startOver),
      ],
    );
  }
}

class _KeptDialog extends StatelessWidget {
  const _KeptDialog();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      backgroundColor: AppColors.surface,
      scrollable: true,
      insetPadding: const EdgeInsets.all(24),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.startOverKept, style: AppText.body),
          const SizedBox(height: 16),
          DialogButton(
            l10n.levelOk,
            onPressed: () => Navigator.of(context).pop(),
            background: AppColors.accent,
            foreground: AppColors.onWarning,
          ),
        ],
      ),
    );
  }
}

class _StartOverDialog extends StatelessWidget {
  const _StartOverDialog();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cash = formatQty(GameConfig.startingCashKurus ~/ 100,
        Localizations.localeOf(context).toLanguageTag());
    final cancel = DialogButton(l10n.startOverCancel,
        onPressed: () => Navigator.of(context).pop(false));
    final confirm = DialogButton(
      l10n.startOver,
      onPressed: () => Navigator.of(context).pop(true),
      background: AppColors.warning,
      foreground: AppColors.onWarning,
    );
    return AlertDialog(
      backgroundColor: AppColors.surface,
      scrollable: true,
      insetPadding: const EdgeInsets.all(24),
      title: Text(l10n.startOverTitle, style: AppText.title),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.startOverBody(cash), style: AppText.body),
          const SizedBox(height: 16),
          if (isLargeText(context)) ...[
            confirm,
            const SizedBox(height: 8),
            cancel,
          ] else
            Row(
              children: [
                Expanded(child: cancel),
                const SizedBox(width: 8),
                Expanded(child: confirm),
              ],
            ),
        ],
      ),
    );
  }
}
