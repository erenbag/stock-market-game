import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../data/schema.dart';
import '../../domain/chart_series.dart';
import '../../domain/money.dart';
import '../../l10n/app_localizations.dart';
import '../../market_controller.dart';
import '../stock/stock_screen.dart';
import '../theme.dart';
import '../widgets/change_label.dart';
import '../widgets/empty_state.dart';
import '../widgets/sparkline.dart';

/// Live list of every company, in `universe.json` order. Rebuilds when the
/// controller changes (new data) and on each [ticker] step (10 s).
class MarketList extends StatelessWidget {
  const MarketList({super.key, required this.ticker});

  final Listenable ticker;

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final l10n = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: Listenable.merge([controller, ticker]),
      builder: (context, _) {
        final snapshot = controller.snapshot;
        final playback = controller.playback;
        if (snapshot == null || playback == null) {
          return controller.status == MarketStatus.loading
              ? const LoadingState()
              : const EmptyState();
        }
        final stale = controller.status == MarketStatus.stale;
        final now = controller.nowMs();
        final locale = Localizations.localeOf(context).toLanguageTag();
        final companies = snapshot.universe.companies;
        return ListView.builder(
          itemCount: companies.length,
          itemBuilder: (context, i) {
            final company = companies[i];
            final price = playback.priceAt(company.id, now);
            final bp = playback.changeTodayBp(company.id, now);
            final closes = [
              for (final c in ChartSeries.build(
                  snapshot, company.id, ChartPeriod.day, now))
                c.c,
            ];
            final row = _MarketRow(
              company: company,
              price: price,
              bp: bp,
              closes: closes,
              l10n: l10n,
              locale: locale,
            );
            // Stale rows keep their last prices, dimmed.
            return stale ? Opacity(opacity: 0.7, child: row) : row;
          },
        );
      },
    );
  }
}

class _MarketRow extends StatelessWidget {
  const _MarketRow({
    required this.company,
    required this.price,
    required this.bp,
    required this.closes,
    required this.l10n,
    required this.locale,
  });

  final Company company;
  final int? price;
  final int? bp;
  final List<int> closes;
  final AppLocalizations l10n;
  final String locale;

  @override
  Widget build(BuildContext context) {
    void open() => Navigator.pushNamed(
          context,
          StockScreen.routeName,
          arguments: company.id,
        );
    final priceText = price == null ? '—' : formatKurus(price!, locale);
    final priceLabel = price == null ? l10n.priceUnavailable : priceText;
    return Semantics(
      button: true,
      onTap: open,
      label: '${company.name}, $priceLabel, ${changeSemantics(l10n, bp, locale)}',
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey('row-${company.id}'),
        onTap: open,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.surface2)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(company.name,
                        style: AppText.rowTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                    Text(company.id,
                        style: AppText.caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Sparkline(closes: closes, color: changeColor(bp)),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(priceText, style: AppText.rowTitle),
                  ChangeLabel(bp: bp, excludeSemantics: true),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
