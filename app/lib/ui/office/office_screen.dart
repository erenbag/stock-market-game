import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../theme.dart';

/// Design stage the office image and its hit area are laid out on.
const Size kOfficeStage = Size(360, 736);

/// Monitor screen area on the stage (approved design, 244x150 at x58,y336).
const Rect kMonitorHitArea = Rect.fromLTWH(58, 336, 244, 150);

class OfficeScreen extends StatelessWidget {
  const OfficeScreen({super.key, required this.onOpenMonitor});

  final VoidCallback onOpenMonitor;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Stack(
      fit: StackFit.expand,
      children: [
        FittedBox(
          fit: BoxFit.cover,
          child: SizedBox.fromSize(
            size: kOfficeStage,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Image.asset('assets/office/home_desk.png',
                      fit: BoxFit.fill),
                ),
                Positioned.fromRect(
                  rect: kMonitorHitArea,
                  child: Semantics(
                    button: true,
                    label: l10n.officeMonitorLabel,
                    excludeSemantics: true,
                    onTap: onOpenMonitor,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onOpenMonitor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        SafeArea(
          child: Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Text(l10n.officeLevelChip, style: AppText.caption),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
