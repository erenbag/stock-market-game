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
  String officeLevelChip(String level, String name, String office) {
    return 'Level $level · $name · $office';
  }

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
  String get officeLevelUnknown => 'Level —';

  @override
  String get officeNameHome => 'Home desk';

  @override
  String get officeNameSmall => 'Small office';

  @override
  String get officeNameBig => 'Big office';

  @override
  String levelNext(String name, String office) {
    return 'Next level: $name · $office';
  }

  @override
  String get levelTarget => 'Target value';

  @override
  String levelTargetValue(String value, String target) {
    return '$value / $target';
  }

  @override
  String get levelTargetMet =>
      'OK: your total value is at the target or above.';

  @override
  String levelTargetLeft(String amount) {
    return '$amount to go.';
  }

  @override
  String get levelTargetUnknown =>
      'Your total value is not known right now: a price is missing.';

  @override
  String get levelDays => 'Days in a row';

  @override
  String levelDaysCount(String held, String days) {
    return '$held/$days days';
  }

  @override
  String levelDaysNote(String time) {
    return 'Market days that closed above the target. A day closes at $time.';
  }

  @override
  String get levelShare => 'Share of your largest stock';

  @override
  String levelShareMet(String limit) {
    return 'OK: $limit at most.';
  }

  @override
  String levelShareLimit(String limit) {
    return 'It can be $limit at most.';
  }

  @override
  String levelHeld(String days) {
    return 'OK: held for $days days.';
  }

  @override
  String get levelHeldForGood =>
      'OK: this stays met even if your portfolio falls.';

  @override
  String levelLessons(String level) {
    return 'Level $level lessons';
  }

  @override
  String get levelLessonsMet => 'OK: all lessons are done.';

  @override
  String levelLessonsLeft(String titles) {
    return 'Left: $titles';
  }

  @override
  String levelResetNote(String limit) {
    return 'If a day closes below the target or with more than $limit in one stock, the count starts again from zero.';
  }

  @override
  String get levelToLessons => 'Go to the lessons';

  @override
  String get levelHighest => 'You are at the highest level for now.';

  @override
  String get levelForGood =>
      'Your level is for good; it does not change even if your portfolio falls.';

  @override
  String get levelTools => 'Your unlocked tools';

  @override
  String get levelOk => 'OK';

  @override
  String levelUpReached(String level) {
    return 'You reached level $level';
  }

  @override
  String levelUpTitle(String name) {
    return 'Your new title: $name';
  }

  @override
  String get levelUpTools => 'Newly unlocked tools';

  @override
  String get levelUpContinue => 'Continue';

  @override
  String get toolStopLoss => 'Stop-loss';

  @override
  String get toolSectorFund => 'Sector funds';

  @override
  String get toolCandleChart => 'Candle chart';

  @override
  String get toolIndicators => 'Indicators';

  @override
  String get toolValuation => 'Value table';

  @override
  String lockUntil(String level) {
    return 'Unlocks at level $level';
  }

  @override
  String lockNote(String tool, String level) {
    return '$tool: unlocks at level $level.';
  }

  @override
  String get lockConditions => 'See what it takes';

  @override
  String lockFundBuy(String level) {
    return 'Buying sector funds unlocks at level $level.';
  }

  @override
  String lockFundBuyHeld(String level) {
    return 'Buying sector funds unlocks at level $level. You can sell the units you own.';
  }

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
  String get lessonNotSavedDamaged =>
      'The lesson could not be saved as completed: your saved account is damaged.';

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
  String get newsKindFundamental => 'Announcement';

  @override
  String get newsKindMajor => 'Big news';

  @override
  String get newsKindLongTerm => 'Long term';

  @override
  String get newsKindRumor => 'Rumour';

  @override
  String get newsKindRumorConfirmed => 'Confirmed';

  @override
  String get newsKindRumorDenied => 'Denied';

  @override
  String get newsKindSector => 'Sector';

  @override
  String get newsKindEarnings => 'Results';

  @override
  String get newsKindDividend => 'Dividend';

  @override
  String get newsKindUnknown => 'News';

  @override
  String get newsNew => 'New';

  @override
  String get newsToday => 'Today';

  @override
  String get newsYesterday => 'Yesterday';

  @override
  String newsTimeToday(String time) {
    return 'today $time';
  }

  @override
  String newsTimeYesterday(String time) {
    return 'yesterday $time';
  }

  @override
  String newsFirstRumor(String time) {
    return 'First rumour · $time';
  }

  @override
  String get newsLaterConfirmed => 'Later confirmed';

  @override
  String get newsLaterDenied => 'Later denied';

  @override
  String get newsListEnd =>
      'News older than 7 days is not shown; long-term news stays for 21 days.';

  @override
  String get newsEmptyTitle => 'No news right now';

  @override
  String get newsEmptyBody =>
      'News of companies and sectors will show up here.';

  @override
  String newsOfCompany(String company) {
    return '$company · News';
  }

  @override
  String get newsUnreadSemantics => 'News, there is unread news';

  @override
  String newsMillionsTl(String amount) {
    return 'TL $amount million';
  }

  @override
  String newsEarnings(String company, String amount) {
    return '$company published its results: weekly net profit $amount.';
  }

  @override
  String newsEarningsCompared(String company, String amount, String change) {
    return '$company published its results: weekly net profit $amount, $change on last week.';
  }

  @override
  String newsEarningsLoss(String company, String amount) {
    return '$company published its results: weekly net loss $amount.';
  }

  @override
  String newsDividend(String company, String amount, String time) {
    return '$company will pay a dividend of $amount per share. Only shares bought before $time are entitled to it.';
  }

  @override
  String newsDividendPast(String company, String amount, String time) {
    return '$company paid a dividend of $amount per share. Those who held shares before $time were entitled to it.';
  }

  @override
  String newsUnknownCompany(String company) {
    return 'There is a new item of news about $company.';
  }

  @override
  String newsUnknownSector(String sector) {
    return 'There is a new item of news about the $sector sector.';
  }

  @override
  String get newsUnknown => 'There is a new item of news on the market.';

  @override
  String newsContractWin(String company) {
    return '$company won a large order.';
  }

  @override
  String newsNewProduct(String company) {
    return '$company introduced its new product; the first days of sales are going well.';
  }

  @override
  String newsCostCut(String company) {
    return '$company announced that it has cut its costs.';
  }

  @override
  String newsExportDeal(String company) {
    return '$company signed a new sales deal abroad.';
  }

  @override
  String newsFactoryFire(String company) {
    return 'A fire broke out at a $company factory and production stopped.';
  }

  @override
  String newsLawsuitLost(String company) {
    return '$company lost a lawsuit and will pay damages.';
  }

  @override
  String newsRecall(String company) {
    return '$company recalled faulty products.';
  }

  @override
  String newsSupplierProblem(String company) {
    return '$company delayed deliveries because of a problem with its supplier.';
  }

  @override
  String newsRumorTakeover(String company) {
    return 'Word is going around: a large firm wants to buy $company.';
  }

  @override
  String newsRumorBigOrder(String company) {
    return 'It is claimed that $company is about to win a very large order.';
  }

  @override
  String newsRumorNewInvention(String company) {
    return '$company is said to have made an important invention.';
  }

  @override
  String newsRumorRecordSales(String company) {
    return '$company allegedly had record sales.';
  }

  @override
  String newsRumorCeoLeaving(String company) {
    return 'Word is going around: the chief executive of $company is stepping down.';
  }

  @override
  String newsRumorDebtTrouble(String company) {
    return 'It is claimed that $company is struggling to pay its debts.';
  }

  @override
  String newsRumorFactoryStop(String company) {
    return '$company is said to be thinking of closing one of its factories.';
  }

  @override
  String newsRumorLostClient(String company) {
    return '$company allegedly lost its largest customer.';
  }

  @override
  String newsSectorBoom(String sector) {
    return 'Demand rose in the $sector sector and companies are pleased.';
  }

  @override
  String newsSectorSupport(String sector) {
    return 'New support has arrived for the $sector sector.';
  }

  @override
  String newsSectorSlump(String sector) {
    return 'Sales slowed down in the $sector sector.';
  }

  @override
  String newsSectorRule(String sector) {
    return 'There are new rules for the $sector sector; costs will rise.';
  }

  @override
  String newsAccountingScandal(String company) {
    return 'Major irregularities came to light in the accounts of $company.';
  }

  @override
  String newsLicenseRevoked(String company) {
    return '$company lost the licence to sell its main product.';
  }

  @override
  String newsMergerOffer(String company) {
    return 'An official takeover offer was made for $company.';
  }

  @override
  String newsBreakthrough(String company) {
    return '$company officially announced an invention that will change its sector.';
  }

  @override
  String newsNewFactory(String company) {
    return '$company is building a new factory; production will rise over the coming months.';
  }

  @override
  String newsResearchProgram(String company) {
    return '$company started a long-running research programme.';
  }

  @override
  String newsStrongRival(String company) {
    return 'A strong rival to $company entered the market.';
  }

  @override
  String newsAgingProducts(String company) {
    return 'The products of $company are getting old and customers are slowly leaving.';
  }

  @override
  String newsRumorConfirmedCompany(String company) {
    return '$company confirmed the rumour.';
  }

  @override
  String newsRumorConfirmedDocuments(String company) {
    return 'Documents confirmed the rumour about $company.';
  }

  @override
  String newsRumorDeniedCompany(String company) {
    return '$company denied the rumour.';
  }

  @override
  String newsRumorDeniedSource(String company) {
    return 'The rumour about $company turned out to be unfounded.';
  }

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
  String get blockLedgerDamaged =>
      'Your saved account is damaged and cannot be opened. Freeing up space on your phone will not fix this.';

  @override
  String get startOver => 'Start over';

  @override
  String get startOverTitle => 'Start from the beginning?';

  @override
  String startOverBody(String cash) {
    return 'You start again with $cash TL. The old account is kept on your phone, but the game will not open it.';
  }

  @override
  String get startOverCancel => 'Cancel';

  @override
  String get startOverFailed =>
      'Starting over did not work. Your old account is still in place. If your phone is low on space, free some up, then try again.';

  @override
  String get startOverKept =>
      'Your saved account is fine. You can go on where you left off.';

  @override
  String get blockMarketReset =>
      'The market has started again. Trading opens when you start in the new one.';

  @override
  String get marketResetTitle => 'New market';

  @override
  String marketResetBody(String cash) {
    return 'The market has started again. You begin in the new one with $cash TL. Your title and your lessons stay.';
  }

  @override
  String get marketResetStart => 'Start';

  @override
  String get marketResetFailed =>
      'Starting in the new market did not work. Your old account is still in place. If your phone is low on space, free some up, then try again.';

  @override
  String get tourOffice => 'Tap the monitor: the market is there.';

  @override
  String get tourMarket =>
      'Pick any stock you like. This is not a recommendation.';

  @override
  String get tourStock => 'Tap BUY to buy this stock.';

  @override
  String get tourBuy =>
      '1 share is ready, change it if you like. Tap BUY to confirm.';

  @override
  String get tourDone =>
      'You bought your first share. Its value is in Portfolio.';

  @override
  String get tourSkip => 'Skip the tour';

  @override
  String get tourOk => 'OK';

  @override
  String get guestTitle => 'Your progress is on this phone';

  @override
  String get guestNote =>
      'Your progress is on this phone only. It is lost if you delete the app or change phones.';

  @override
  String get guestOk => 'Got it';

  @override
  String get awayTitle => 'While you were away';

  @override
  String awayHours(String hours) {
    return 'You were away for $hours h';
  }

  @override
  String awayDays(String days) {
    return 'You were away for $days days';
  }

  @override
  String get awaySince => 'Since your last visit';

  @override
  String get awayValue => 'Value of your portfolio';

  @override
  String awayRose(String amount) {
    return 'up by $amount';
  }

  @override
  String awayFell(String amount) {
    return 'down by $amount';
  }

  @override
  String get awayUnchanged => 'unchanged';

  @override
  String awayNewLevel(String name) {
    return 'New title: $name';
  }

  @override
  String get awayEvents => 'In your account';

  @override
  String get awayNoEvents => 'Nothing happened to your orders or dividends';

  @override
  String awayMore(String count) {
    return 'and $count more';
  }

  @override
  String get awayOldSales => 'The prices of older sales are approximate.';

  @override
  String get awayNews => 'News about your companies';

  @override
  String get awayOldNews => 'Most news older than 7 days is not listed.';

  @override
  String get awayOpenPortfolio => 'Open portfolio';

  @override
  String get awayOk => 'OK';

  @override
  String eventsMany(String count) {
    return '$count things happened in your account';
  }

  @override
  String eventStopSold(
    String qty,
    String company,
    String price,
    String amount,
  ) {
    return 'Your stop-loss sold $qty shares of $company at $price. You received $amount.';
  }

  @override
  String get eventStopVoided =>
      'Your stop-loss order was closed: you no longer held this stock.';

  @override
  String eventDividend(String company, String qty, String amount) {
    return '$company paid a dividend of $amount on $qty shares.';
  }

  @override
  String eventFundFilled(String units, String fund) {
    return 'Your fund order was filled: $units units of $fund.';
  }

  @override
  String get eventFundBuyVoided =>
      'Your fund order was not filled; the reserved money is free again.';

  @override
  String get eventFundSaleVoided =>
      'Your fund order was not filled; the reserved units are free again.';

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
  String get errorLevelLocked =>
      'This unlocks at a higher level. To level up, complete the lessons and grow your portfolio.';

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
  String get stopNoteNews =>
      'If the price drops suddenly on major news, the sale can be at a lower price.';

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
  String stopReplaceLocked(String level) {
    return 'If you cancel this order, you can set a new one only at level $level.';
  }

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
  String profileLevelValue(String level, String name) {
    return '$level · $name';
  }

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
  String get chartLine => 'Line';

  @override
  String get chartCandles => 'Candles';

  @override
  String chartLocked(String candleLevel, String indicatorLevel) {
    return 'The candle chart unlocks at level $candleLevel, indicators at level $indicatorLevel.';
  }

  @override
  String candleLegend(String span) {
    return 'Green candle up, red candle down. One candle: $span.';
  }

  @override
  String spanMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes',
      one: '1 minute',
    );
    return '$_temp0';
  }

  @override
  String spanHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours',
      one: '1 hour',
    );
    return '$_temp0';
  }

  @override
  String spanDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String spanCandles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count candles',
      one: '1 candle',
    );
    return '$_temp0';
  }

  @override
  String get indicatorsNotDaily =>
      'Indicators are not available in 1D. Choose 1W, 1M or All.';

  @override
  String indicatorAverage(String span) {
    return 'Average ($span)';
  }

  @override
  String indicatorRsi(String span) {
    return 'RSI ($span)';
  }

  @override
  String indicatorRsiSemantics(String value) {
    return 'RSI $value out of 100';
  }

  @override
  String get notCalculable => 'cannot be calculated';

  @override
  String candleChartSemantics(String period) {
    return 'Candle chart, $period';
  }

  @override
  String candleChartSummary(
    String up,
    String down,
    String flat,
    String open,
    String close,
    String high,
    String low,
  ) {
    return 'Rising candles: $up, falling: $down, unchanged: $flat. First price $open, last price $close, highest $high, lowest $low.';
  }

  @override
  String chartAverageCandles(String chart, String count) {
    return '$chart, with the $count-candle average';
  }

  @override
  String chartAverageHours(String chart, String count) {
    return '$chart, with the $count-hour average';
  }

  @override
  String chartAverageDays(String chart, String count) {
    return '$chart, with the $count-day average';
  }

  @override
  String get marketValuation => 'Value';

  @override
  String valuationLocked(String level) {
    return 'The value table unlocks at level $level';
  }

  @override
  String get valuationLockedBody =>
      'Shows the prices of the stocks next to the company\'s profit (P/E) and book value (P/B).';

  @override
  String get valuationNote =>
      '— : cannot be calculated. The price or a report is missing, the last 4 reports together are not a profit, or there is no book value.';

  @override
  String get valuationNoteSemantics =>
      'Where there is a dash, the ratio cannot be calculated: The price or a report is missing, the last 4 reports together are not a profit, or there is no book value.';

  @override
  String get valuationName => 'Name';

  @override
  String get valuationPrice => 'Price';

  @override
  String get valuationPe => 'P/E';

  @override
  String get valuationPb => 'P/B';

  @override
  String valuationAscending(String column) {
    return '$column, ascending';
  }

  @override
  String valuationDescending(String column) {
    return '$column, descending';
  }

  @override
  String valuationRowSemantics(
    String name,
    String price,
    String pe,
    String pb,
  ) {
    return '$name, price $price, P/E $pe, P/B $pb';
  }

  @override
  String valuationRowNoPriceSemantics(String name, String pe, String pb) {
    return '$name, no price, P/E $pe, P/B $pb';
  }

  @override
  String get stockLoading => 'Loading stock…';

  @override
  String get privacyTitle => 'Privacy';

  @override
  String get privacySummaryTitle => 'In short';

  @override
  String get privacySummary =>
      'The app does not collect personal data. There is no account, no advertising, no tracking and no analytics tool.';

  @override
  String get privacyRecordTitle => 'Your game';

  @override
  String get privacyRecord =>
      'Your money, stocks, orders, level and lessons are kept only on your phone. The record also has a random installation number. The app sends none of this.';

  @override
  String get privacyRecordDeleted =>
      'If you delete the app, the record is deleted too and cannot be brought back.';

  @override
  String get privacyFilesTitle => 'Market files';

  @override
  String get privacyFiles =>
      'The app downloads the price and news files from GitHub Pages. GitHub sees your IP address at every download and logs it for security. The request also has the technical name and the version of the app.';

  @override
  String get privacyFilesLog =>
      'We cannot see this log of GitHub. The web page with this text is on GitHub Pages too.';

  @override
  String get privacyCrashTitle => 'Crash data';

  @override
  String get privacyCrash =>
      'The app does not send crash data. If you have allowed it on your phone, Google Play collects data on crashes and freezes and shows it to us.';

  @override
  String get privacyTestersTitle => 'Testers';

  @override
  String get privacyTesters =>
      'If you join the closed test, your e-mail address is in the list of testers on Google Play. It is used only for the test. It is deleted when the test and the store approval are over.';

  @override
  String get privacyAgeTitle => 'Age';

  @override
  String get privacyAge =>
      'The game is for people aged 13 and over. The app does not ask for your age.';

  @override
  String get privacyNoticeTitle => 'Notice under the KVKK';

  @override
  String get privacyNotice =>
      'Under article 10 of the Turkish Personal Data Protection Law no. 6698 (KVKK):';

  @override
  String get privacyWhoTitle => 'Who?';

  @override
  String get privacyWho => 'The data controller is the developer of the game:';

  @override
  String get privacyWhoAddress => 'The address is below, under Contact.';

  @override
  String get privacyPurposeTitle => 'Purpose';

  @override
  String get privacyPurpose =>
      'The IP address is needed to deliver the files. Crash data is used to fix errors, the address of a tester to run the test.';

  @override
  String get privacyPurposeMessages =>
      'If you write to us, your address and message are used only to answer you, and are deleted when the matter is closed.';

  @override
  String get privacyTransferTitle => 'Transfer';

  @override
  String get privacyTransfer =>
      'GitHub processes the IP address, Google the address of a tester and the crash data. A message to us is kept by our e-mail service. The servers of these companies may be abroad.';

  @override
  String get privacyTransferLimits =>
      'We do not sell your data. We give it to nobody else unless the law requires it.';

  @override
  String get privacyBasisTitle => 'Method and legal basis';

  @override
  String get privacyMethod =>
      'The IP address is received automatically during a download, crash data through Google Play, an e-mail address from you.';

  @override
  String get privacyBasis =>
      'The address of a tester is based on your explicit consent (KVKK art. 5/1). The rest is based on the legitimate interest in offering and fixing the game and in answering you (KVKK art. 5/2-f).';

  @override
  String get privacyRightsTitle => 'Your rights';

  @override
  String get privacyRightsInfo =>
      'Under article 11 of the KVKK you can learn whether your data is processed, for what purpose, whether it is used for that purpose and to whom it is transferred. You can ask for information.';

  @override
  String get privacyRightsChange =>
      'You can ask for your data to be corrected or deleted, and for those who received it to be told. You can object to a result against you that comes only from automated analysis, and claim compensation for damage caused by unlawful processing.';

  @override
  String get privacyRightsHow =>
      'Write your request to the address below. We answer within 30 days at the latest. If the answer is not enough or does not come, you can complain to the Turkish Personal Data Protection Board.';

  @override
  String get privacyContactTitle => 'Contact';

  @override
  String get privacyWebTitle => 'This text on the web';

  @override
  String get privacyWeb =>
      'The same text is in the app under Profile > Privacy and, in Turkish, at this address:';

  @override
  String get privacyDateTitle => 'Date';

  @override
  String get privacyPending => 'To be filled in before the release';
}
