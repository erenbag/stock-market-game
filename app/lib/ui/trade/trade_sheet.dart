import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../account_controller.dart';
import '../../app_scope.dart';
import '../../config/game_config.g.dart';
import '../../data/ledger/ledger_store.dart' show newClientOrderId;
import '../../data/schema.dart';
import '../../domain/account.dart';
import '../../domain/market_playback.dart';
import '../../domain/money.dart';
import '../../domain/portfolio_view.dart';
import '../../domain/trade_math.dart';
import '../../domain/trade_preview.dart';
import '../../l10n/app_localizations.dart';
import '../../market_controller.dart';
import '../theme.dart';
import 'sheet_frame.dart';
import 'trade_texts.dart';

/// Opens the buy or sell sheet of [company]. [ticker] is that of the screen
/// below, so that both show the price of the same tick.
Future<void> showTradeSheet(
  BuildContext context, {
  required Company company,
  required TradeSide side,
  required Listenable ticker,
}) =>
    showAppSheet(context,
        (_) => _TradeSheet(company: company, side: side, ticker: ticker));

/// The order as it would go through at [nowMs]; made anew in every build.
class _Quote {
  _Quote({
    required MarketController market,
    required AccountController controller,
    required this.account,
    required Company company,
    required TradeSide side,
    required int? qty,
  }) {
    final nowMs = market.nowMs();
    final playback = market.playback;
    final account = this.account;
    price = playback?.priceAt(company.id, nowMs);
    block = controller.tradeBlock(nowMs);
    preview = StockTradePreview.of(
      account: account,
      side: side,
      companyId: company.id,
      qty: qty,
      priceKurus: price,
    );
    shareBp = side == TradeSide.buy &&
            account != null &&
            playback != null &&
            qty != null &&
            preview.error == null
        ? _shareAfterBuyBp(account, playback, nowMs, company.id, qty)
        : null;
  }

  final AccountState? account;
  late final int? price;
  late final TradeBlock? block;
  late final StockTradePreview preview;

  /// Share of the stock in the portfolio after a buy that can go through.
  late final int? shareBp;

  bool get canSubmit =>
      block == null && preview.error == null && account != null;

  bool get isConcentrated =>
      (shareBp ?? 0) > GameConfig.concentrationWarnBp;

  /// Why the order cannot go through, or else why the last try did not.
  String? reason(AppLocalizations l10n, [TradeError? refusal]) {
    if (block case final block?) return tradeBlockText(l10n, block);
    final error = preview.error ?? refusal;
    return error == null ? null : tradeErrorText(l10n, error);
  }

  static int _shareAfterBuyBp(AccountState account, MarketPlayback playback,
      int nowMs, String companyId, int qty) {
    final prices = <String, int>{};
    final navs = <String, int>{};
    void addPrice(String id) {
      final price = playback.priceAt(id, nowMs);
      if (price != null) prices[id] = price;
    }

    addPrice(companyId);
    for (final p in account.positions) {
      switch (p.kind) {
        case InstrumentKind.stock:
          addPrice(p.instrumentId);
        case InstrumentKind.fund:
          final nav = playback.navAt(p.instrumentId, nowMs);
          if (nav != null) navs[p.instrumentId] = nav;
      }
    }
    return concentrationBpAfterBuy(account, prices, navs, companyId, qty);
  }
}

class _TradeSheet extends StatefulWidget {
  const _TradeSheet(
      {required this.company, required this.side, required this.ticker});

  final Company company;
  final TradeSide side;
  final Listenable ticker;

  @override
  State<_TradeSheet> createState() => _TradeSheetState();
}

class _TradeSheetState extends State<_TradeSheet> {
  /// One sheet is one order: whatever is tried again or changed after a
  /// refusal, the ledger writes at most one trade with this id.
  final String _orderId = newClientOrderId(Random.secure());

  final _qtyText = TextEditingController(text: '1');

