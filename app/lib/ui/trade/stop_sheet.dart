import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../account_controller.dart';
import '../../app_scope.dart';
import '../../domain/account.dart';
import '../../domain/catch_up_result.dart';
import '../../domain/level_rules.dart';
import '../../domain/money.dart';
import '../../domain/trade_math.dart';
import '../../domain/trade_preview.dart';
import '../../l10n/app_localizations.dart';
import '../../market_controller.dart';
import '../level/lock_note.dart';
import '../theme.dart';
import 'order_sheet.dart';
import 'sheet_frame.dart';
import 'sheet_widgets.dart';
import 'trade_texts.dart';

/// One step of the price buttons.
const _stepKurus = 10;

/// Opens the stop-loss sheet of a stock: the active order with a button to
/// cancel it or, without one, the form for a new order. [ticker] is that of the
/// screen below.
Future<void> showStopSheet(
  BuildContext context, {
  required String companyId,
  required String name,
  required Listenable ticker,
}) {
  final market = AppScope.of(context);
  final account = AppScope.accountOf(context).account;
  final stop = account?.activeStop(companyId);
  if (stop != null) {
    return showAppSheet(
        context, (_) => _ActiveStopSheet(stop: stop, name: name, ticker: ticker));
  }
  final locale = Localizations.localeOf(context).toLanguageTag();
  final price = market.playback?.priceAt(companyId, market.nowMs());
  final held = account?.position(companyId)?.qty;
  return showAppSheet(
      context,
      (_) => _NewStopSheet(
            companyId: companyId,
            name: name,
            ticker: ticker,
            initialPrice: price == null || price <= 0
                ? ''
                : formatKurus(_firstTrigger(price), locale, grouped: false),
            initialQty: '${held ?? ''}',
          ));
}

/// 10 % below [price], rounded down to a step: only a number to start from.
int _firstTrigger(int price) =>
    max(1, price * 9 ~/ (10 * _stepKurus) * _stepKurus);

/// Distance of [triggerKurus] from the price; a dash unless it is below it.
Widget _distance(AppLocalizations l10n, String locale, int? triggerKurus,
    int? priceKurus) {
  final bp = triggerKurus == null || priceKurus == null
      ? null
      : changeBp(triggerKurus, priceKurus);
  final isBelow = bp != null && triggerKurus! < priceKurus!;
  return AmountRow(
    l10n.stopDistance,
    isBelow ? '▼ ${formatBp(bp, locale)}' : '—',
    valueSemantics: isBelow ? l10n.changeDown(formatBp(bp, locale)) : null,
  );
}

/// What a stop-loss for [qty] shares does.
List<Widget> _notes(AppLocalizations l10n, String locale, int? qty) => [
      const SizedBox(height: 8),
      Text(l10n.stopNotePrice, style: AppText.caption),
      const SizedBox(height: 4),
      Text(l10n.stopNoteNews, style: AppText.caption),
      const SizedBox(height: 4),
      Text(l10n.stopNoteClosed, style: AppText.caption),
      if (qty != null && qty > 0) ...[
        const SizedBox(height: 4),
        Text(l10n.stopNoteQty(formatQty(qty, locale)), style: AppText.caption),
      ],
    ];

String _priceHeld(AppLocalizations l10n, String locale, int? price, int? held) =>
    l10n.tradePriceHeld(
        price == null ? '—' : l10n.moneyTl(formatKurus(price, locale)),
        held == null ? '—' : formatQty(held, locale));

bool _hasFired(AccountController account, int orderId) =>
    account.appliedEvents.any((e) => e is StopSold && e.order.id == orderId);

// --------------------------------------------------------------------- new

/// The order as it would be placed now; made anew in every build.
class _Quote {
  _Quote({
    required MarketController market,
    required AccountController controller,
    required this.account,
    required String companyId,
    required String orderId,
    required String priceText,
    required this.qty,
    required String locale,
  }) {
    final nowMs = market.nowMs();
    price = market.playback?.priceAt(companyId, nowMs);
    block = controller.tradeBlock(nowMs);
    int? value;
    var tooLarge = false;
    try {
      value = parseDecimal(priceText, locale, decimals: 2);
    } on TradeOverflow {
      tooLarge = true;
    }
    trigger = value;
    isMalformed = value == null && !tooLarge && priceText.trim().isNotEmpty;
    final account = this.account;
    // An order of this very sheet, whose result was lost: sending it again
    // returns it.
    final isSent = account?.activeStop(companyId)?.clientOrderId == orderId;
    error = tooLarge
        ? TradeError.overflow
        : account == null || isSent
            ? null
            : stopOrderError(
                account: account,
                companyId: companyId,
                qty: qty,
                triggerKurus: value,
                priceKurus: price,
              );
  }

