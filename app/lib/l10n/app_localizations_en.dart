// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTagline => 'Learn by playing a fictional stock market';

  @override
  String get officeLevelChip => 'Level 1 · Intern · Home desk';

  @override
  String get officeMonitorLabel => 'Monitor';

  @override
  String get tabOffice => 'Office';

  @override
  String get tabLearn => 'Learn';

  @override
  String get tabProfile => 'Profile';

  @override
  String get learnYourLevel => 'Your level';

  @override
  String learnLevelName(String level, String name) {
    return 'Level $level · $name';
  }

  @override
  String learnNextLevel(String name) {
    return 'Next: $name';
  }

  @override
  String get levelNameIntern => 'Intern';

  @override
  String get levelNameInvestor => 'Investor';

  @override
  String get levelNameExpert => 'Expert';

  @override
  String learnLevel(String level) {
    return 'Level $level';
  }

  @override
  String learnCount(String done, String total) {
    return '$done/$total lessons';
  }

  @override
  String learnCountUnknown(String total) {
    return '$total lessons';
  }

  @override
  String get lessonDone => 'Completed';

  @override
  String get lessonNext => 'Next lesson';

  @override
  String get lessonBroken => 'Lesson not available';

  @override
  String get lessonBrokenBody =>
      'The text of this lesson could not be read. You can read the other lessons.';

  @override
  String get lessonNotFound => 'Lesson not found';

  @override
  String get lessonExample => 'Example';

  @override
  String get lessonTask => 'Mini task';

  @override
  String get lessonTaskHint => 'Tap an answer.';

  @override
  String get lessonTaskAgain => 'You can try again.';

  @override
  String get lessonRight => 'Right.';

  @override
  String get lessonWrong => 'Wrong.';

  @override
  String lessonCompleted(String level, String count) {
    return 'Lesson completed · $count at level $level';
  }

  @override
  String get lessonRealLife => 'Remember: in real life';

  @override
  String get lessonNotSavedNoAccount =>
      'The lesson could not be saved as completed: your account is not open yet. Check your internet connection and try again.';

  @override
  String get lessonNotSavedStorage =>
      'The lesson could not be saved as completed. Free up space on your phone and try again.';

  @override
  String get lessonNotSavedOutdated =>
      'The lesson could not be saved as completed: your saved account belongs to a newer version of the app. Update the app.';

  @override
  String get lessonPopupOpen => 'Open lesson';

  @override
  String get lessonPopupLater => 'Not now';

  @override
  String get candleUp => 'rising';

  @override
  String get candleDown => 'falling';

  @override
  String get candleFlat => 'unchanged';

  @override
  String candleOpen(String price) {
    return 'Open $price';
  }

  @override
  String candleHigh(String price) {
    return 'High $price';
  }

  @override
  String candleLow(String price) {
    return 'Low $price';
  }

  @override
  String candleClose(String price) {
    return 'Close $price';
  }

  @override
  String lessonCandleSemantics(
    String direction,
    String open,
    String high,
    String low,
    String close,
  ) {
    return 'Example candle, $direction: open $open, high $high, low $low, close $close';
  }

  @override
  String lessonChartSemantics(String count) {
    return 'Example chart, $count candles.';
  }

  @override
  String lessonChartCandle(String number, String direction, String close) {
    return 'Candle $number $direction, close $close.';
  }

  @override
  String get profileTitle => 'Profile';

  @override
  String get monitorBack => '← Office';

  @override
  String moneyTl(String amount) {
    return '₺$amount';
  }

  @override
  String get monitorCash => 'Cash';

  @override
  String get monitorTabMarket => 'Market';

  @override
  String get monitorTabNews => 'News';

  @override
  String get monitorTabPortfolio => 'Portfolio';

  @override
  String get marketLoadingTitle => 'Loading the market…';

  @override
  String get marketLoadingHint =>
      'The first launch downloads about 1 MB of data.';

  @override
  String get offlineTitle => 'No internet connection';

  @override
  String get offlineBody =>
      'The market data could not be downloaded yet. Check your connection and try again.';

  @override
  String get offlineRetry => 'Try again';

  @override
  String staleBanner(String time) {
    return '⚠ Data is out of date · last update $time';
  }

  @override
  String get newsComingSoon => 'News coming soon';

  @override
  String get portfolioTotalValue => 'Total value';

  @override
  String get portfolioEmpty =>
      'You don\'t own anything yet. Pick a stock or a fund in the Market tab for your first purchase.';

  @override
  String changeUp(String percent) {
    return 'up $percent';
  }

  @override
  String changeDown(String percent) {
    return 'down $percent';
  }

  @override
  String get changeFlat => 'no change';

  @override
  String get changeUnavailable => 'change unknown';

  @override
  String get priceUnavailable => 'no price';

  @override
  String get stockNews => 'News';

  @override
  String get stockToday => 'today';

  @override
  String get stockPeriodDay => '1D';

  @override
  String get stockPeriodWeek => '1W';

  @override
  String get stockPeriodMonth => '1M';

  @override
  String get stockPeriodAll => 'All';

  @override
  String get stockBuy => 'BUY';

  @override
  String get stockSell => 'SELL';

  @override
  String get stockBuySemantics => 'Buy';

  @override
  String get stockSellSemantics => 'Sell';

  @override
  String get stockSellNone => 'You don\'t own this stock.';

  @override
  String tradeBuyTitle(String company) {
    return 'Buy $company';
  }

  @override
  String tradeSellTitle(String company) {
    return 'Sell $company';
  }

  @override
  String tradePriceHeld(String price, String qty) {
    return 'Price $price · You own $qty';
  }

  @override
  String get tradeQty => 'Quantity';

  @override
  String get tradeQtyLess => 'Decrease quantity';

  @override
  String get tradeQtyMore => 'Increase quantity';

  @override
  String get tradeQtyLessHint => 'decrease by 10';

  @override
  String get tradeQtyMoreHint => 'increase by 10';

  @override
  String get tradeMax => 'Max';

  @override
  String tradeMaxSemantics(String qty) {
    return 'Max, $qty';
  }

  @override
  String get tradeAll => 'All';

  @override
  String tradeAllSemantics(String qty) {
    return 'All, $qty';
  }

  @override
  String get tradeGross => 'Amount';

  @override
  String get tradeCommission => 'Commission (0.1%)';

  @override
  String get tradeTotal => 'Total';

  @override
  String get tradeProceeds => 'You receive';

  @override
  String get tradeCashAfter => 'Cash after the trade';

  @override
  String get tradeReserved => 'Cash set aside for fund orders';

  @override
  String get tradeAvailableAfter => 'Available cash after the trade';

  @override
  String get tradeShare => 'Share of your portfolio';

  @override
  String tradeBought(String qty, String price, String total) {
    return 'Bought $qty · price $price · total $total';
  }

  @override
  String tradeSold(String qty, String price, String total) {
    return 'Sold $qty · price $price · you received $total';
  }

  @override
  String tradeNotDone(String reason) {
    return 'The trade did not go through. $reason';
  }

  @override
  String get concentrationTitle => 'Are you sure?';

  @override
  String concentrationBody(String qty, String share, String company) {
    return 'If you buy $qty, $share of your portfolio will be in one stock: $company.';
  }

  @override
  String get concentrationNote =>
      'If this stock falls, more than half of your portfolio falls with it.';

  @override
  String get concentrationCancel => 'Cancel';

  @override
  String get concentrationConfirm => 'Buy anyway';

  @override
  String get blockLoading =>
      'The market and your account are getting ready. Wait a few seconds.';

  @override
  String get blockClockUnsynced =>
      'The correct time is not known yet. Trading opens when you connect to the internet.';

  @override
  String get blockStorage =>
      'Your saved account cannot be reached. Nothing was deleted. Free up space on your phone, then try again.';

  @override
  String get blockAppOutdated =>
      'Your saved account belongs to a newer version of the app. Update the app to trade.';

  @override
  String get blockClockBehind =>
      'The clock was corrected and is now behind your last activity. Trading opens by itself when the time catches up.';

  @override
  String get blockDataEnded =>
      'The downloaded market data has run out. Trading opens again when you connect to the internet.';

  @override
  String get blockPricesMissing =>
      'Prices are missing for a stock with a stop-loss order. Connect to the internet; trading opens when they arrive.';

  @override
  String get errorInsufficientCash =>
      'You do not have enough available cash. Choose a smaller quantity or amount.';

  @override
  String get errorInsufficientQty =>
      'You do not own that many. Choose a smaller quantity.';

  @override
  String get errorInvalidQty => 'Enter a number greater than zero.';

  @override
  String get errorAmountTooSmall =>
      'This amount is too small. Enter a larger one.';

  @override
  String get errorNoPrice =>
      'There is no price right now. Try again in a moment.';

  @override
  String get errorEventsPending =>
      'Market events are being applied to your account. Try again in a few seconds.';

  @override
  String get errorClockBehind =>
      'The clock is being corrected. Try again in a few seconds.';

  @override
  String get errorTriggerNotBelowPrice =>
      'The stop-loss price must be below the current price. Enter a lower one.';

  @override
  String get errorStopExists =>
      'This stock already has a stop-loss order. Cancel it first to place a new one.';

  @override
  String get windowClose => 'Close window';

  @override
  String get errorAlreadyClosed =>
      'This order is already closed. There is nothing you need to do.';

  @override
  String get errorOverflow => 'This number is too large. Enter a smaller one.';

  @override
  String get errorStorage =>
      'The trade could not be saved. Free up space on your phone and try again.';

  @override
  String get errorLevelLocked => 'This order type unlocks at a higher level.';

  @override
  String get marketStocks => 'Stocks';

  @override
  String get marketFunds => 'Funds';

  @override
  String fundRisk(String risk) {
    return 'Risk $risk/7';
  }

  @override
  String fundRiskSemantics(String risk) {
    return 'risk $risk out of 7';
  }

  @override
  String fundDailyNote(String time) {
    return 'Fund prices update once a day, at $time.';
  }

  @override
  String get fundLastDay => 'last day';

  @override
  String get fundLoading => 'Loading fund…';

  @override
  String get fundNotFound => 'Fund not found';

  @override
  String get fundSellNone => 'You don\'t own this fund.';

  @override
  String get fundSellAllPending =>
      'All your units are in a sell order that is waiting.';

  @override
  String fundPendingBuy(String amount) {
    return 'Waiting to buy · $amount';
  }

  @override
  String fundPendingSell(String units) {
    return 'Waiting to sell · $units units';
  }

  @override
  String fundPendingBuyNote(String time, String reserved) {
    return 'Goes through at the price of $time. $reserved is set aside.';
  }

  @override
  String fundPendingSellNote(String time) {
    return 'Goes through at the price of $time. Until then these units cannot be sold again.';
  }

  @override
  String get fundCancelOrder => 'Cancel order';

  @override
  String get fundCancelled => 'The order was cancelled.';

  @override
  String get fundAlreadyFilled =>
      'This order has already gone through and can no longer be cancelled.';

  @override
  String fundPriceHeld(String price, String units) {
    return 'Last price $price · You own $units units';
  }

  @override
  String get fundUnits => 'Units';

  @override
  String fundMaxSemantics(String amount) {
    return 'Max, $amount';
  }

  @override
  String get fundSellAll => 'Sell all';

  @override
  String fundSellAllSemantics(String units) {
    return 'Sell all, $units units';
  }

  @override
  String get fundCashToReserve => 'Cash to set aside';

  @override
  String get fundApproxUnits => 'Units (approx.)';

  @override
  String get fundUnitsAvailable => 'Units you can sell';

  @override
  String get fundApproxGross => 'Amount (approx.)';

  @override
  String get fundApproxProceeds => 'You receive (approx.)';

  @override
  String fundNextPrice(String time) {
    return 'Your order goes through at the next daily price: $time. You can cancel it until then.';
  }

  @override
  String fundRoundedToAll(String units) {
    return 'What is left would be too little to sell, so all $units units will be sold.';
  }

  @override
  String get fundBuyOrder => 'Place buy order';

  @override
  String get fundSellOrder => 'Place sell order';

  @override
  String fundBuyQueued(String amount, String time) {
    return 'Your buy order is waiting: $amount. It goes through at the price of $time.';
  }

  @override
  String fundSellQueued(String units, String time) {
    return 'Your sell order is waiting: $units units. It goes through at the price of $time.';
  }

  @override
  String get fundOrderFilled => 'Your order has gone through.';

  @override
  String fundAmountFormat(String example) {
    return 'Enter an amount like $example, with at most 2 decimals.';
  }

  @override
  String fundUnitsFormat(String example) {
    return 'Enter units like $example, with at most 6 decimals.';
  }

  @override
  String fundErrorUnits(String units) {
    return 'You can sell at most $units units. Enter fewer.';
  }

  @override
  String get fundErrorSaleTooSmall =>
      'This is too little to sell. Enter more units.';

  @override
  String fundErrorAllTooSmall(String units) {
    return 'The $units units you can sell are too few to sell at the current price.';
  }

  @override
  String fundErrorNoPrice(String time) {
    return 'This fund has no price right now. Next price: $time. You can place your order after that.';
  }

  @override
  String monitorCaption(String change) {
    return 'Portfolio $change · Cash';
  }

  @override
  String monitorSummarySemantics(String change, String cash) {
    return 'Portfolio $change since the start, cash $cash';
  }

  @override
  String get portfolioSinceStart => 'since the start';

  @override
  String portfolioCash(String amount) {
    return 'Cash $amount';
  }

  @override
  String portfolioReserved(String amount) {
    return '$amount set aside for fund orders';
  }

  @override
  String get portfolioAllocation => 'Allocation';

  @override
  String get portfolioHoldings => 'Your holdings';

  @override
  String get portfolioPending => 'Waiting fund orders';

  @override
  String get portfolioDividendNote =>
      'Dividends are added to your cash. They are not part of a stock\'s profit or loss.';

  @override
  String get portfolioMovements => 'Recent activity';

  @override
  String get portfolioNothingHeld =>
      'You don\'t own any stocks or funds right now.';

  @override
  String get portfolioToMarket => 'Go to the market';

  @override
  String portfolioStockQty(String qty, String cost) {
    return '$qty shares · avg. $cost';
  }

  @override
  String portfolioFundQty(String units, String cost) {
    return '$units units · avg. $cost';
  }

  @override
  String portfolioShare(String share) {
    return '$share of your portfolio';
  }

  @override
  String portfolioStockSemantics(
    String name,
    String qty,
    String cost,
    String value,
    String profit,
    String share,
  ) {
    return '$name, $qty shares, average cost $cost, value $value, $profit, $share of your portfolio';
  }

  @override
  String portfolioFundSemantics(
    String name,
    String units,
    String cost,
    String value,
    String profit,
    String share,
  ) {
    return '$name, $units units, average cost $cost, value $value, $profit, $share of your portfolio';
  }

  @override
  String profitUp(String amount, String percent) {
    return 'profit $amount, $percent';
  }

  @override
  String profitDown(String amount, String percent) {
    return 'loss $amount, $percent';
  }

  @override
  String get profitNone => 'no profit or loss';

  @override
  String get profitUnknown => 'profit or loss unknown';

  @override
  String get moveStockBuy => 'Stock purchase';

  @override
  String get moveStockSale => 'Stock sale';

  @override
  String get moveStopSale => 'Stop-loss sale';

  @override
  String get moveFundBuy => 'Fund purchase';

  @override
  String get moveFundSale => 'Fund sale';

  @override
  String get moveDividend => 'Dividend';

  @override
  String moveShares(String qty) {
    return '$qty shares';
  }

  @override
  String moveUnits(String units) {
    return '$units units';
  }

  @override
  String movePrice(String price) {
    return 'price $price';
  }

  @override
  String moveCashIn(String amount) {
    return '$amount added to cash';
  }

  @override
  String moveCashOut(String amount) {
    return '$amount taken from cash';
  }

  @override
  String get stopPlace => 'Set a stop-loss';

  @override
  String stopActive(String price, String qty) {
    return 'Stop-loss $price · $qty shares';
  }

  @override
  String stopActiveSemantics(String price, String qty, String name) {
    return 'Stop-loss $price, $qty shares, $name';
  }

  @override
  String stopTitle(String company) {
    return 'Stop-loss · $company';
  }

  @override
  String get stopTrigger => 'Sell when the price falls to';

  @override
  String get stopTriggerPrice => 'Stop-loss price';

  @override
  String get stopPriceLess => 'Decrease price';

  @override
  String get stopPriceMore => 'Increase price';

  @override
  String stopPriceLessHint(String amount) {
    return 'decrease by $amount';
  }

  @override
  String stopPriceMoreHint(String amount) {
    return 'increase by $amount';
  }

  @override
  String stopPriceFormat(String example) {
    return 'Enter a price like $example, with at most 2 decimals.';
  }

  @override
  String get stopDistance => 'From the current price';

  @override
  String get stopNotePrice =>
      'When the price falls to this level or below, the shares are sold at the market price of that moment. The sale price can be lower than this level.';

  @override
  String get stopNoteClosed =>
      'It also works while the app is closed: the sale is added to your account the next time you open the app.';

  @override
  String stopNoteQty(String qty) {
    return 'When the order fires, at most $qty of the shares you hold are sold. Buying more shares does not raise this number.';
  }

  @override
  String get stopReplaceNote =>
      'To change it, cancel this order and set a new one. Until you do, this stock has no stop-loss.';

  @override
  String get stopCancel => 'Cancel stop-loss';

  @override
  String stopPlaced(String price, String qty) {
    return 'Stop-loss set: $price, $qty shares.';
  }

  @override
  String get stopCancelled => 'The stop-loss was cancelled.';

  @override
  String get stopFired =>
      'The stop-loss has fired and the shares were sold. See Recent activity.';

  @override
  String get tradeCancelsStop =>
      'Selling all your shares also cancels the stop-loss order on this stock.';

  @override
  String get stockNotFound => 'Stock not found';

  @override
  String stockChartSemantics(String period) {
    return 'Price chart, $period';
  }

  @override
  String get sectorTech => 'Technology';

  @override
  String get sectorEnergy => 'Energy';

  @override
  String get sectorFood => 'Food';

  @override
  String get sectorTransport => 'Transport';

  @override
  String get sectorHealth => 'Health';

  @override
  String get profileLevelLabel => 'Level';

  @override
  String get profileLevelValue => '1 · Intern';

  @override
  String get profileLanguageLabel => 'Language';

  @override
  String get profileLanguageValue => 'English';

  @override
  String get profileDataLabel => 'Data';

  @override
  String get profileDataValue => 'Fictional market · not investment advice';

  @override
  String profileVersion(String version, String build) {
    return 'Version $version ($build)';
  }

  @override
  String get stockLoading => 'Loading stock…';
}