  /// From the tap on the button until the order has ended or was called off.
  bool _busy = false;

  /// The account when the order was sent, null while none is running. The sheet
  /// shows it: the order itself changes the account, and the sheet would judge
  /// it a second time.
  AccountState? _accountBefore;

  /// Why the last try was refused, until the next one or another quantity, or
  /// until a tick at which the reason has passed.
  TradeError? _refusal;

  bool get _isBuy => widget.side == TradeSide.buy;

  /// Null while the field is empty. Its length limit keeps this in range.
  int? get _qty => int.tryParse(_qtyText.text);

  @override
  void initState() {
    super.initState();
    widget.ticker.addListener(_dropPassedRefusal);
  }

  @override
  void dispose() {
    widget.ticker.removeListener(_dropPassedRefusal);
    _qtyText.dispose();
    super.dispose();
  }

  void _setQty(int qty) {
    final text = '$qty';
    _qtyText.value = TextEditingValue(
        text: text, selection: TextSelection.collapsed(offset: text.length));
    _qtyChanged();
  }

  void _qtyChanged() => setState(() => _refusal = null);

  _Quote _quote(MarketController market, AccountController controller) =>
      _Quote(
        market: market,
        controller: controller,
        account: _accountBefore ?? controller.account,
        company: widget.company,
        side: widget.side,
        qty: _qty,
      );

  /// These refusals are about a moment. They go once the order could go through
  /// again; the others stay until the player does something.
  void _dropPassedRefusal() {
    final passes = switch (_refusal) {
      TradeError.noPrice ||
      TradeError.eventsPending ||
      TradeError.clockBehind =>
        true,
      _ => false,
    };
    if (passes &&
        _quote(AppScope.of(context), AppScope.accountOf(context)).canSubmit) {
      setState(() => _refusal = null);
    }
  }

  /// The most that can be bought or sold; null while that is unknown.
  int? _maxQty(AccountState? account, int? price) {
    if (account == null) return null;
    if (!_isBuy) return account.position(widget.company.id)?.qty ?? 0;
    if (price == null || price <= 0) return null;
    return maxBuyQty(account.availableKurus, price);
  }

  Future<void> _submit(int qty, {required bool ask}) async {
    if (_busy) return;
    // The sheet may be gone when the order ends; these are not.
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context);
    final account = AppScope.accountOf(context);
    setState(() {
      _busy = true;
      _refusal = null;
    });

    if (ask) {
      final goOn = await showDialog<bool>(
        context: context,
        builder: (_) => _ConcentrationDialog(
            company: widget.company, qty: qty, ticker: widget.ticker),
      );
      if (!mounted) return;
      if (goOn != true) {
        setState(() => _busy = false);
        return;
      }
    }

