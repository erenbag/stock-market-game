import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../account_controller.dart';
import '../../app_scope.dart';
import '../../data/schema.dart';
import '../../domain/account.dart';
import '../../domain/fund_order_preview.dart';
import '../../domain/lesson.dart';
import '../../domain/market_playback.dart';
import '../../domain/money.dart';
import '../../domain/trade_math.dart';
import '../../l10n/app_localizations.dart';
import '../../market_controller.dart';
import '../education/lesson_popup.dart';
import '../theme.dart';
import '../widgets/local_time.dart';
import 'order_sheet.dart';
import 'sheet_frame.dart';
import 'sheet_widgets.dart';
import 'trade_texts.dart';

const _unit = 1000000; // micro-units
const _quickAmountsTl = [100, 1000, 10000];

/// Opens the buy or sell order sheet of [fund]: a buy takes an amount, a sale
/// units. [ticker] is that of the screen below.
Future<void> showFundOrderSheet(
  BuildContext context, {
  required Fund fund,
  required TradeSide side,
  required Listenable ticker,
}) {
  final units = AppScope.accountOf(context).account?.availableUnits(fund.id);
  final locale = Localizations.localeOf(context).toLanguageTag();
  final initialText = switch (side) {
    TradeSide.buy => '${_quickAmountsTl.first}',
    TradeSide.sell =>
      formatUnits(min(units ?? _unit, _unit), locale, grouped: false),
  };
  return showAppSheet(
      context,
      (_) => _FundOrderSheet(
            fund: fund,
            side: side,
            ticker: ticker,
            initialText: initialText,
            // The order may end after the player has left the screen.
            onPlaced: () {
              if (context.mounted) {
                unawaited(
                    maybeShowLesson(context, LessonTrigger.fundOrderPlaced));
              }
            },
          ));
}

/// The order as it would be placed now; made anew in every build.
class _Quote {
  _Quote({
    required MarketController market,
    required AccountController controller,
    required this.account,
    required this.fundId,
    required TradeSide side,
    required String text,
    required String locale,
  }) : nowMs = market.nowMs() {
    nav = market.playback?.navAt(fundId, nowMs);
    block = controller.tradeBlock(nowMs);
    final isBuy = side == TradeSide.buy;
    int? value;
    var tooLarge = false;
    try {
      value = parseDecimal(text, locale, decimals: isBuy ? 2 : 6);
    } on TradeOverflow {
      tooLarge = true;
    }
    isMalformed = value == null && !tooLarge && text.trim().isNotEmpty;
    preview = isBuy
        ? FundOrderPreview.buy(
            account: account, amountKurus: value, navE4: nav)
        : FundOrderPreview.sell(
            account: account, fundId: fundId, units: value, navE4: nav);
    error = tooLarge ? TradeError.overflow : preview.error;
  }

  final int nowMs;
  final AccountState? account;
  final String fundId;
  late final int? nav;
  late final TradeBlock? block;
  late final FundOrderPreview preview;

  /// Something was typed that is not a number, or has too many decimals.
  late final bool isMalformed;
  late final TradeError? error;

  bool get canSubmit => block == null && error == null && account != null;

  bool get hasNav => (nav ?? 0) > 0;

  /// Micro-units that no other sale has taken.
  int get availableUnits => account?.availableUnits(fundId) ?? 0;

  /// All units that could be sold are together worth 0 kurus.
  bool get isWorthless =>
      hasNav &&
      availableUnits > 0 &&
      fundGrossKurus(availableUnits, nav!) == 0;
}

class _FundOrderSheet extends StatefulWidget {
  const _FundOrderSheet({
    required this.fund,
    required this.side,
    required this.ticker,
    required this.initialText,
    required this.onPlaced,
  });

  final Fund fund;
  final TradeSide side;
  final Listenable ticker;
  final String initialText;
  final VoidCallback onPlaced;

  @override
  State<_FundOrderSheet> createState() => _FundOrderSheetState();
}

class _FundOrderSheetState extends State<_FundOrderSheet> with OrderSheet {
  late final _text = TextEditingController(text: widget.initialText);

  @override
  Listenable get ticker => widget.ticker;

  bool get _isBuy => widget.side == TradeSide.buy;

  String get _locale => Localizations.localeOf(context).toLanguageTag();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _setText(String text) {
    setFieldText(_text, text);
    inputChanged();
  }