  final AccountState? account;
  final int? qty;
  late final int? price;
  late final int? trigger;
  late final TradeBlock? block;

  /// Something was typed as the price that is not one.
  late final bool isMalformed;
  late final TradeError? error;

  bool get canSubmit =>
      block == null &&
      error == null &&
      account != null &&
      trigger != null &&
      qty != null;
}

class _NewStopSheet extends StatefulWidget {
  const _NewStopSheet({
    required this.companyId,
    required this.name,
    required this.ticker,
    required this.initialPrice,
    required this.initialQty,
  });

  final String companyId;
  final String name;
  final Listenable ticker;
  final String initialPrice;
  final String initialQty;

  @override
  State<_NewStopSheet> createState() => _NewStopSheetState();
}

class _NewStopSheetState extends State<_NewStopSheet> with OrderSheet {
  late final _priceText = TextEditingController(text: widget.initialPrice);
  late final _qtyText = TextEditingController(text: widget.initialQty);

  @override
  Listenable get ticker => widget.ticker;

  String get _locale => Localizations.localeOf(context).toLanguageTag();

  @override
  void dispose() {
    _priceText.dispose();
    _qtyText.dispose();
    super.dispose();
  }

  void _setPrice(int kurus) {
    setFieldText(_priceText, formatKurus(kurus, _locale, grouped: false));
    inputChanged();
  }

  void _setQty(int qty) {
    setFieldText(_qtyText, '$qty');
    inputChanged();
  }

  _Quote _quote(MarketController market, AccountController controller) =>
      _Quote(
        market: market,
        controller: controller,
        account: shownAccount(controller),
        companyId: widget.companyId,
        orderId: orderId,
        priceText: _priceText.text,
        qty: int.tryParse(_qtyText.text),
        locale: _locale,
      );

  @override
  bool couldSubmit(MarketController market, AccountController controller) =>
      _quote(market, controller).canSubmit;

  Future<void> _submit(int qty, int triggerKurus) {
    final l10n = AppLocalizations.of(context)!;
    final locale = _locale;
    return submitOrder(
      send: (account) => account.placeStop(
        clientOrderId: orderId,
        companyId: widget.companyId,
        qty: qty,
        triggerKurus: triggerKurus,
      ),
      doneText: (result) => result is StopPlaced
          ? _placedText(l10n, locale, result.order)
          : null,
      refusalText: (error) => tradeErrorText(l10n, error),
    );
  }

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
    final _Quote(:account, :price, :trigger, :qty, :block) = quote;
    final held = account == null
        ? null
        : account.position(widget.companyId)?.qty ?? 0;
    final reason = block == null && quote.isMalformed
        ? l10n.stopPriceFormat(formatKurus(4050, locale))
        : closedOrRefusedText(l10n, block, quote.error ?? refusal,
            (error) => tradeErrorText(l10n, error));
    return SheetFrame(
      title: l10n.stopTitle(widget.name),
      input: [
        Text(_priceHeld(l10n, locale, price, held), style: AppText.caption),
        const SizedBox(height: 12),
        ExcludeSemantics(
            child: Text(l10n.stopTrigger, style: AppText.caption)),
        const SizedBox(height: 4),
        _priceRow(l10n, locale, trigger, price),
        const SizedBox(height: 12),
        ExcludeSemantics(child: Text(l10n.tradeQty, style: AppText.caption)),
        const SizedBox(height: 4),
        QuantityRow(
          controller: _qtyText,
          maxQty: held,
          enabled: !busy,
          onSet: _setQty,
          onTyped: inputChanged,
          fillLabel: l10n.tradeAll,
          fillSemantics: l10n.tradeAllSemantics,
        ),
        const SizedBox(height: 12),
      ],
      notices: [
        if (reason != null) ReasonBox(reason, key: reasonKey, block: block),
      ],
      details: [
        _distance(l10n, locale, trigger, price),
        ..._notes(l10n, locale, qty),
      ],
      button: _stopButton(
        const ValueKey('stop-confirm'),
        l10n.stopPlace,
        !busy && quote.canSubmit ? () => _submit(qty!, trigger!) : null,
      ),
    );
  }

  Widget _priceRow(
      AppLocalizations l10n, String locale, int? trigger, int? price) {
    // The highest level that is still below the price.
    final highest = (price ?? 0) - 1;
    final canTake = !busy && trigger != null && trigger > 1;
    final canAdd = !busy && trigger != null && trigger < highest;
    final tenSteps = l10n.moneyTl(formatKurus(10 * _stepKurus, locale));
    return Row(
      children: [
        StepButton(
          key: const ValueKey('price-less'),
          icon: Icons.remove,
          label: l10n.stopPriceLess,
          holdHint: l10n.stopPriceLessHint(tenSteps),
          onStep: canTake
              ? (step) => _setPrice(max(1, trigger - step * _stepKurus))
              : null,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: SheetNumberField(
            label: l10n.stopTrigger,
            controller: _priceText,
            enabled: !busy,
            onChanged: inputChanged,
            decimal: true,
            prefix: l10n.moneyTl(''),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
              LengthLimitingTextInputFormatter(20),
            ],
          ),
        ),
        const SizedBox(width: 8),
        StepButton(
          key: const ValueKey('price-more'),
          icon: Icons.add,
          label: l10n.stopPriceMore,
          holdHint: l10n.stopPriceMoreHint(tenSteps),
          onStep: canAdd
              ? (step) => _setPrice(min(highest, trigger + step * _stepKurus))
              : null,
        ),
      ],
    );
  }
}

