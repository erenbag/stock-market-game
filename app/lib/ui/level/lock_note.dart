import 'package:material_ui/material_ui.dart';

import '../../data/ledger/progress_store.dart';
import '../../domain/level_rules.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';
import '../trade/sheet_widgets.dart';
import 'level_names.dart';
import 'level_sheet.dart';

/// Whether [feature] is still locked. Nothing is called locked while the level
/// is unknown; the ledger refuses what it does not allow in any case.
bool isLocked(ProgressState? progress, Feature feature) =>
    progress != null && progress.level < requiredLevel(feature);

/// "2. seviyede açılır".
String lockUntil(AppLocalizations l10n, Feature feature) =>
    l10n.lockUntil('${requiredLevel(feature)}');

/// Why a tool is off, with a button that opens the level sheet.
class LockNote extends StatelessWidget {
  const LockNote(this.feature, {super.key, this.text});

  final Feature feature;

  /// Instead of the name of the tool and its level.
  final String? text;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.lock_outline, size: 20, color: AppColors.textMuted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                  text ??
                      l10n.lockNote(featureName(l10n, feature),
                          '${requiredLevel(feature)}'),
                  style: AppText.body),
            ),
          ],
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: () => showLevelSheet(context),
          style: fillButtonStyle(),
          child: Text(l10n.lockConditions, textAlign: TextAlign.center),
        ),
      ],
    );
  }
}
