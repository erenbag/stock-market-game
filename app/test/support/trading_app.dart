import 'dart:async';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:stockgame/account_controller.dart';
import 'package:stockgame/app_scope.dart';
import 'package:stockgame/data/ledger/ledger_database.dart';
import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/main.dart';
import 'package:stockgame/market_controller.dart';
import 'package:stockgame/ui/fund/fund_screen.dart';
import 'package:stockgame/ui/stock/stock_screen.dart';

import 'fake_market_source.dart';
import 'trading_desk.dart' show nav1, nav2, noon, ticksFrom;

/// An account that is never started: it stays without data and has no timers.
/// For tests of screens that need one but do not look at it.
AccountController idleAccount(MarketController market) {
  final account = AccountController(
      market: market,
      openLedger: () => throw StateError('the account was started'));
  addTearDown(account.dispose);
  return account;
}

/// C1 "Bulutkuşu Yazılım" and C2 "Derinsu Petrol" for [hours] from [noon]. C1
/// is at 42.10 but for the ticks in [c1], C2 at 50.00.
MarketSnapshot tradingMarket({int hours = 4, Map<int, int> c1 = const {}}) {
  final prices = List.filled(hours * 360, 4210);
  c1.forEach((tick, price) => prices[tick] = price);
  const reference = Candle(
      tMs: noon - 2 * 86400000, o: 4083, h: 4083, l: 4083, c: 4083);
  return MarketSnapshot(
    manifest: const Manifest(
        schemaVersion: 1,
        generatedAtMs: 0,
        tickSeconds: 10,
        windows: [],
        files: {}),
    universe: const Universe(
      sectors: [Sector(id: 'tech', nameKey: 'sector_tech', risk: 6)],
      companies: [
        Company(id: 'C1', name: 'Bulutkuşu Yazılım', sectorId: 'tech'),
        Company(id: 'C2', name: 'Derinsu Petrol', sectorId: 'tech'),
      ],
      funds: [],
    ),
    windows: [
      ticksFrom(noon, {'C1': prices, 'C2': List.filled(hours * 360, 5000)})
    ],
    candles1m: const Candles({}),
    candles1h: const Candles({}),
    candles1d: const Candles({
      'C1': [reference]
    }),
    news: const [],
    funds: const FundNav({
      'F1': [(noon - 54000000, 30000)]
    }),
    corporate: const Corporate(dividends: []),
  );
}

/// The seven funds from [noon] to midnight of the next day. DNGE has had NAVs of
/// 1.0228 and 1.0250; [nextDnge] is published at [nav1], 1.0600 a day later.
/// TKFN has its first NAV, or gets it at [nav1] when it [tkfnIsNew].
MarketSnapshot fundMarket({int nextDnge = 10250, bool tkfnIsNew = false}) {
  final base = tradingMarket(hours: 36);
  const nav0 = nav1 - 86400000;
  List<(int, int)> navs(int before, int now) =>
      [(nav0 - 86400000, before), (nav0, now), (nav1, 99999)];
  return MarketSnapshot(
    manifest: base.manifest,
    universe: Universe(
      sectors: base.universe.sectors,
      companies: base.universe.companies,
      funds: const [
        Fund(id: 'TKFN', name: 'Teknoloji Sektör Fonu', kind: 'sector', risk: 6, sectorId: 'tech'),
        Fund(id: 'ENFN', name: 'Enerji Sektör Fonu', kind: 'sector', risk: 6, sectorId: 'energy'),
        Fund(id: 'GDFN', name: 'Gıda Sektör Fonu', kind: 'sector', risk: 4, sectorId: 'food'),
        Fund(id: 'ULFN', name: 'Ulaşım Sektör Fonu', kind: 'sector', risk: 5, sectorId: 'transport'),
        Fund(id: 'SGFN', name: 'Sağlık Sektör Fonu', kind: 'sector', risk: 4, sectorId: 'health'),
        Fund(id: 'KMBR', name: 'Kumbara Para Piyasası Fonu', kind: 'money_market', risk: 1),
        Fund(id: 'DNGE', name: 'Denge Karma Fon', kind: 'balanced', risk: 3),
      ],
    ),
    windows: base.windows,
    candles1m: base.candles1m,
    candles1h: base.candles1h,
    candles1d: base.candles1d,
    news: base.news,
    funds: FundNav({
      'TKFN': [if (!tkfnIsNew) (nav0, 11820), (nav1, 99999)],
      'ENFN': navs(9697, 9615),
      'GDFN': navs(10281, 10312),
      'ULFN': navs(9904, 9904),
      'SGFN': navs(10032, 10077),
      'KMBR': navs(10249, 10250),
      'DNGE': [
        for (var i = 30; i > 1; i--) (nav0 - i * 86400000, 10250 - 9 * i),
        (nav0 - 86400000, 10228),
        (nav0, 10250),
        (nav1, nextDnge),
        (nav2, 10600),
      ],
    }),
    corporate: base.corporate,
  );
}

