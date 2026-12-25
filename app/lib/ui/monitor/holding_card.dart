import 'package:material_ui/material_ui.dart';

import '../../domain/account.dart';
import '../../domain/level_rules.dart';
import '../../domain/money.dart';
import '../../domain/portfolio_view.dart';
import '../../l10n/app_localizations.dart';
import '../fund/fund_screen.dart';
import '../level/level_names.dart';
import '../level/level_sheet.dart';
import '../level/lock_note.dart';
import '../stock/stock_screen.dart';
import '../theme.dart';
import '../trade/stop_sheet.dart';
import '../widgets/change_label.dart';

/// One holding. Tapping it opens the stock or the fund; a stock also has a
/// button for its stop-loss.
class HoldingCard extends StatelessWidget {
  const HoldingCard({
    super.key,
    required this.line,
    required this.name,
    required this.stop,
    required this.stopLocked,
    required this.ticker,
  });

  final PortfolioLine line;
  final String name;

  /// The active stop-loss of the stock.
  final StopOrder? stop;

  /// No new stop-loss can be placed yet; an active one works as ever.
  final bool stopLocked;
  final Listenable ticker;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    String money(int kurus) => l10n.moneyTl(formatKurus(kurus, locale));

    final Position(:instrumentId, :kind, :qty) = line.position;
    final isStock = kind == InstrumentKind.stock;
    final profit = line.profitKurus;
    final share = switch (line.shareBp) {
      final bp? => formatBp(bp, locale),
      null => '—',
    };
    final value = switch (line.valueKurus) {
      final value? => money(value),
      null => '—',
    };
    final count = isStock
        ? formatQty(qty, locale)
        : formatUnitsShort(qty, locale);
    final cost = l10n.moneyTl(isStock
        ? formatKurus(line.averageCost, locale)
        : formatNav(line.averageCost, locale));
    final profitWords = _profitWords(l10n, locale);
    void open() => Navigator.pushNamed(
        context, isStock ? StockScreen.routeName : FundScreen.routeName,
        arguments: instrumentId);

    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            onTap: open,
            excludeSemantics: true,
            label: isStock
                ? l10n.portfolioStockSemantics(
                    name, count, cost, value, profitWords, share)
                : l10n.portfolioFundSemantics(
                    name, count, cost, value, profitWords, share),
            child: InkWell(
              onTap: open,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Pair(Text(name, style: AppText.rowTitle),
                        Text(value, style: AppText.rowTitle)),
                    const SizedBox(height: 2),
                    _Pair(
                      Text(
                          isStock
                              ? l10n.portfolioStockQty(count, cost)
                              : l10n.portfolioFundQty(count, cost),
                          style: AppText.caption),
                      // A dash above already says that the price is unknown.
                      profit == null
                          ? null
                          : Text(_profitText(l10n, locale, profit),
                              style: AppText.caption.copyWith(
                                  fontWeight: FontWeight.w500,
                                  color: changeColor(profit))),
                    ),
                    const SizedBox(height: 2),
                    Text(l10n.portfolioShare(share), style: AppText.caption),
                  ],
                ),
              ),
            ),
          ),
          if (isStock) _stopButton(context, l10n, locale),
        ],
      ),
    );
  }

  Widget _stopButton(
      BuildContext context, AppLocalizations l10n, String locale) {
    final stop = this.stop;
    if (stop == null && stopLocked) return _lockedStop(context, l10n);
    final price = l10n.moneyTl(formatKurus(stop?.triggerPriceKurus ?? 0, locale));
    final qty = formatQty(stop?.qty ?? 0, locale);
    return TextButton(
      key: ValueKey('stop-${line.position.instrumentId}'),
      onPressed: () => showStopSheet(context,
          companyId: line.position.instrumentId, name: name, ticker: ticker),
      style: TextButton.styleFrom(
        foregroundColor: AppColors.accent,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.centerLeft,
      ),
      child: Text(
        stop == null ? l10n.stopPlace : l10n.stopActive(price, qty),
        semanticsLabel: stop == null
            ? '${l10n.stopPlace}, $name'
            : l10n.stopActiveSemantics(price, qty, name),
      ),
    );
  }

  Widget _lockedStop(BuildContext context, AppLocalizations l10n) {
    final tool = featureName(l10n, Feature.stopLoss);
    final until = lockUntil(l10n, Feature.stopLoss);
    return TextButton(
      key: ValueKey('stop-${line.position.instrumentId}'),
      onPressed: () => showLevelSheet(context),
      style: TextButton.styleFrom(
        foregroundColor: AppColors.textMuted,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 12),
      ),
      child: Row(
        children: [
          const Icon(Icons.lock_outline, size: 18),
          const SizedBox(width: 8),
          Expanded(
              child: Text('$tool · $until',
                  semanticsLabel: '$tool, $until, $name')),
        ],
      ),
    );
  }

  /// The arrow is that of the amount: a profit of one kurus can be 0.00 %.
  String _profitText(AppLocalizations l10n, String locale, int profit) {
    final arrow = switch (profit) { > 0 => '▲ ', < 0 => '▼ ', _ => '' };
    return '$arrow${l10n.moneyTl(formatKurus(profit.abs(), locale))} · '
        '${_percent(locale)}';
  }

  String _profitWords(AppLocalizations l10n, String locale) {
    final profit = line.profitKurus;
    if (profit == null) return l10n.profitUnknown;
    if (profit == 0) return l10n.profitNone;
    final amount = l10n.moneyTl(formatKurus(profit.abs(), locale));
    return profit > 0
        ? l10n.profitUp(amount, _percent(locale))
        : l10n.profitDown(amount, _percent(locale));
  }

  String _percent(String locale) => switch (line.profitBp) {
        final bp? => formatBp(bp, locale),
        null => '—',
      };
}

/// Two texts at both ends, below each other when they do not fit.
class _Pair extends StatelessWidget {
  const _Pair(this.start, [this.end]);

  final Widget start;
  final Widget? end;

  @override
  Widget build(BuildContext context) => Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        children: [start, ?end],
      );
}
