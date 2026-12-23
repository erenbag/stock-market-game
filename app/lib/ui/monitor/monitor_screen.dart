import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../domain/account.dart';
import '../../domain/money.dart';
import '../../domain/ticker.dart';
import '../../l10n/app_localizations.dart';
import '../../market_controller.dart';
import '../theme.dart';
import 'market_tab.dart';
import '../widgets/stale_banner.dart';
import 'news_placeholder.dart';
import 'portfolio_placeholder.dart';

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

class MonitorScreen extends StatefulWidget {
  const MonitorScreen({super.key});

  @override
  State<MonitorScreen> createState() => _MonitorScreenState();
}

class _MonitorScreenState extends State<MonitorScreen> {
  /// One 10 s ticker for the whole monitor; it exists only while the monitor
  /// is shown.
  Ticker? _ticker;

  /// What the market tab lists; kept while another tab is open.
  InstrumentKind _marketKind = InstrumentKind.stock;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ticker ??= Ticker(nowMs: AppScope.of(context).nowMs)..start();
  }

  @override
  void dispose() {
    _ticker?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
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
                    // Wraps under large text instead of overflowing.
                    const Expanded(child: _Cash()),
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
              ListenableBuilder(
                listenable: Listenable.merge([AppScope.of(context), _ticker!]),
                builder: (context, _) {
                  final c = AppScope.of(context);
                  final end = c.playback?.dataEndMs;
                  if (c.status != MarketStatus.stale || end == null) {
                    return const SizedBox.shrink();
                  }
                  return StaleBanner(lastUpdateMs: end);
                },
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    MarketTab(
                      ticker: _ticker!,
                      kind: _marketKind,
                      onKind: (kind) => setState(() => _marketKind = kind),
                    ),
                    const NewsPlaceholder(),
                    const PortfolioPlaceholder(),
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

/// The balance, cash reserved for fund orders included; a dash until the
/// account has been read. On its own so that a trade rebuilds only this.
class _Cash extends StatelessWidget {
  const _Cash();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final cash = AppScope.accountOf(context).account?.cashKurus;
    return Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        Text(l10n.monitorCash, style: AppText.caption),
        Text(cash == null ? '—' : l10n.moneyTl(formatKurus(cash, locale)),
            style: AppText.cash),
      ],
    );
  }
}