    setState(() => _accountBefore = account.account);
    final result = await account.tradeStock(
      clientOrderId: _orderId,
      companyId: widget.company.id,
      side: widget.side,
      qty: qty,
    );
    // Not when the player has just dismissed the sheet and it slides away: a
    // pop would then close the screen below.
    final isOpen = mounted && (route?.isCurrent ?? false);
    if (result is OrderRejected) {
      if (mounted) {
        setState(() {
          _busy = false;
          _accountBefore = null;
          _refusal = result.error;
        });
      }
      if (!isOpen) {
        _showMessage(messenger, Icons.info_outline, AppColors.text,
            l10n.tradeNotDone(tradeErrorText(l10n, result.error)));
      }
    } else if (result is OrderDone) {
      if (isOpen) navigator.pop();
      _showMessage(messenger, Icons.check, AppColors.up,
          _doneText(l10n, locale, result.trade));
    }
  }

  @override
  Widget build(BuildContext context) {
    final market = AppScope.of(context);
    final controller = AppScope.accountOf(context);
    return ListenableBuilder(
      listenable: widget.ticker,
      builder: (context, _) => _sheet(context, market, controller),
    );
  }

  Widget _sheet(BuildContext context, MarketController market,
      AccountController controller) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    String money(int? kurus) =>
        kurus == null ? '—' : l10n.moneyTl(formatKurus(kurus, locale));

    final quote = _quote(market, controller);
    final _Quote(:account, :price, :block, :preview, :shareBp) = quote;
    final qty = _qty;
    final held = account == null
        ? null
        : account.position(widget.company.id)?.qty ?? 0;
    final reserved = account?.reservedKurus ?? 0;
    final reason = quote.reason(l10n, _refusal);

    // The reason stays in sight, unless the text is so large that it would fill
    // the space above the keyboard together with the button.
    return SheetFrame(
      title: _isBuy
          ? l10n.tradeBuyTitle(widget.company.name)
          : l10n.tradeSellTitle(widget.company.name),
      body: [
        Text(
          l10n.tradePriceHeld(
              money(price), held == null ? '—' : formatQty(held, locale)),
          style: AppText.caption,
        ),
        const SizedBox(height: 12),
        ExcludeSemantics(
            child: Text(l10n.tradeQty, style: AppText.caption)),
        const SizedBox(height: 4),
        _qtyRow(l10n, locale, _maxQty(account, price)),
        const SizedBox(height: 12),
        if (reason != null && _largeText(context)) _Reason(reason),
        if (block == null) ...[
          _AmountRow(l10n.tradeGross, money(preview.grossKurus)),
          _AmountRow(
              l10n.tradeCommission, money(preview.commissionKurus)),
        ],
        _AmountRow(_isBuy ? l10n.tradeTotal : l10n.tradeProceeds,
            money(preview.totalKurus),
            strong: true),
        if (block == null) ...[
          if (reserved > 0)
            _AmountRow(l10n.tradeReserved, money(reserved)),
          _AmountRow(
              reserved > 0
                  ? l10n.tradeAvailableAfter
                  : l10n.tradeCashAfter,
              money(preview.availableAfterKurus)),
          if (_isBuy) ...[
            _AmountRow(l10n.tradeShare,
                shareBp == null ? '—' : formatShare(shareBp, locale)),
            const SizedBox(height: 4),
            _ShareBar(shareBp ?? 0),
          ],
        ],
      ],
      footer: [
        if (reason != null && !_largeText(context)) ...[
          _Reason(reason),
          const SizedBox(height: 12),
        ],
        FilledButton(
          key: const ValueKey('trade-confirm'),
          onPressed: !_busy && quote.canSubmit && qty != null
              ? () => _submit(qty, ask: quote.isConcentrated)
              : null,
          style: tradeButtonStyle(widget.side),
          child: Text(_isBuy ? l10n.stockBuy : l10n.stockSell,
              style: tradeButtonText,
              semanticsLabel: _isBuy
                  ? l10n.stockBuySemantics
                  : l10n.stockSellSemantics),
        ),
      ],
    );
  }

  static bool _largeText(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(10) > 13;

  Widget _qtyRow(AppLocalizations l10n, String locale, int? maxQty) {
    final qty = _qty ?? 0;
    final canAdd = !_busy && maxQty != null && qty < maxQty;
    final canTake = !_busy && qty > 1;
    final maxText = formatQty(maxQty ?? 0, locale);
    final maxButton = FilledButton(
      onPressed: !_busy && maxQty != null && maxQty > 0
          ? () => _setQty(maxQty)
          : null,
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.surface2,
        foregroundColor: AppColors.accent,
        disabledBackgroundColor: AppColors.surface2,
        disabledForegroundColor: AppColors.textMuted,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: _fieldShape,
      ),
      child: Text(
        _isBuy ? l10n.tradeMax : l10n.tradeAll,
        semanticsLabel: _isBuy
            ? l10n.tradeMaxSemantics(maxText)
            : l10n.tradeAllSemantics(maxText),
      ),
    );
    // The button would leave no room for the number.
    final largeText = _largeText(context);
    final row = Row(
      children: [
        _StepButton(
          key: const ValueKey('qty-less'),
          icon: Icons.remove,
          label: l10n.tradeQtyLess,
          holdHint: l10n.tradeQtyLessHint,
          onStep: canTake ? (step) => _setQty(max(1, qty - step)) : null,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Semantics(
            label: l10n.tradeQty,
            child: TextField(
              controller: _qtyText,
              enabled: !_busy,
              onChanged: (_) => _qtyChanged(),
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(12),
              ],
              textAlign: TextAlign.center,
              style: AppText.cash,
              decoration: const InputDecoration(
                filled: true,
                fillColor: AppColors.bg,
                constraints: BoxConstraints(minHeight: 48),
                contentPadding: EdgeInsets.symmetric(horizontal: 8),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(8)),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        _StepButton(
          key: const ValueKey('qty-more'),
          icon: Icons.add,
          label: l10n.tradeQtyMore,
          holdHint: l10n.tradeQtyMoreHint,
          onStep: canAdd ? (step) => _setQty(min(maxQty, qty + step)) : null,
        ),
        if (!largeText) ...[const SizedBox(width: 8), maxButton],
      ],
    );
    if (!largeText) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [row, const SizedBox(height: 8), maxButton],
    );
  }
}

