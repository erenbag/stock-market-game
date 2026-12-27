import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../account_controller.dart';
import '../../app_scope.dart';
import '../../domain/account.dart';
import '../../domain/money.dart';
import '../../l10n/app_localizations.dart';
import '../ledger/damaged_note.dart';
import '../theme.dart';

/// Whether the text is so large that a sheet has to stack what is otherwise
/// side by side.
bool isLargeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(10) > 13;

const sheetFieldShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(8)));

/// The AL and SAT buttons, on the screens and in the sheets.
ButtonStyle tradeButtonStyle(TradeSide side) =>
    orderButtonStyle(side == TradeSide.buy ? AppColors.up : AppColors.down);

/// The button that sends an order.
ButtonStyle orderButtonStyle(Color background) => FilledButton.styleFrom(
      backgroundColor: background,
      foregroundColor: AppColors.onWarning,
      disabledBackgroundColor: AppColors.surface2,
      disabledForegroundColor: AppColors.textMuted,
      minimumSize: const Size.fromHeight(48),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(10))),
    );

/// Their label. Not part of the button style, which would drop the font of the
/// theme.
const tradeButtonText = TextStyle(fontSize: 15, fontWeight: FontWeight.w700);

/// Fills the quantity or amount field with a value.
ButtonStyle fillButtonStyle({double padding = 12}) => FilledButton.styleFrom(
      backgroundColor: AppColors.surface2,
      foregroundColor: AppColors.accent,
      disabledBackgroundColor: AppColors.surface2,
      disabledForegroundColor: AppColors.textMuted,
      minimumSize: const Size(48, 48),
      padding: EdgeInsets.symmetric(horizontal: padding),
      shape: sheetFieldShape,
    );

/// A button of a dialog.
class DialogButton extends StatelessWidget {
  const DialogButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.background = AppColors.surface2,
    this.foreground = AppColors.text,
    this.padding = 8,
  });

  final String label;
  final VoidCallback? onPressed;
  final Color background;
  final Color foreground;

  /// Left and right of the label. Two buttons in a row have little room for it;
  /// one that is as wide as its label needs more.
  final double padding;

  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: background,
          foregroundColor: foreground,
          disabledBackgroundColor: AppColors.surface2,
          disabledForegroundColor: AppColors.textMuted,
          minimumSize: const Size(48, 48),
          padding: EdgeInsets.symmetric(horizontal: padding, vertical: 8),
          shape: sheetFieldShape,
        ),
        child: Text(label, textAlign: TextAlign.center),
      );
}

/// The number field of a sheet.
class SheetNumberField extends StatelessWidget {
  const SheetNumberField({
    super.key,
    required this.label,
    required this.controller,
    required this.enabled,
    required this.onChanged,
    required this.inputFormatters,
    this.decimal = false,
    this.prefix,
  });

  /// For screen readers; the sheet shows it above the field.
  final String label;
  final TextEditingController controller;
  final bool enabled;
  final VoidCallback onChanged;
  final List<TextInputFormatter> inputFormatters;
  final bool decimal;
  final String? prefix;

