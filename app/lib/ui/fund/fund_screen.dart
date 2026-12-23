import 'package:material_ui/material_ui.dart';

import '../../account_controller.dart';
import '../../app_scope.dart';
import '../../data/schema.dart';
import '../../domain/account.dart';
import '../../domain/catch_up_result.dart';
import '../../domain/chart_series.dart';
import '../../domain/market_playback.dart';
import '../../domain/money.dart';
import '../../domain/ticker.dart';
import '../../l10n/app_localizations.dart';
import '../../market_controller.dart';
import '../stock/price_chart.dart';
import '../theme.dart';
import '../trade/fund_order_sheet.dart';
import '../trade/sheet_widgets.dart';
import '../trade/trade_texts.dart';
import '../widgets/change_label.dart';
import '../widgets/detail_parts.dart';
import '../widgets/local_time.dart';
import '../widgets/stale_banner.dart';
import 'pending_order_card.dart';

/// Fund detail: daily price, chart, the orders that wait for the next price and
/// the buttons that open the order sheet. The fund id is the route argument.
class FundScreen extends StatefulWidget {
  const FundScreen({super.key, required this.fundId});

  static const routeName = '/fund';

  final String fundId;

  @override
  State<FundScreen> createState() => _FundScreenState();
}

class _FundScreenState extends State<FundScreen> {
  /// There is one price a day, so no 24-hour chart.
  static const _periods = [
    ChartPeriod.week,
    ChartPeriod.month,
    ChartPeriod.all,
  ];

  Ticker? _ticker;
  ChartPeriod _period = ChartPeriod.month;

  /// Orders whose cancellation is running.
  final _cancelling = <int>{};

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

  Future<void> _cancel(int orderId) async {
    if (!_cancelling.add(orderId)) return;
    setState(() {});
    // The screen may be gone when the cancellation ends; these are not.
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final account = AppScope.accountOf(context);
    final result = await account.cancelFundOrder(orderId);
    if (mounted) setState(() => _cancelling.remove(orderId));
    if (result is OrderRejected) {
      showOrderMessage(messenger, Icons.info_outline, AppColors.text,
          _notCancelledText(l10n, account, orderId, result.error));
    } else {
      showOrderMessage(
          messenger, Icons.check, AppColors.up, l10n.fundCancelled);
    }
  }

  /// A closed order was filled, but for the rare one that was given up.
  String _notCancelledText(AppLocalizations l10n, AccountController account,
      int orderId, TradeError error) {
    final gaveUp = account.appliedEvents
        .any((e) => e is FundOrderVoided && e.order.id == orderId);
    return error == TradeError.alreadyClosed && !gaveUp
        ? l10n.fundAlreadyFilled
        : tradeErrorText(l10n, error);
  }

  @override
  Widget build(BuildContext context) {
    final market = AppScope.of(context);
    final controller = AppScope.accountOf(context);
    return ListenableBuilder(
      listenable: _ticker!,
      builder: (context, _) => _screen(context, market, controller),
    );
  }

  Widget _screen(BuildContext context, MarketController market,
      AccountController controller) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final snapshot = market.snapshot;
    final playback = market.playback;
    if (snapshot == null || playback == null) {
      return DetailMessage(l10n.fundLoading, style: AppText.body);
    }
    final fund =
        snapshot.universe.funds.where((f) => f.id == widget.fundId).firstOrNull;
    if (fund == null) return DetailMessage(l10n.fundNotFound);

    final now = market.nowMs();
    final nav = playback.navAt(fund.id, now);
    final bp = playback.navChangeBp(fund.id, now);
    final end = playback.dataEndMs;
    final account = controller.account;
    final pending = [
      for (final order in account?.pendingFundOrders ?? const <FundOrder>[])
        if (order.fundId == fund.id) order,
    ];
    final block = controller.tradeBlock(now);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const DetailHeader(),
            if (market.status == MarketStatus.stale && end != null)
              StaleBanner(lastUpdateMs: end),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(fund.name, style: AppText.title),
                    const SizedBox(height: 2),
                    Text(
                      '${fund.id} · ${l10n.fundRisk('${fund.risk}')}',
                      semanticsLabel:
                          '${fund.id}, ${l10n.fundRiskSemantics('${fund.risk}')}',
                      style: const TextStyle(
                          fontSize: 13, color: AppColors.textMuted),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      nav == null ? '—' : l10n.moneyTl(formatNav(nav, locale)),
                      style: AppText.price,
                    ),
                    // Below each other when the text is large.
                    Wrap(
                      spacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ChangeLabel(bp: bp),
                        Text(l10n.fundLastDay, style: AppText.caption),
                      ],
                    ),
                    const SizedBox(height: 16),
                    PriceChart(
                      closes:
                          ChartSeries.fundNavs(snapshot, fund.id, _period, now),
                      color: changeColor(bp),
                      semanticsLabel:
                          l10n.stockChartSemantics(periodLabel(l10n, _period)),
                    ),
                    const SizedBox(height: 12),
                    PeriodSelector(
                      periods: _periods,
                      selected: _period,
                      onSelected: (p) => setState(() => _period = p),
                    ),
                    const SizedBox(height: 16),
                    if (pending.isNotEmpty && block != null) ...[
                      ReasonBox(tradeBlockText(l10n, block)),
                      const SizedBox(height: 8),
                    ],
                    for (final order in pending) ...[
                      PendingOrderCard(
                        order: order,
                        onCancel:
                            block == null && !_cancelling.contains(order.id)
                                ? () => _cancel(order.id)
                                : null,
                      ),
                      const SizedBox(height: 8),
                    ],
                    const SizedBox(height: 8),
                    _tradeButtons(l10n, account, fund),
                    const SizedBox(height: 12),
                    Text(
                        l10n.fundDailyNote(
                            localClock(context, MarketPlayback.nextNavMs(now))),
                        style: AppText.caption),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Both open the sheet even while trading is closed: it says why.
  Widget _tradeButtons(
      AppLocalizations l10n, AccountState? account, Fund fund) {
    final canSell = account == null || account.availableUnits(fund.id) > 0;
    void open(TradeSide side) => showFundOrderSheet(context,
        fund: fund, side: side, ticker: _ticker!);
    return TradeButtons(
      onBuy: () => open(TradeSide.buy),
      onSell: canSell ? () => open(TradeSide.sell) : null,
      note: canSell
          ? null
          : account.position(fund.id) == null
              ? l10n.fundSellNone
              : l10n.fundSellAllPending,
    );
  }
}
