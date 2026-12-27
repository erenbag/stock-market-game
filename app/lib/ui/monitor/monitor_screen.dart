import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../domain/money.dart';
import '../../domain/ticker.dart';
import '../../l10n/app_localizations.dart';
import '../../market_controller.dart';
import '../news/news_feed_notifier.dart';
import '../news/news_tab.dart';
import '../theme.dart';
import '../tour/first_tour.dart';
import '../widgets/change_label.dart';
import '../widgets/stale_banner.dart';
import 'market_tab.dart';
import 'portfolio_tab.dart';

/// Duration of the office -> monitor transition (NFR-01: <= 0.5 s overall).
const Duration kMonitorTransition = Duration(milliseconds: 250);

/// Route that fades the monitor in; popping it (button or Android back)
/// returns to the office. It opens on the market, or on the [portfolio].
Route<void> monitorRoute({bool portfolio = false}) => PageRouteBuilder<void>(
      settings: const RouteSettings(name: MonitorScreen.routeName),
      transitionDuration: kMonitorTransition,
      reverseTransitionDuration: kMonitorTransition,
      pageBuilder: (context, animation, secondary) =>
          MonitorScreen(portfolio: portfolio),
      transitionsBuilder: (context, animation, secondary, child) =>
          FadeTransition(opacity: animation, child: child),
    );

class MonitorScreen extends StatefulWidget {
  const MonitorScreen({super.key, this.portfolio = false});

  static const routeName = '/monitor';

  final bool portfolio;

  @override
  State<MonitorScreen> createState() => _MonitorScreenState();
}

class _MonitorScreenState extends State<MonitorScreen> {
  /// One 10 s ticker for the whole monitor; it exists only while the monitor
  /// is shown.
  Ticker? _ticker;

  /// For the news tab and the dot on its label.
  NewsFeedNotifier? _news;
  static const _newsTab = 1;
  static const _portfolioTab = 2;

  /// What the market tab lists; kept while another tab is open.
  MarketSection _marketSection = MarketSection.stocks;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final market = AppScope.of(context);
    final ticker = _ticker ??= Ticker(nowMs: market.nowMs)..start();
    _news ??= NewsFeedNotifier(market: market, ticker: ticker);
  }

  @override
  void dispose() {
    _news?.dispose();
    _ticker?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return DefaultTabController(
      length: 3,
      initialIndex: widget.portfolio ? _portfolioTab : 0,
      child: Scaffold(
        // The keyboard belongs to a sheet above. Making room for it here too
        // leaves the header and the tabs too little with large text.
        resizeToAvoidBottomInset: false,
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
                    Expanded(child: _Summary(ticker: _ticker!)),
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
                  labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                  tabs: [
                    // Large text shrinks instead of being cut.
                    for (final label in [
                      Text(l10n.monitorTabMarket),
                      NewsTabLabel(feed: _news!, index: _newsTab),
                      Text(l10n.monitorTabPortfolio),
                    ])
                      Tab(
                        child:
                            FittedBox(fit: BoxFit.scaleDown, child: label),
                      ),
                  ],
                ),
              ),
              const TourTabs(child: TourCard(TourStep.market)),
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
                      section: _marketSection,
                      onSection: (section) =>
                          setState(() => _marketSection = section),
                    ),
                    NewsTab(feed: _news!, index: _newsTab),
                    PortfolioTab(ticker: _ticker!),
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

/// The return since the start above the balance, cash reserved for fund orders
/// included; dashes for what is not known. On its own so that a tick or a trade
/// rebuilds only this.
class _Summary extends StatelessWidget {
  const _Summary({required this.ticker});

  final Listenable ticker;

  @override
  Widget build(BuildContext context) {
    final market = AppScope.of(context);
    final controller = AppScope.accountOf(context);
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    return ListenableBuilder(
      listenable: ticker,
      builder: (context, _) {
        final cash = controller.account?.cashKurus;
        final cashText =
            cash == null ? '—' : l10n.moneyTl(formatKurus(cash, locale));
        final bp = currentPortfolio(market, controller)?.returnBp;
        return Semantics(
          container: true,
          excludeSemantics: true,
          label: l10n.monitorSummarySemantics(
              changeSemantics(l10n, bp, locale), cashText),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(l10n.monitorCaption(changeText(bp, locale)),
                    style: AppText.caption, textAlign: TextAlign.end),
                Text(cashText, style: AppText.cash),
              ],
            ),
          ),
        );
      },
    );
  }
}