  @override
  Widget build(BuildContext context) => Semantics(
        label: label,
        child: TextField(
          controller: controller,
          enabled: enabled,
          onChanged: (_) => onChanged(),
          keyboardType: decimal
              ? const TextInputType.numberWithOptions(decimal: true)
              : TextInputType.number,
          textInputAction: TextInputAction.done,
          inputFormatters: inputFormatters,
          textAlign: TextAlign.center,
          style: AppText.cash,
          decoration: InputDecoration(
            prefixText: prefix,
            prefixStyle: AppText.cash,
            filled: true,
            fillColor: AppColors.bg,
            constraints: const BoxConstraints(minHeight: 48),
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            border: const OutlineInputBorder(
              borderRadius: BorderRadius.all(Radius.circular(8)),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      );
}

/// Puts [text] into the field of [controller], the cursor behind it.
void setFieldText(TextEditingController controller, String text) =>
    controller.value = TextEditingValue(
        text: text, selection: TextSelection.collapsed(offset: text.length));

/// A message at the bottom of the screen; screen readers read it out. [button]
/// goes below the text when both do not fit: a [SnackBarAction] would overflow.
SnackBar messageBar(IconData icon, Color iconColor, String text,
        {Duration duration = const Duration(seconds: 6),
        VoidCallback? onVisible,
        Widget? button}) =>
    SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.surface2,
      duration: duration,
      onVisible: onVisible,
      content: Row(
        children: [
          Icon(icon, color: iconColor, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: button == null
                ? Text(text, style: AppText.body)
                : Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [Text(text, style: AppText.body), button],
                  ),
          ),
        ],
      ),
    );

/// The last message of an order, which took the place of any other; null when it
/// is closed.
final orderMessage = ValueNotifier<OrderMessage?>(null);

class OrderMessage {
  OrderMessage(this._messenger);

  final ScaffoldMessengerState _messenger;

  /// It is never closed when the whole app goes away with it.
  bool get isOpen => _messenger.mounted;
}

/// Tells how an order ended, on whatever screen is open by then.
void showOrderMessage(ScaffoldMessengerState messenger, IconData icon,
    Color iconColor, String text) {
  if (!messenger.mounted) return;
  messenger.clearSnackBars();
  final bar = messenger.showSnackBar(messageBar(icon, iconColor, text));
  final message = orderMessage.value = OrderMessage(messenger);
  unawaited(bar.closed.then((_) {
    if (identical(orderMessage.value, message)) orderMessage.value = null;
  }));
}

/// Label and value; the value goes below the label when both do not fit.
class AmountRow extends StatelessWidget {
  const AmountRow(this.label, this.value,
      {super.key, this.strong = false, this.valueSemantics});

  final String label;
  final String value;

  /// Read out instead of [value].
  final String? valueSemantics;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final weight = strong ? FontWeight.w700 : FontWeight.w400;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          children: [
            Text(label,
                style: AppText.body.copyWith(
                    fontWeight: weight,
                    color: strong ? AppColors.text : AppColors.textMuted)),
            Text(value,
                semanticsLabel: valueSemantics,
                style: AppText.body.copyWith(fontWeight: weight)),
          ],
        ),
      ),
    );
  }
}

/// The reason that a screen shows for [block], after it has shown [shown].
///
/// Every resume closes trading for a moment, until the clock is checked. The
/// screen would jump if that came and went, so once there is an account what
/// was shown stays instead.
TradeBlock? blockToShow(TradeBlock? block,
        {required TradeBlock? shown, required bool hasAccount}) =>
    block == TradeBlock.loading && hasAccount ? shown : block;

/// The text of a [ReasonBox].
const reasonText = TextStyle(
    fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.onWarning);

/// Why the button is off, or why the last try was refused. When it is that the
/// ledger cannot be used, [block], there is a button to try again, or to start
/// over if it is damaged.
class ReasonBox extends StatelessWidget {
  const ReasonBox(this.text, {super.key, this.block});

  final String text;

  /// Why trading is closed, if that is the reason.
  final TradeBlock? block;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.warning,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              liveRegion: true,
              child: Row(
                children: [
                  const Icon(Icons.warning_amber,
                      color: AppColors.onWarning, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(text, style: reasonText),
                  ),
                ],
              ),
            ),
            if (block == TradeBlock.storage) const _RetryButton(),
            if (block == TradeBlock.ledgerDamaged) const StartOverButton(),
          ],
        ),
      );
}

/// Opens the ledger again; off while that runs.
class _RetryButton extends StatefulWidget {
  const _RetryButton();

  @override
  State<_RetryButton> createState() => _RetryButtonState();
}

class _RetryButtonState extends State<_RetryButton> {
  bool _busy = false;

