import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../theme.dart';
import 'sheet_widgets.dart';

/// Opens a sheet whose content is a [SheetFrame]. What [above] builds stays at
/// the top of the screen as long as the sheet is open; the sheet begins below.
Future<void> showAppSheet(BuildContext context, WidgetBuilder builder,
        {String? routeName, WidgetBuilder? above}) =>
    showModalBottomSheet<void>(
      context: context,
      routeSettings: RouteSettings(name: routeName),
      isScrollControlled: true,
      useSafeArea: true, // the top only; the frame keeps clear of the bottom
      backgroundColor: above == null ? AppColors.surface : Colors.transparent,
      elevation: above == null ? null : 0,
      barrierLabel: AppLocalizations.of(context)!.windowClose,
      builder: above == null
          ? builder
          : (context) => _SheetBelow(above: above, sheet: builder),
    );

/// Fills the screen, so it has to do itself what a tap beside a sheet does.
class _SheetBelow extends StatelessWidget {
  const _SheetBelow({required this.above, required this.sheet});

  final WidgetBuilder above;
  final WidgetBuilder sheet;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          above(context),
          Expanded(
            child: Stack(
              alignment: Alignment.bottomCenter,
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                ),
                Material(
                  color: AppColors.surface,
                  clipBehavior: Clip.antiAlias,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(28)),
                  child: sheet(context),
                ),
              ],
            ),
          ),
        ],
      );
}

/// Title with a close button, a part that scrolls when space is short, [input]
/// and [details], and a [button] that always stays in sight, above the keyboard
/// and the system navigation bar.
///
/// The [notices] stay in sight above the button, unless the text is so large
/// that together they would fill the space above the keyboard: then they come
/// between [input] and [details], and a new [ReasonBox] is scrolled into sight.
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
                          if (notice is ReasonBox)
                            _ScrolledIntoSight(
                                key: ValueKey((notice.key, notice.text)),
                                child: notice)
                          else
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

/// Scrolls just far enough to show [child] whole when it appears. Another key
/// makes it appear again.
class _ScrolledIntoSight extends StatefulWidget {
  const _ScrolledIntoSight({required super.key, required this.child});

  final Widget child;

  @override
  State<_ScrolledIntoSight> createState() => _ScrolledIntoSightState();
}

class _ScrolledIntoSightState extends State<_ScrolledIntoSight> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // The second changes nothing unless the child is too tall for the space:
      // then its beginning is what shows.
      for (final policy in [
        ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ]) {
        Scrollable.ensureVisible(context, alignmentPolicy: policy);
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