const _fieldShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(8)));

/// The AL and SAT buttons, here and on the stock screen.
ButtonStyle tradeButtonStyle(TradeSide side) => FilledButton.styleFrom(
      backgroundColor: side == TradeSide.buy ? AppColors.up : AppColors.down,
      foregroundColor: AppColors.onWarning,
      disabledBackgroundColor: AppColors.surface2,
      disabledForegroundColor: AppColors.textMuted,
      minimumSize: const Size.fromHeight(48),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(10))),
    );

/// Their label. Not part of the button style, which would drop the font of the
/// theme.
const tradeButtonText = TextStyle(fontSize: 15, fontWeight: FontWeight.w700);

/// The trade as the ledger wrote it.
String _doneText(AppLocalizations l10n, String locale, TradeRecord trade) {
  String money(int kurus) => l10n.moneyTl(formatKurus(kurus, locale));
  final qty = formatQty(trade.qty, locale);
  final price = money(trade.priceKurus ?? 0);
  return switch (trade.side) {
    TradeSide.buy => l10n.tradeBought(
        qty, price, money(checkedSum(trade.grossKurus, trade.commissionKurus))),
    TradeSide.sell => l10n.tradeSold(
        qty, price, money(checkedSum(trade.grossKurus, -trade.commissionKurus))),
  };
}

void _showMessage(ScaffoldMessengerState messenger, IconData icon,
    Color iconColor, String text) {
  if (!messenger.mounted) return;
  messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.surface2,
      duration: const Duration(seconds: 6),
      content: Row(
        children: [
          Icon(icon, color: iconColor, size: 20),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: AppText.body)),
        ],
      ),
    ));
}

/// Label and value; the value goes below the label when both do not fit.
class _AmountRow extends StatelessWidget {
  const _AmountRow(this.label, this.value, {this.strong = false});

  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final weight = strong ? FontWeight.w700 : FontWeight.w400;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          children: [
            Text(label,
                style: AppText.body.copyWith(
                    fontWeight: weight,
                    color: strong ? AppColors.text : AppColors.textMuted)),
            Text(value, style: AppText.body.copyWith(fontWeight: weight)),
          ],
        ),
      ),
    );
  }
}

/// Picture of a share that is also written next to it.
class _ShareBar extends StatelessWidget {
  const _ShareBar(this.bp);

  final int bp;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: LinearProgressIndicator(
          value: bp / 10000,
          minHeight: 6,
          borderRadius: BorderRadius.circular(3),
          backgroundColor: AppColors.bg,
          color: bp > GameConfig.concentrationWarnBp
              ? AppColors.warning
              : AppColors.accent,
        ),
      );
}