  void _setAmount(int kurus) => _setText(kurus % 100 == 0
      ? '${kurus ~/ 100}'
      : formatKurus(kurus, _locale, grouped: false));

  _Quote _quote(MarketController market, AccountController controller) =>
      _Quote(
        market: market,
        controller: controller,
        account: shownAccount(controller),
        fundId: widget.fund.id,
        side: widget.side,
        text: _text.text,
        locale: _locale,
      );

  @override
  bool couldSubmit(MarketController market, AccountController controller) =>
      _quote(market, controller).canSubmit;

  Future<void> _submit(_Quote quote) {
    final preview = quote.preview;
    final l10n = AppLocalizations.of(context)!;
    final locale = _locale;
    final dayTime = localDayTime(context);
    final onPlaced = widget.onPlaced;
    return submitOrder(
      send: (account) => _isBuy
          ? account.buyFund(
              clientOrderId: orderId,
              fundId: widget.fund.id,
              amountKurus: preview.grossKurus!)
          : account.sellFund(
              clientOrderId: orderId,
              fundId: widget.fund.id,
              units: preview.units!),
      doneText: (result) => result is OrderQueued
          ? _queuedText(l10n, locale, dayTime, result.order)
          : null,
      refusalText: (error) => _errorText(l10n, locale, error, quote),
      onDone: (_) => onPlaced(),
    );
  }

  String _errorText(AppLocalizations l10n, String locale, TradeError error,
          _Quote quote) =>
      switch (error) {
        TradeError.insufficientQty =>
          l10n.fundErrorUnits(formatUnits(quote.availableUnits, locale)),
        TradeError.amountTooSmall when !_isBuy && quote.isWorthless =>
          l10n.fundErrorAllTooSmall(formatUnits(quote.availableUnits, locale)),
        TradeError.amountTooSmall when !_isBuy => l10n.fundErrorSaleTooSmall,
        _ => tradeErrorText(l10n, error),
      };

  String? _reason(AppLocalizations l10n, String locale, _Quote quote) {
    if (quote.block == null && !quote.hasNav) {
      return l10n.fundErrorNoPrice(_nextNavTime(quote));
    }
    if (quote.block == null && quote.isMalformed) {
      return _isBuy
          ? l10n.fundAmountFormat(formatKurus(100050, locale, grouped: false))
          : l10n.fundUnitsFormat(formatUnits(12345678, locale));
    }
    return closedOrRefusedText(l10n, quote.block, quote.error ?? refusal,
        (error) => _errorText(l10n, locale, error, quote));
  }

  String _nextNavTime(_Quote quote) =>
      localDayTime(context)(MarketPlayback.nextNavMs(quote.nowMs));

  @override
  Widget build(BuildContext context) {
    final market = AppScope.of(context);
    final controller = AppScope.accountOf(context);
    return ListenableBuilder(
      listenable: widget.ticker,
      builder: (context, _) => _sheet(context, _quote(market, controller)),
    );
  }

