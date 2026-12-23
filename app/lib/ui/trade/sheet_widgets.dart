import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/account.dart';
import '../theme.dart';

/// Whether the text is so large that a sheet has to stack what is otherwise
/// side by side.
bool isLargeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(10) > 13;

const sheetFieldShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(8)));

/// The AL and SAT buttons, on the screens and in the sheets.
ButtonStyle tradeButtonStyle(TradeSide side) => FilledButton.styleFrom(
      backgroundColor: side == TradeSide.buy ? AppColors.up : AppColors.down,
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

/// Tells how an order ended, on whatever screen is open by then.
void showOrderMessage(ScaffoldMessengerState messenger, IconData icon,
    Color iconColor, String text) {
  if (!messenger.mounted) return;
  messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.surface2,
      duration: const Duration(seconds: 6),
      content: Row(
        children: [
          Icon(icon, color: iconColor, size: 20),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: AppText.body)),
        ],
      ),
    ));
}

/// Label and value; the value goes below the label when both do not fit.
class AmountRow extends StatelessWidget {
  const AmountRow(this.label, this.value, {super.key, this.strong = false});

  final String label;
  final String value;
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
            Text(value, style: AppText.body.copyWith(fontWeight: weight)),
          ],
        ),
      ),
    );
  }
}

/// Why the button is off, or why the last try was refused.
class ReasonBox extends StatelessWidget {
  const ReasonBox(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.warning,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              const Icon(Icons.warning_amber,
                  color: AppColors.onWarning, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(text,
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: AppColors.onWarning)),
              ),
            ],
          ),
        ),
      );
}

/// Changes the quantity by 1, held down by 10.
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