/// Turkey has had no daylight saving time since 2016.
DateTime istanbulTime(int ms) =>
    DateTime.fromMillisecondsSinceEpoch(ms + 3 * 3600000, isUtc: true);

/// India, UTC+05:30.
DateTime indiaTime(int ms) =>
    DateTime.fromMillisecondsSinceEpoch(ms + 19800000, isUtc: true);

/// The real controller with ways to disturb an order.
class TestAccount extends AccountController {
  TestAccount({required super.market, required super.openLedger});

  /// The ids of the stock and fund orders that were sent.
  final sentIds = <String>[];

  /// The amounts (buy) and micro-units (sale) of the fund orders sent.
  final sentFundValues = <int>[];

  /// While set, an order or a cancellation waits for it before it starts.
  Completer<void>? hold;

  /// The next one is not placed but refused with this.
  TradeError? refuseNext;

  /// The next one is placed, but reported as a storage failure.
  bool loseNextResult = false;

  /// While set, trading is closed for this reason.
  TradeBlock? block;

  @override
  TradeBlock? tradeBlock(int nowMs) => block ?? super.tradeBlock(nowMs);

  void closeTrading(TradeBlock? reason) {
    block = reason;
    notifyListeners();
  }

  @override
  Future<OrderResult> tradeStock({
    required String clientOrderId,
    required String companyId,
    required TradeSide side,
    required int qty,
  }) {
    sentIds.add(clientOrderId);
    return _disturb(() => super.tradeStock(
        clientOrderId: clientOrderId,
        companyId: companyId,
        side: side,
        qty: qty));
  }

  @override
  Future<OrderResult> buyFund({
    required String clientOrderId,
    required String fundId,
    required int amountKurus,
  }) {
    sentIds.add(clientOrderId);
    sentFundValues.add(amountKurus);
    return _disturb(() => super.buyFund(
        clientOrderId: clientOrderId,
        fundId: fundId,
        amountKurus: amountKurus));
  }

  @override
  Future<OrderResult> sellFund({
    required String clientOrderId,
    required String fundId,
    required int units,
  }) {
    sentIds.add(clientOrderId);
    sentFundValues.add(units);
    return _disturb(() => super.sellFund(
        clientOrderId: clientOrderId, fundId: fundId, units: units));
  }

  @override
  Future<OrderResult> cancelFundOrder(int id) =>
      _disturb(() => super.cancelFundOrder(id));

  Future<OrderResult> _disturb(Future<OrderResult> Function() order) async {
    await hold?.future;
    final refuse = refuseNext;
    refuseNext = null;
    if (refuse != null) return OrderRejected(refuse);
    final result = await order();
    if (!loseNextResult) return result;
    loseNextResult = false;
    return const OrderRejected(TradeError.storage);
  }
}

/// The whole app on an in-memory ledger and a clock that only the test moves.
class TradingApp {
  TradingApp._(this.tester, MarketSnapshot snapshot) {
    source = FakeSource(cached: snapshot, deviceNowMs: () => now)
      ..clock.synced = true;
    market = MarketController(source: source);
    account = TestAccount(
        market: market,
        openLedger: () async => LedgerDatabase(
            NativeDatabase.opened(_raw, closeUnderlyingOnClose: false)));
  }

