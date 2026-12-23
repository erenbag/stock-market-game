import 'dart:async';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:stockgame/account_controller.dart';
import 'package:stockgame/data/ledger/ledger_database.dart';
import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/main.dart';
import 'package:stockgame/market_controller.dart';
import 'package:stockgame/ui/stock/stock_screen.dart';

import 'fake_market_source.dart';
import 'trading_desk.dart' show noon, ticksFrom;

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

/// The real controller with ways to disturb an order.
class TestAccount extends AccountController {
  TestAccount({required super.market, required super.openLedger});

  /// The ids of the stock orders that were sent.
  final sentIds = <String>[];

  /// While set, a stock order waits for it before it starts.
  Completer<void>? hold;

  /// The next stock order is not placed but refused with this.
  TradeError? refuseNext;

  /// The next stock order is placed, but reported as a storage failure.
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
  }) async {
    sentIds.add(clientOrderId);
    await hold?.future;
    final refuse = refuseNext;
    refuseNext = null;
    if (refuse != null) return OrderRejected(refuse);
    final result = await super.tradeStock(
        clientOrderId: clientOrderId,
        companyId: companyId,
        side: side,
        qty: qty);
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

  Future<void> _start(Locale locale) async {
    await tester.pumpWidget(StockGameApp(
        controller: market, account: account, locale: locale));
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

  /// Opens the sheet with the button on the stock screen, 'AL' or 'SAT'.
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

  int get trades =>
      _raw.select('SELECT COUNT(*) AS n FROM trades').single['n'] as int;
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
}) {
  testWidgets(name, (tester) async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(360, height);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final app = TradingApp._(tester, market());
    await app._start(locale);
    await body(tester, app);
    await app._close();
  });
}
