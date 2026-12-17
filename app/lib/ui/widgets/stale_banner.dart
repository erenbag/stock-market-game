import 'package:material_ui/material_ui.dart';

import '../../domain/time_format.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';

/// Warning strip shown under the monitor header while the data has run out.
/// [lastUpdateMs] is the end of the data the user sees.
class StaleBanner extends StatelessWidget {
  const StaleBanner({super.key, required this.lastUpdateMs});

  final int lastUpdateMs;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      width: double.infinity,
      color: AppColors.warning,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Text(
        l10n.staleBanner(formatClockIstanbul(lastUpdateMs)),
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: AppColors.onWarning,
        ),
      ),
    );
  }
}