/// Why the button is off, or why the last try was refused.
class _Reason extends StatelessWidget {
  const _Reason(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.warning,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              const Icon(Icons.warning_amber,
                  color: AppColors.onWarning, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(text,
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: AppColors.onWarning)),
              ),
            ],
          ),
        ),
      );
}

/// Changes the quantity by 1, held down by 10.
class _StepButton extends StatelessWidget {
  const _StepButton({
    super.key,
    required this.icon,
    required this.label,
    required this.holdHint,
    required this.onStep,
  });

  final IconData icon;
  final String label;
  final String holdHint;

  /// Null turns the button off.
  final void Function(int step)? onStep;

  @override
  Widget build(BuildContext context) {
    final step = onStep;
    return Semantics(
      container: true,
      button: true,
      enabled: step != null,
      label: label,
      onLongPressHint: step == null ? null : holdHint,
      child: Material(
        color: AppColors.surface2,
        shape: _fieldShape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: step == null ? null : () => step(1),
          onLongPress: step == null ? null : () => step(10),
          child: SizedBox.square(
            dimension: 48,
            child: Icon(icon,
                color: step == null ? AppColors.textMuted : AppColors.accent),
          ),
        ),
      ),
    );
  }
}

/// Asks before a buy that puts most of the portfolio into one stock. It states
/// the fact, as it is at the current price, and lets the player go on.
class _ConcentrationDialog extends StatelessWidget {
  const _ConcentrationDialog(
      {required this.company, required this.qty, required this.ticker});

  final Company company;
  final int qty;
  final Listenable ticker;

  @override
  Widget build(BuildContext context) {
    final market = AppScope.of(context);
    final controller = AppScope.accountOf(context);
    return ListenableBuilder(
      listenable: ticker,
      builder: (context, _) => _dialog(
          context,
          _Quote(
            market: market,
            controller: controller,
            account: controller.account,
            company: company,
            side: TradeSide.buy,
            qty: qty,
          )),
    );
  }

  Widget _dialog(BuildContext context, _Quote quote) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final shareBp = quote.shareBp;
    final reason = quote.reason(l10n);
    return AlertDialog(
      backgroundColor: AppColors.surface,
      scrollable: true,
      insetPadding: const EdgeInsets.all(24),
      title: Row(
        children: [
          const Icon(Icons.warning_amber, color: AppColors.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(l10n.concentrationTitle,
                style: AppText.title.copyWith(color: AppColors.warning)),
          ),
        ],
      ),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Null when the buy cannot go through; the reason is there then.
          if (shareBp != null) ...[
            Text(
                l10n.concentrationBody(formatQty(qty, locale),
                    formatShare(shareBp, locale), company.name),
                style: AppText.body),
            const SizedBox(height: 12),
            _ShareBar(shareBp),
            const SizedBox(height: 12),
          ],
          if (quote.isConcentrated) ...[
            Text(l10n.concentrationNote,
                style: AppText.body.copyWith(color: AppColors.textMuted)),
            const SizedBox(height: 16),
          ],
          if (reason != null) ...[
            _Reason(reason),
            const SizedBox(height: 16),
          ],
          Row(
            children: [
              Expanded(
                child: _button(context, l10n.concentrationCancel, false,
                    AppColors.surface2, AppColors.text),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _button(context, l10n.concentrationConfirm, true,
                    AppColors.warning, AppColors.onWarning,
                    enabled: quote.canSubmit),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _button(BuildContext context, String label, bool answer,
          Color background, Color foreground, {bool enabled = true}) =>
      FilledButton(
        onPressed: enabled ? () => Navigator.of(context).pop(answer) : null,
        style: FilledButton.styleFrom(
          backgroundColor: background,
          foregroundColor: foreground,
          disabledBackgroundColor: AppColors.surface2,
          disabledForegroundColor: AppColors.textMuted,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          shape: _fieldShape,
        ),
        child: Text(label, textAlign: TextAlign.center),
      );
}
