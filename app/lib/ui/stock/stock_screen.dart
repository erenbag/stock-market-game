import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../data/market_snapshot.dart';
import '../../data/schema.dart';
import '../../domain/account.dart';
import '../../domain/chart_series.dart';
import '../../domain/money.dart';
import '../../domain/ticker.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';
import '../trade/trade_sheet.dart';
import '../widgets/change_label.dart';
import '../widgets/stale_banner.dart';
import '../../market_controller.dart';
import 'price_chart.dart';

/// Builds the candle series for the chart; injectable for tests.
typedef SeriesBuilder = List<Candle> Function(
    MarketSnapshot, String, ChartPeriod, int nowMs);

/// Stock detail: price, change, line chart and the buttons that open the
/// buy/sell sheet. The company id arrives as the route argument.
class StockScreen extends StatefulWidget {
  const StockScreen({
    super.key,
    required this.companyId,
    this.seriesBuilder = ChartSeries.build,
  });

  static const routeName = '/stock';

  final String companyId;
  final SeriesBuilder seriesBuilder;

  @override
  State<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends State<StockScreen> {
  Ticker? _ticker;
  ChartPeriod _period = ChartPeriod.day;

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

  String _periodLabel(AppLocalizations l10n, ChartPeriod p) => switch (p) {
        ChartPeriod.day => l10n.stockPeriodDay,
        ChartPeriod.week => l10n.stockPeriodWeek,
        ChartPeriod.month => l10n.stockPeriodMonth,
        ChartPeriod.all => l10n.stockPeriodAll,
      };

  String _sectorName(AppLocalizations l10n, Universe u, String sectorId) {
    for (final s in u.sectors) {
      if (s.id != sectorId) continue;
      return switch (s.nameKey) {
        'sector_tech' => l10n.sectorTech,
        'sector_energy' => l10n.sectorEnergy,
        'sector_food' => l10n.sectorFood,
        'sector_transport' => l10n.sectorTransport,
        'sector_health' => l10n.sectorHealth,
        _ => sectorId,
      };
    }
    return sectorId;
  }

  void _showNews(AppLocalizations l10n) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(l10n.newsComingSoon, style: AppText.body),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    return ListenableBuilder(
      listenable: Listenable.merge([AppScope.of(context), _ticker!]),
      builder: (context, _) {
        final c = AppScope.of(context);
        final snapshot = c.snapshot;
        final playback = c.playback;
        Company? company;
        for (final x in snapshot?.universe.companies ?? const <Company>[]) {
          if (x.id == widget.companyId) company = x;
        }
        if (snapshot == null || playback == null) return _loading(l10n);
        if (company == null) return _notFound(l10n);
        final now = c.nowMs();
        final price = playback.priceAt(company.id, now);
        final bp = playback.changeTodayBp(company.id, now);
        final candles = widget.seriesBuilder(snapshot, company.id, _period, now);
        final closes = [for (final k in candles) k.c];
        final end = playback.dataEndMs;
        return Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                _header(l10n),
                if (c.status == MarketStatus.stale && end != null)
                  StaleBanner(lastUpdateMs: end),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(company.name, style: AppText.title),
                        const SizedBox(height: 2),
                        Text(
                          '${company.id} · ${_sectorName(l10n, snapshot.universe, company.sectorId)}',
                          style: const TextStyle(
                              fontSize: 13, color: AppColors.textMuted),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          price == null
                              ? '—'
                              : l10n.moneyTl(formatKurus(price, locale)),
                          style: AppText.price,
                        ),
                        Row(
                          children: [
                            ChangeLabel(bp: bp),
                            const SizedBox(width: 4),
                            Text(l10n.stockToday, style: AppText.caption),
                          ],
                        ),
                        const SizedBox(height: 16),
                        PriceChart(
                          closes: closes,
                          color: changeColor(bp),
                          semanticsLabel: l10n
                              .stockChartSemantics(_periodLabel(l10n, _period)),
                        ),
                        const SizedBox(height: 12),
                        _periodSelector(l10n),
                        const SizedBox(height: 24),
                        _tradeButtons(l10n, company),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _header(AppLocalizations l10n) => Container(
        color: AppColors.surface,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          children: [
            const BackButton(),
            const Spacer(),
            OutlinedButton(
              onPressed: () => _showNews(l10n),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.accent,
                side: const BorderSide(color: AppColors.accent),
                shape: const StadiumBorder(),
              ),
              child: Text(l10n.stockNews),
            ),
            const SizedBox(width: 8),
          ],
        ),
      );

  Widget _periodSelector(AppLocalizations l10n) => Row(
        children: [
          for (final p in ChartPeriod.values)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Semantics(
                  button: true,
                  selected: p == _period,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => setState(() => _period = p),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: p == _period
                            ? AppColors.surface2
                            : AppColors.surface,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        _periodLabel(l10n, p),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight:
                              p == _period ? FontWeight.w700 : FontWeight.w400,
                          color: p == _period
                              ? AppColors.text
                              : AppColors.textMuted,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );

  /// Both open the sheet even while trading is closed: it says why. There is
  /// nothing to sell once the account is known to hold no shares.
  Widget _tradeButtons(AppLocalizations l10n, Company company) {
    final account = AppScope.accountOf(context).account;
    final canSell = account == null || account.position(company.id) != null;
    return Column(
      children: [
        Row(
          children: [
            Expanded(
                child: _tradeButton(l10n.stockBuy, l10n.stockBuySemantics,
                    company, TradeSide.buy)),
            const SizedBox(width: 12),
            Expanded(
                child: _tradeButton(l10n.stockSell, l10n.stockSellSemantics,
                    company, TradeSide.sell,
                    enabled: canSell)),
          ],
        ),
        if (!canSell) ...[
          const SizedBox(height: 8),
          Text(l10n.stockSellNone, style: AppText.caption),
        ],
      ],
    );
  }

  Widget _tradeButton(
          String label, String semantics, Company company, TradeSide side,
          {bool enabled = true}) =>
      FilledButton(
        onPressed: enabled
            ? () => showTradeSheet(context,
                company: company, side: side, ticker: _ticker!)
            : null,
        style: tradeButtonStyle(side),
        child: Text(label,
            style: tradeButtonText, semanticsLabel: semantics),
      );

  // No snapshot yet (first download running or failed): neutral body.
  Widget _loading(AppLocalizations l10n) => Scaffold(
        appBar: AppBar(
          leading: const BackButton(),
          backgroundColor: AppColors.surface,
        ),
        body: Center(child: Text(l10n.stockLoading, style: AppText.body)),
      );

  Widget _notFound(AppLocalizations l10n) => Scaffold(
        appBar: AppBar(
          leading: const BackButton(),
          backgroundColor: AppColors.surface,
        ),
        body: Center(child: Text(l10n.stockNotFound, style: AppText.title)),
      );
}