  final WidgetTester tester;
  final _raw = sqlite3.openInMemory();
  late final FakeSource source;
  late final MarketController market;
  late final TestAccount account;
  int now = noon;

  Future<void> _start(Locale locale, ToLocal toLocal) async {
    await tester.pumpWidget(StockGameApp(
        controller: market,
        account: account,
        locale: locale,
        toLocal: toLocal));
    account.start();
    await market.start();
    await account.idle;
    await tester.pump();
  }

  Future<void> _close() async {
    await tester.pumpWidget(const SizedBox());
    account.dispose();
    await account.idle;
    market.dispose();
    _raw.close();
  }

  /// Opens the stock screen of [companyId] from wherever the app is.
  Future<void> openStock([String companyId = 'C1']) async {
    unawaited(tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .pushNamed(StockScreen.routeName, arguments: companyId));
    await tester.pumpAndSettle();
  }

  Future<void> openFund([String fundId = 'DNGE']) async {
    unawaited(tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .pushNamed(FundScreen.routeName, arguments: fundId));
    await tester.pumpAndSettle();
  }

  /// Opens the sheet with the button on the screen, 'AL' or 'SAT'.
  Future<void> openSheet(String button) async {
    await tester.ensureVisible(find.text(button));
    await tester.tap(find.text(button));
    await tester.pumpAndSettle();
  }

  /// Moves the clock to [ms], a tick, and lets the app notice.
  Future<void> tickAt(int ms) async {
    final step = Duration(milliseconds: ms - now);
    now = ms;
    await tester.pump(step);
    await account.idle;
    await tester.pump();
  }

  /// Like [tickAt], without the ticks in between; [ms] is a tick.
  Future<void> jumpTo(int ms) async {
    now = ms - 10000;
    await tester.pump(const Duration(seconds: 10));
    await account.idle;
    await tickAt(ms);
  }

  /// Orders DNGE without the screen.
  Future<void> orderFund({int? amountKurus, int? units}) async {
    final id = 'direct-${amountKurus ?? units}-${account.sentIds.length}-$now';
    final result = amountKurus != null
        ? await account.buyFund(
            clientOrderId: id, fundId: 'DNGE', amountKurus: amountKurus)
        : await account.sellFund(
            clientOrderId: id, fundId: 'DNGE', units: units!);
    expect(result, isA<OrderQueued>());
    account.sentIds.clear();
    account.sentFundValues.clear();
    await tester.pump();
  }

  /// Has 97.560975 units of DNGE: 100 TL at 1.0250. The time is then [nav1].
  Future<void> holdFund() async {
    await orderFund(amountKurus: 10000);
    await jumpTo(nav1);
    expect(account.account!.position('DNGE')!.qty, 97560975);
  }

  /// Buys without the screen.
  Future<void> buy(int qty, {String companyId = 'C1'}) async {
    final result = await account.tradeStock(
        clientOrderId: 'direct-$companyId-$qty',
        companyId: companyId,
        side: TradeSide.buy,
        qty: qty);
    expect(result, isA<OrderDone>());
    account.sentIds.clear();
    await tester.pump();
  }

  int get trades => _count('trades');
  int get fundOrders => _count('fund_orders');

  int _count(String table) =>
      _raw.select('SELECT COUNT(*) AS n FROM $table').single['n'] as int;
}

/// A widget test with a running [TradingApp] on a 360 x [height] dp screen.
///
/// The ledger is closed inside the test body: its futures belong to the fake
/// clock of the test and would never complete in a teardown.
void tradingTest(
  String name,
  Future<void> Function(WidgetTester tester, TradingApp app) body, {
  MarketSnapshot Function() market = tradingMarket,
  Locale locale = const Locale('tr'),
  double height = 800,
  double textScale = 1,
  ToLocal toLocal = istanbulTime,
}) {
  testWidgets(name, (tester) async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(360, height);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final app = TradingApp._(tester, market());
    await app._start(locale, toLocal);
    await body(tester, app);
    await app._close();
  });
}
