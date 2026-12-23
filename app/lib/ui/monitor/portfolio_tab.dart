import 'package:material_ui/material_ui.dart';

import '../../account_controller.dart';
import '../../app_scope.dart';
import '../../domain/account.dart';
import '../../domain/money.dart';
import '../../domain/portfolio_view.dart';
import '../../l10n/app_localizations.dart';
import '../../market_controller.dart';
import '../fund/pending_order_card.dart';
import '../theme.dart';
import '../trade/sheet_widgets.dart';
import '../trade/trade_texts.dart';
import '../widgets/change_label.dart';
import '../widgets/empty_state.dart';
import 'allocation.dart';
import 'holding_card.dart';
import 'movement_row.dart';

/// The portfolio at the prices of now; null while the market or the account is
/// not there yet.
PortfolioView? currentPortfolio(
    MarketController market, AccountController controller) {
  final account = controller.account;
  final playback = market.playback;
  if (account == null || playback == null) return null;
  final (:pricesKurus, :navsE4) =
      heldQuotes(account, playback, market.nowMs());
  return PortfolioView.build(account, pricesKurus, navsE4);
}

/// What the player has, what is on order and what happened last.
///
/// Only the first part follows the [ticker]; the movements are built again when
/// the account changes.
class PortfolioTab extends StatefulWidget {
  const PortfolioTab({super.key, required this.ticker});

  final Listenable ticker;

  @override
  State<PortfolioTab> createState() => _PortfolioTabState();
}

class _PortfolioTabState extends State<PortfolioTab> {
  /// Why trading is closed, as shown above the total.
  TradeBlock? _shownBlock;

  @override
  Widget build(BuildContext context) {
    final market = AppScope.of(context);
    final controller = AppScope.accountOf(context);
    final l10n = AppLocalizations.of(context)!;
    final snapshot = market.snapshot;
    if (snapshot == null) {
      return market.status == MarketStatus.loading
          ? const LoadingState()
          : const EmptyState();
    }
    final names = {
      for (final c in snapshot.universe.companies) c.id: c.name,
      for (final f in snapshot.universe.funds) f.id: f.name,
    };
    final movements = controller.movements;
    return CustomScrollView(
      // Keeps the place while another tab is open.
      key: const PageStorageKey('portfolio-list'),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          sliver: ListenableBuilder(
            listenable: widget.ticker,
            builder: (context, _) => SliverList.list(
                children: _live(context, market, controller, names)),
          ),
        ),
        if (movements.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
            sliver: SliverToBoxAdapter(
                child: _Heading(l10n.portfolioMovements)),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          sliver: SliverList.builder(
            itemCount: movements.length,
            itemBuilder: (context, i) => MovementRow(
              key: ValueKey('movement-$i'),
              movement: movements[i],
              name: names[movements[i].instrumentId] ??
                  movements[i].instrumentId,
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _live(BuildContext context, MarketController market,
      AccountController controller, Map<String, String> names) {
    final l10n = AppLocalizations.of(context)!;
    final view = currentPortfolio(market, controller);
    final account = controller.account;
    final block = controller.tradeBlock(market.nowMs());
    final pending = account?.pendingFundOrders ?? const <FundOrder>[];
    // Every resume closes trading for a moment, until the clock is checked. The
    // list would jump if that came and went; what was shown stays instead.
    if (block != TradeBlock.loading || account == null) _shownBlock = block;
    final shownBlock = _shownBlock;
    String nameOf(String id) => names[id] ?? id;
    return [
      if (shownBlock != null) ...[
        ReasonBox(tradeBlockText(l10n, shownBlock), block: shownBlock),
        const SizedBox(height: 12),
      ],
      _TotalCard(view),
      if (view != null && view.lines.isEmpty) ...[
        const SizedBox(height: 16),
        Text(
            controller.movements.isEmpty && pending.isEmpty
                ? l10n.portfolioEmpty
                : l10n.portfolioNothingHeld,
            style: AppText.body),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: () => DefaultTabController.of(context).animateTo(0),
          style: fillButtonStyle(),
          child: Text(l10n.portfolioToMarket),
        ),
        const SizedBox(height: 4),
      ],
      if (view != null && view.lines.isNotEmpty) ...[
        _Heading(l10n.portfolioAllocation),
        Allocation(view),
        _Heading(l10n.portfolioHoldings),
        if (controller.hasDividend &&
            view.lines.any((l) => l.position.kind == InstrumentKind.stock)) ...[
          Text(l10n.portfolioDividendNote, style: AppText.caption),
          const SizedBox(height: 8),
        ],
        for (final line in view.lines) ...[
          HoldingCard(
            key: ValueKey('holding-${line.position.instrumentId}'),
            line: line,
            name: nameOf(line.position.instrumentId),
            stop: account?.activeStop(line.position.instrumentId),
            ticker: widget.ticker,
          ),
          const SizedBox(height: 8),
        ],
      ],
      if (pending.isNotEmpty) ...[
        _Heading(l10n.portfolioPending),
        for (final order in pending) ...[
          PendingOrderCard(
            key: ValueKey('fund-order-${order.id}'),
            order: order,
            fundName: nameOf(order.fundId),
            enabled: block == null,
          ),
          const SizedBox(height: 8),
        ],
      ],
    ];
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Semantics(
          header: true,
          child: Text(text,
              style: AppText.body.copyWith(
                  fontWeight: FontWeight.w500, color: AppColors.textMuted)),
        ),
      );
}

/// Total value, return and cash; dashes for what is not known.
class _TotalCard extends StatelessWidget {
  const _TotalCard(this.view);

  final PortfolioView? view;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    String money(int? kurus) =>
        kurus == null ? '—' : l10n.moneyTl(formatKurus(kurus, locale));
    final reserved = view?.reservedKurus ?? 0;
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.portfolioTotalValue, style: AppText.caption),
            const SizedBox(height: 4),
            Text(money(view?.totalKurus),
                style: AppText.title.copyWith(fontSize: 24)),
            const SizedBox(height: 4),
            Wrap(
              spacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ChangeLabel(bp: view?.returnBp),
                Text(l10n.portfolioSinceStart, style: AppText.caption),
              ],
            ),
            const SizedBox(height: 4),
            Text(l10n.portfolioCash(money(view?.cashKurus)),
                style: AppText.caption),
            if (reserved > 0)
              Text(l10n.portfolioReserved(money(reserved)),
                  style: AppText.caption),
          ],
        ),
      ),
    );
  }
}
