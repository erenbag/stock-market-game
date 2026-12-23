import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../theme.dart';
import 'sheet_widgets.dart';

/// Opens a sheet whose content is a [SheetFrame].
Future<void> showAppSheet(BuildContext context, WidgetBuilder builder) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true, // the top only; the frame keeps clear of the bottom
      backgroundColor: AppColors.surface,
      barrierLabel: AppLocalizations.of(context)!.windowClose,
      builder: builder,
    );

/// Title with a close button, a part that scrolls when space is short, [input]
/// and [details], and a [button] that always stays in sight, above the keyboard
/// and the system navigation bar.
///
/// The [notices] stay in sight above the button, unless the text is so large
/// that together they would fill the space above the keyboard: then they come
/// between [input] and [details].
class SheetFrame extends StatelessWidget {
  const SheetFrame({
    super.key,
    required this.title,
    required this.input,
    this.notices = const [],
    required this.details,
    required this.button,
  });

  final String title;
  final List<Widget> input;
  final List<Widget> notices;
  final List<Widget> details;
  final Widget button;

  @override
  Widget build(BuildContext context) {
    final noticesScroll = isLargeText(context);
    return Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        // An open keyboard covers the bar, and the padding is then 0.
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text(title, style: AppText.title),
                            ),
                          ),
                          const CloseButton(color: AppColors.textMuted),
                        ],
                      ),
                      ...input,
                      if (noticesScroll)
                        for (final notice in notices) ...[
                          notice,
                          const SizedBox(height: 8),
                        ],
                      ...details,
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!noticesScroll)
                      for (final notice in notices) ...[
                        notice,
                        const SizedBox(height: 12),
                      ],
                    button,
                  ],
                ),
              ),
            ],
          ),
        ),
      );
  }
}
