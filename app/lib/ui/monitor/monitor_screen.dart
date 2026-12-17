import 'package:material_ui/material_ui.dart';

import '../../config/game_config.g.dart';
import '../../domain/money.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';

/// Duration of the office -> monitor transition (NFR-01: <= 0.5 s overall).
const Duration kMonitorTransition = Duration(milliseconds: 250);

/// Route that fades the monitor in; popping it (button or Android back)
/// returns to the office.
Route<void> monitorRoute() => PageRouteBuilder<void>(
      transitionDuration: kMonitorTransition,
      reverseTransitionDuration: kMonitorTransition,
      pageBuilder: (context, animation, secondary) => const MonitorScreen(),
      transitionsBuilder: (context, animation, secondary, child) =>
          FadeTransition(opacity: animation, child: child),
    );

class MonitorScreen extends StatelessWidget {
  const MonitorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Container(
                color: AppColors.surface,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      child: Text(l10n.monitorBack,
                          style: const TextStyle(color: AppColors.accent)),
                    ),
                    const Spacer(),
                    Text(l10n.monitorCash, style: AppText.caption),
                    const SizedBox(width: 8),
                    Text(formatKurus(GameConfig.startingCash, locale),
                        style: AppText.cash),
                    const SizedBox(width: 8),
                  ],
                ),
              ),
              Container(
                color: AppColors.surface,
                child: TabBar(
                  indicatorColor: AppColors.accent,
                  labelColor: AppColors.accent,
                  unselectedLabelColor: AppColors.textMuted,
                  dividerColor: AppColors.surface2,
                  tabs: [
                    Tab(text: l10n.monitorTabMarket),
                    Tab(text: l10n.monitorTabNews),
                    Tab(text: l10n.monitorTabPortfolio),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _CenteredText(l10n.marketPlaceholder),
                    _CenteredText(l10n.newsComingSoon),
                    const _PortfolioTab(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CenteredText extends StatelessWidget {
  const _CenteredText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Center(child: Text(text, style: AppText.body));
}

class _PortfolioTab extends StatelessWidget {
  const _PortfolioTab();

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
                Text(formatKurus(GameConfig.startingCash, locale),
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