  Future<void> _retry() async {
    setState(() => _busy = true);
    await AppScope.accountOf(context).retry();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) =>
      ReasonButton(AppLocalizations.of(context)!.offlineRetry,
          onPressed: _busy ? null : _retry);
}

/// The button in a [ReasonBox].
class ReasonButton extends StatelessWidget {
  const ReasonButton(this.label, {super.key, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: AppColors.onWarning,
          disabledForegroundColor: AppColors.onWarning.withValues(alpha: 0.75),
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 28),
        ),
        child: Text(label,
            style: const TextStyle(
                fontWeight: FontWeight.w700,
                decoration: TextDecoration.underline)),
      );
}

/// What an order does beside the obvious, read out when it appears.
class SheetNote extends StatelessWidget {
  const SheetNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Text(text, style: AppText.body),
      );
}

/// Whole shares: a number field between a button for less and one for more, and
/// a button that fills in [maxQty].
class QuantityRow extends StatelessWidget {
  const QuantityRow({
    super.key,
    required this.controller,
    required this.maxQty,
    required this.enabled,
    required this.onSet,
    required this.onTyped,
    required this.fillLabel,
    required this.fillSemantics,
  });

  final TextEditingController controller;

  /// Null while it is unknown; there is then nothing to add or fill in.
  final int? maxQty;
  final bool enabled;
  final ValueChanged<int> onSet;
  final VoidCallback onTyped;
  final String fillLabel;
  final String Function(String qty) fillSemantics;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final maxQty = this.maxQty;
    final qty = int.tryParse(controller.text) ?? 0;
    final canAdd = enabled && maxQty != null && qty < maxQty;
    final canTake = enabled && qty > 1;
    final fillButton = FilledButton(
      onPressed: enabled && maxQty != null && maxQty > 0
          ? () => onSet(maxQty)
          : null,
      style: fillButtonStyle(),
      child: Text(fillLabel,
          semanticsLabel: fillSemantics(formatQty(maxQty ?? 0, locale))),
    );
    // The button would leave no room for the number.
    final largeText = isLargeText(context);
    final row = Row(
      children: [
        StepButton(
          key: const ValueKey('qty-less'),
          icon: Icons.remove,
          label: l10n.tradeQtyLess,
          holdHint: l10n.tradeQtyLessHint,
          onStep: canTake ? (step) => onSet(max(1, qty - step)) : null,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: SheetNumberField(
            label: l10n.tradeQty,
            controller: controller,
            enabled: enabled,
            onChanged: onTyped,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(12),
            ],
          ),
        ),
        const SizedBox(width: 8),
        StepButton(
          key: const ValueKey('qty-more'),
          icon: Icons.add,
          label: l10n.tradeQtyMore,
          holdHint: l10n.tradeQtyMoreHint,
          onStep: canAdd ? (step) => onSet(min(maxQty, qty + step)) : null,
        ),
        if (!largeText) ...[const SizedBox(width: 8), fillButton],
      ],
    );
    if (!largeText) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [row, const SizedBox(height: 8), fillButton],
    );
  }
}

/// Changes a value by one step, held down by 10.
class StepButton extends StatelessWidget {
  const StepButton({
    super.key,
    required this.icon,
    required this.label,
    required this.holdHint,
    required this.onStep,
  });

  final IconData icon;
  final String label;
  final String holdHint;

  /// Null turns the button off.
  final void Function(int step)? onStep;

  @override
  Widget build(BuildContext context) {
    final step = onStep;
    return Semantics(
      container: true,
      button: true,
      enabled: step != null,
      label: label,
      onLongPressHint: step == null ? null : holdHint,
      child: Material(
        color: AppColors.surface2,
        shape: sheetFieldShape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: step == null ? null : () => step(1),
          onLongPress: step == null ? null : () => step(10),
          child: SizedBox.square(
            dimension: 48,
            child: Icon(icon,
                color: step == null ? AppColors.textMuted : AppColors.accent),
          ),
        ),
      ),
    );
  }
}