  Widget _sheet(BuildContext context, _Quote quote) {
    final l10n = AppLocalizations.of(context)!;
    final locale = _locale;
    String money(int? kurus) =>
        kurus == null ? '—' : l10n.moneyTl(formatKurus(kurus, locale));

    final _Quote(:account, :nav, :block, :preview) = quote;
    final fundId = widget.fund.id;
    final held = account?.position(fundId)?.qty ?? 0;
    final available = quote.availableUnits;
    final reserved = account?.reservedKurus ?? 0;
    final largeText = isLargeText(context);
    final units = preview.units;
    final reason = _reason(l10n, locale, quote);

    return SheetFrame(
      title: _isBuy
          ? l10n.tradeBuyTitle(widget.fund.name)
          : l10n.tradeSellTitle(widget.fund.name),
      input: [
        Text(
          l10n.fundPriceHeld(
              nav == null ? '—' : l10n.moneyTl(formatNav(nav, locale)),
              account == null ? '—' : formatUnits(held, locale)),
          style: AppText.caption,
        ),
        const SizedBox(height: 12),
        ExcludeSemantics(
            child: Text(_isBuy ? l10n.tradeGross : l10n.fundUnits,
                style: AppText.caption)),
        const SizedBox(height: 4),
        SheetNumberField(
          label: _isBuy ? l10n.tradeGross : l10n.fundUnits,
          controller: _text,
          enabled: !busy,
          onChanged: inputChanged,
          decimal: true,
          prefix: _isBuy ? l10n.moneyTl('') : null,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
            LengthLimitingTextInputFormatter(20),
          ],
        ),
        const SizedBox(height: 8),
        _isBuy
            ? _quickAmounts(l10n, locale, account, largeText)
            : _sellAll(l10n, locale, available),
        const SizedBox(height: 12),
      ],
      notices: [
        if (block == null && preview.roundedToAll && units != null)
          SheetNote(l10n.fundRoundedToAll(formatUnits(units, locale))),
        if (reason != null) ReasonBox(reason, key: reasonKey, block: block),
      ],
      details: [
        if (block == null) ...[
          if (!_isBuy) ...[
            if (available != held)
              AmountRow(
                  l10n.fundUnitsAvailable, formatUnits(available, locale)),
            AmountRow(l10n.fundApproxGross, money(preview.grossKurus)),
          ],
          AmountRow(l10n.tradeCommission, money(preview.commissionKurus)),
        ],
        AmountRow(_isBuy ? l10n.fundCashToReserve : l10n.fundApproxProceeds,
            money(preview.totalKurus),
            strong: true),
        if (block == null) ...[
          if (_isBuy)
            AmountRow(l10n.fundApproxUnits,
                units == null ? '—' : formatUnitsShort(units, locale)),
          if (reserved > 0) AmountRow(l10n.tradeReserved, money(reserved)),
          if (quote.hasNav) ...[
            const SizedBox(height: 8),
            Text(l10n.fundNextPrice(_nextNavTime(quote)),
                style: AppText.caption),
          ],
        ],
      ],
      button: FilledButton(
        key: const ValueKey('fund-confirm'),
        onPressed: !busy && quote.canSubmit ? () => _submit(quote) : null,
        style: tradeButtonStyle(widget.side),
        child: Text(_isBuy ? l10n.fundBuyOrder : l10n.fundSellOrder,
            style: tradeButtonText, textAlign: TextAlign.center),
      ),
    );
  }

  Widget _quickAmounts(AppLocalizations l10n, String locale,
      AccountState? account, bool largeText) {
    final most =
        account == null ? 0 : maxFundAmountKurus(account.availableKurus);
    Widget button(Widget label, VoidCallback? onPressed) => FilledButton(
          onPressed: busy ? null : onPressed,
          style: fillButtonStyle(padding: 4),
          child: label,
        );
    final buttons = [
      for (final tl in _quickAmountsTl)
        button(Text(l10n.moneyTl(formatQty(tl, locale))),
            () => _setAmount(tl * 100)),
      button(
          Text(l10n.tradeMax,
              semanticsLabel: l10n
                  .fundMaxSemantics(l10n.moneyTl(formatKurus(most, locale)))),
          most > 0 ? () => _setAmount(most) : null),
    ];
    // Two by two when four would not fit.
    final perRow = largeText ? 2 : 4;
    return Column(
      children: [
        for (var i = 0; i < buttons.length; i += perRow) ...[
          if (i > 0) const SizedBox(height: 8),
          Row(
            children: [
              for (var k = i; k < i + perRow; k++) ...[
                if (k > i) const SizedBox(width: 8),
                Expanded(child: buttons[k]),
              ],
            ],
          ),
        ],
      ],
    );
  }

  /// The text it puts into the field is exact, so the order is for all units.
  Widget _sellAll(AppLocalizations l10n, String locale, int available) =>
      FilledButton(
        onPressed: !busy && available > 0
            ? () => _setText(formatUnits(available, locale, grouped: false))
            : null,
        style: fillButtonStyle(),
        child: Text(l10n.fundSellAll,
            semanticsLabel:
                l10n.fundSellAllSemantics(formatUnits(available, locale))),
      );
}

/// The order as the ledger has it. One that was sent twice because its first
/// result was lost may have been filled in the meantime.
String _queuedText(AppLocalizations l10n, String locale,
    String Function(int ms) dayTime, FundOrder order) {
  if (order.status != FundOrderStatus.pending) {
    return order.status == FundOrderStatus.filled
        ? l10n.fundOrderFilled
        : l10n.errorAlreadyClosed;
  }
  final time = dayTime(MarketPlayback.nextNavMs(order.createdMs));
  return switch (order.side) {
    TradeSide.buy => l10n.fundBuyQueued(
        l10n.moneyTl(formatKurus(order.amountKurus ?? 0, locale)), time),
    TradeSide.sell =>
      l10n.fundSellQueued(formatUnits(order.qty ?? 0, locale), time),
  };
}
