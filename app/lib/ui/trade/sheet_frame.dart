import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Opens a sheet whose content is a [SheetFrame].
Future<void> showAppSheet(BuildContext context, WidgetBuilder builder) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true, // the top only; the frame keeps clear of the bottom
      backgroundColor: AppColors.surface,
      builder: builder,
    );

/// Title with a close button, a [body] that scrolls when space is short and a
/// [footer] that always stays in sight, above the keyboard and the system
/// navigation bar.
class SheetFrame extends StatelessWidget {
  const SheetFrame({
    super.key,
    required this.title,
    required this.body,
    required this.footer,
  });

  final String title;
  final List<Widget> body;
  final List<Widget> footer;

  @override
  Widget build(BuildContext context) => Padding(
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
                      ...body,
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: footer,
                ),
              ),
            ],
          ),
        ),
      );
}
