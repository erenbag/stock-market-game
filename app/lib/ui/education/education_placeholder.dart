import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../theme.dart';

/// Frame 6a: lessons are not built yet.
class EducationPlaceholder extends StatelessWidget {
  const EducationPlaceholder({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.school_outlined,
                  size: 48, color: AppColors.textMuted),
              const SizedBox(height: 16),
              Text(l10n.learnComingSoon,
                  style: AppText.title, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(l10n.learnBody,
                  style: AppText.body, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}
