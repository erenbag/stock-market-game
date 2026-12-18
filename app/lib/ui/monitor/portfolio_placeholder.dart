import 'package:material_ui/material_ui.dart';

import '../../config/game_config.g.dart';
import '../../domain/money.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';

/// Empty portfolio until Phase 5 brings real holdings.
class PortfolioPlaceholder extends StatelessWidget {
  const PortfolioPlaceholder({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.portfolioTotalValue, style: AppText.caption),
                const SizedBox(height: 4),
                Text(l10n.moneyTl(formatKurus(GameConfig.startingCashKurus, locale)),
                    style: AppText.title),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(l10n.portfolioEmpty, style: AppText.body),
      ],
    );
  }
}
