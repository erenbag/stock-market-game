import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../config/game_config.g.dart';
import '../../domain/money.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';
import '../trade/sheet_widgets.dart';

/// Puts a damaged ledger aside and opens a new account, after a question. Part
/// of the [ReasonBox] that says why.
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
    setState(() {
      _busy = true;
      _failed = false;
    });
    final goOn = await showDialog<bool>(
      context: context,
      barrierLabel: AppLocalizations.of(context)!.windowClose,
      builder: (_) => const _StartOverDialog(),
    );
    final failed = goOn == true && !await account.startOver();
    // Gone with the box when it worked.
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failed = failed;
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