/// The order as the ledger has it. One that was sent twice because its first
/// result was lost may have fired in the meantime.
String _placedText(AppLocalizations l10n, String locale, StopOrder order) =>
    switch (order.status) {
      StopOrderStatus.active => l10n.stopPlaced(
          l10n.moneyTl(formatKurus(order.triggerPriceKurus, locale)),
          formatQty(order.qty, locale)),
      StopOrderStatus.triggered => l10n.stopFired,
      StopOrderStatus.cancelled ||
      StopOrderStatus.voided =>
        l10n.errorAlreadyClosed,
    };

// ------------------------------------------------------------------ active

class _ActiveStopSheet extends StatefulWidget {
  const _ActiveStopSheet(
      {required this.stop, required this.name, required this.ticker});

  final StopOrder stop;
  final String name;
  final Listenable ticker;

  @override
  State<_ActiveStopSheet> createState() => _ActiveStopSheetState();
}

class _ActiveStopSheetState extends State<_ActiveStopSheet> with OrderSheet {
  @override
  Listenable get ticker => widget.ticker;

  bool _isActive(AccountController controller) =>
      shownAccount(controller)
          ?.activeStops
          .any((s) => s.id == widget.stop.id) ??
      false;

  @override
  bool couldSubmit(MarketController market, AccountController controller) =>
      controller.tradeBlock(market.nowMs()) == null && _isActive(controller);

  String _errorText(
          AppLocalizations l10n, AccountController account, TradeError error) =>
      error == TradeError.alreadyClosed && _hasFired(account, widget.stop.id)
          ? l10n.stopFired
          : tradeErrorText(l10n, error);

  Future<void> _submit() {
    final l10n = AppLocalizations.of(context)!;
    final controller = AppScope.accountOf(context);
    return submitOrder(
      send: (account) => account.cancelStop(widget.stop.id),
      doneText: (_) => l10n.stopCancelled,
      refusalText: (error) => _errorText(l10n, controller, error),
    );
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
    final nowMs = market.nowMs();
    final StopOrder(:instrumentId, :qty, :triggerPriceKurus) = widget.stop;
    final price = market.playback?.priceAt(instrumentId, nowMs);
    final block = controller.tradeBlock(nowMs);
    final account = shownAccount(controller);
    final isActive = _isActive(controller);
    final error = isActive ? refusal : TradeError.alreadyClosed;
    final reason = closedOrRefusedText(l10n, block, error,
        (error) => _errorText(l10n, controller, error));
    return SheetFrame(
      title: l10n.stopTitle(widget.name),
      input: [
        Text(
            _priceHeld(
                l10n,
                locale,
                price,
                account == null
                    ? null
                    : account.position(instrumentId)?.qty ?? 0),
            style: AppText.caption),
        const SizedBox(height: 12),
      ],
      notices: [
        if (reason != null) ReasonBox(reason, key: reasonKey, block: block),
      ],
      details: [
        AmountRow(l10n.stopTriggerPrice,
            l10n.moneyTl(formatKurus(triggerPriceKurus, locale)),
            strong: true),
        AmountRow(l10n.tradeQty, formatQty(qty, locale)),
        if (isActive) ...[
          _distance(l10n, locale, triggerPriceKurus, price),
          ..._notes(l10n, locale, qty),
          const SizedBox(height: 4),
          Text(
              isLocked(controller.progress, Feature.stopLoss)
                  ? l10n.stopReplaceLocked('${requiredLevel(Feature.stopLoss)}')
                  : l10n.stopReplaceNote,
              style: AppText.caption),
        ],
      ],
      button: _stopButton(
        const ValueKey('stop-cancel'),
        l10n.stopCancel,
        !busy && couldSubmit(market, controller) ? _submit : null,
      ),
    );
  }
}

Widget _stopButton(Key key, String label, VoidCallback? onPressed) =>
    FilledButton(
      key: key,
      onPressed: onPressed,
      style: orderButtonStyle(AppColors.accent),
      child: Text(label, style: tradeButtonText, textAlign: TextAlign.center),
    );
