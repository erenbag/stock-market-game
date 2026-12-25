import 'package:material_ui/material_ui.dart';

import '../../domain/level_rules.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';
import 'level_names.dart';

/// The tools that are locked at level [above] and open at [level], under
/// [title]; nothing if there are none.
class ToolList extends StatelessWidget {
  const ToolList(this.title,
      {super.key, required this.above, required this.level});

  final String title;
  final int above;
  final int level;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tools = [
      for (final f in Feature.values)
        if (requiredLevel(f) > above && requiredLevel(f) <= level) f,
    ];
    if (tools.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(title,
              style: AppText.body.copyWith(fontWeight: FontWeight.w700)),
        ),
        const SizedBox(height: 8),
        for (final tool in tools)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                const Icon(Icons.check, size: 20, color: AppColors.up),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(featureName(l10n, tool), style: AppText.body)),
              ],
            ),
          ),
      ],
    );
  }
}
