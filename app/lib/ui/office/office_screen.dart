import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../l10n/app_localizations.dart';
import '../level/level_names.dart';
import '../level/level_sheet.dart';
import '../theme.dart';
import '../tour/first_tour.dart';
import 'office_picture.dart';

/// Design stage the office image and its hit area are laid out on.
const Size kOfficeStage = Size(360, 736);

/// Monitor screen area on the stage (approved design, 244x150 at x58,y336).
const Rect kMonitorHitArea = Rect.fromLTWH(58, 336, 244, 150);

/// The office of the player's level. The monitor and the level chip are the only
/// things in it that can be tapped.
///
/// It does not wait for the level: until that is known it is the home desk.
class OfficeScreen extends StatelessWidget {
  const OfficeScreen({super.key, required this.onOpenMonitor});

  final VoidCallback onOpenMonitor;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final level = AppScope.accountOf(context).progress?.level;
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
                  child: OfficePicture(level: level ?? 1, fit: BoxFit.fill),
                ),
                Positioned.fromRect(
                  rect: kMonitorHitArea,
                  child: TourTarget(
                    TourStep.office,
                    gap: 1,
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
                ),
              ],
            ),
          ),
        ),
        SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                child: _LevelChip(level),
              ),
              const TourCard(TourStep.office),
            ],
          ),
        ),
      ],
    );
  }
}

/// Level, title and office. Opens the level sheet once the level is known.
class _LevelChip extends StatelessWidget {
  const _LevelChip(this.level);

  final int? level;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final level = this.level;
    final chip = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                level == null
                    ? l10n.officeLevelUnknown
                    : l10n.officeLevelChip('$level', levelName(l10n, level),
                        officeName(l10n, level)),
                style: AppText.caption.copyWith(color: AppColors.text),
              ),
            ),
            if (level != null) ...[
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right, size: 16, color: AppColors.text),
            ],
          ],
        ),
      ),
    );
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: level == null
          ? chip
          : Semantics(
              button: true,
              child: InkWell(
                  onTap: () => showLevelSheet(context), child: chip),
            ),
    );
  }
}
