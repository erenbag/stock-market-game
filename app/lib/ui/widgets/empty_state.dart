import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';

/// Frame 8a: no snapshot yet, the first download is running.
class LoadingState extends StatelessWidget {
  const LoadingState({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(color: AppColors.accent),
            const SizedBox(height: 16),
            Text(l10n.marketLoadingTitle,
                style: AppText.rowTitle, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(l10n.marketLoadingHint,
                style: AppText.caption, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

/// Frame 8b: no snapshot and the download failed. The retry button is
/// disabled while a refresh is running.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final controller = AppScope.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l10n.offlineTitle,
                  style: AppText.title, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(l10n.offlineBody,
                  style: AppText.body, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: AppColors.onWarning,
                ),
                onPressed: controller.refreshing
                    ? null
                    : () => controller.refreshNow(),
                child: Text(l10n.offlineRetry),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
