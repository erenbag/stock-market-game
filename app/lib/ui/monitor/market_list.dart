import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../domain/chart_series.dart';
import '../../domain/money.dart';
import '../../market_controller.dart';
import '../stock/stock_screen.dart';
import '../widgets/change_label.dart';
import '../widgets/empty_state.dart';
import '../widgets/sparkline.dart';
import 'instrument_row.dart';

/// Live list of every company, in `universe.json` order. Rebuilds when the
/// controller changes (new data) and on each [ticker] step (10 s).
class MarketList extends StatelessWidget {
  const MarketList({super.key, required this.ticker});

  final Listenable ticker;

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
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
            final row = InstrumentRow(
              id: company.id,
              name: company.name,
              caption: company.id,
              value: price == null ? null : formatKurus(price, locale),
              bp: bp,
              chart: Sparkline(closes: closes, color: changeColor(bp)),
              onOpen: () => Navigator.pushNamed(context, StockScreen.routeName,
                  arguments: company.id),
            );
            // Stale rows keep their last prices, dimmed.
            return stale ? Opacity(opacity: 0.7, child: row) : row;
          },
        );
      },
    );
  }
}
