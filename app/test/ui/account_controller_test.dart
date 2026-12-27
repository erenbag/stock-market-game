import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart'
    show ApplyInterceptor, QueryExecutor, QueryInterceptor;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:stockgame/account_controller.dart';
import 'package:stockgame/app_scope.dart';
import 'package:stockgame/data/ledger/audit.dart';
import 'package:stockgame/data/ledger/ledger_archive.dart';
import 'package:stockgame/data/ledger/ledger_copy_audit.dart';
import 'package:stockgame/data/ledger/ledger_database.dart';
import 'package:stockgame/data/market_repository.dart';
import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/domain/away_summary.dart';
import 'package:stockgame/domain/movement.dart';
import 'package:stockgame/main.dart';
import 'package:stockgame/market_controller.dart';

import '../support/fake_market_source.dart';
import '../support/hand_snapshot.dart';
import '../support/ledger_harness.dart';
import '../support/trading_desk.dart';

const _minute = 60000;
const _hour = 3600000;

/// [hours] of C1 at 42.10 from [noon], with other prices at some ticks.
MarketSnapshot _market({
  int hours = 4,
  Map<int, int> c1 = const {},
  List<DividendRecord> dividends = const [],
}) {
  final prices = List.filled(hours * 360, 4210);
  c1.forEach((tick, price) => prices[tick] = price);
  return handSnapshot(
    windows: [ticksFrom(noon, {'C1': prices})],
    navs: {
      'F1': const [(noon - 15 * _hour, 30000)],
    },
    dividends: dividends,
  );
}

/// 2027-01-03 20:59:50 UTC, the third close after [noon].
const _close3 = 1799009990000;

/// The lessons of level 1.
const _lessons = [
  'al-sat', 'emir-turleri', 'komisyon', 'parayi-bolmek', 'fon-ve-risk', //
];

/// C1 at 42.10 for an hour from [noon]; it closes three days at 45.00. 1000 of
/// it then make +2.9%. The files end 5 minutes after the third close.
MarketSnapshot _threeGoodDays() => handSnapshot(
      windows: [
        ticksFrom(noon, {'C1': List.filled(360, 4210)}),
        ticksFrom(_close3, {'C1': List.filled(31, 4500)}),
      ],
      c1d: const {
        'C1': [
          Candle(tMs: 1798750800000, o: 4210, h: 4500, l: 4210, c: 4500),
          Candle(tMs: 1798837200000, o: 4500, h: 4500, l: 4500, c: 4500),
          Candle(tMs: 1798923600000, o: 4500, h: 4500, l: 4500, c: 4500),
        ],
      },
    );

class _BrokenSnapshot extends MarketSnapshot {
  _BrokenSnapshot(MarketSnapshot s)
      : super(
            manifest: s.manifest,
            universe: s.universe,
            windows: s.windows,
            candles1m: s.candles1m,
            candles1h: s.candles1h,
            candles1d: s.candles1d,
            news: s.news,
            funds: s.funds,
            corporate: s.corporate);

  var broken = false;

  @override
  Corporate get corporate =>
      broken ? throw StateError('broken') : super.corporate;
}

/// Fails the statements that write while [failWith] is set, and holds every
/// statement, or those that contain [gateWhere], while [gate] is.
class _Faults extends QueryInterceptor {
  Object? failWith;
  Completer<void>? gate;
  String? gateWhere;

  /// Reads fail as soon as a trade has written its position.
  bool failReadsAfterTrade = false;
  bool _failReads = false;

  /// Statements that contain [failWhere] fail with [failWhereWith].
  String? failWhere;
  Object? failWhereWith;

  final statements = <String>[];

  Future<T> _run<T>(String statement, Future<T> Function() run) async {
    if (gateWhere == null || statement.contains(gateWhere!)) {
      await gate?.future;
    }
    statements.add(statement);
    if (failWhere case final part? when statement.contains(part)) {
      throw failWhereWith!;
    }
    final error = failWith;
    final isRead = statement.startsWith('SELECT');
    if (error != null && !isRead) throw error;
    if (_failReads && failReadsAfterTrade && isRead) throw _diskFull;
    if (statement.startsWith('INSERT INTO positions')) _failReads = true;
    return run();
  }

  @override
  Future<int> runInsert(QueryExecutor e, String sql, List<Object?> args) =>
      _run(sql, () => super.runInsert(e, sql, args));
  @override
  Future<int> runUpdate(QueryExecutor e, String sql, List<Object?> args) =>
      _run(sql, () => super.runUpdate(e, sql, args));
  @override
  Future<void> runCustom(QueryExecutor e, String sql, List<Object?> args) =>
      _run(sql, () => super.runCustom(e, sql, args));
  @override
  Future<List<Map<String, Object?>>> runSelect(
          QueryExecutor e, String sql, List<Object?> args) =>
      _run(sql, () => super.runSelect(e, sql, args));
}

final _diskFull =
    SqliteException(extendedResultCode: 13, message: 'disk is full');
final _corrupt = SqliteException(extendedResultCode: 11, message: 'malformed');

class _CountedLedger extends LeveledLedger {
  _CountedLedger(super.executor, this.openAudit, this.onClose,
      {required super.startLevel})
      : super(tourSeen: false);
  final void Function() onClose;
  bool _closed = false;

  @override
  final Future<Object?> openAudit;

  @override
  Future<void> close() async {
    await super.close();
    if (_closed) return;
    _closed = true;
    onClose();
  }
}

/// An account on an in-memory ledger that outlives the controller's connection.
class _Rig {
  _Rig({
    MarketSnapshot? market,
    List<RefreshResult>? results,
    Duration openTimeout = const Duration(seconds: 30),
    this.level = 3,
  }) {
    TestWidgetsFlutterBinding.ensureInitialized();
    _appState(AppLifecycleState.resumed);
    source = FakeSource(
        cached: market ?? _market(),
        results: results,
        deviceNowMs: () => now)
      ..clock.synced = true;
    this.market = MarketController(source: source);
    account = AccountController(
        market: this.market,
        openLedger: _open,
        archiveLedger: _archive,
        openTimeout: openTimeout);
    account.addListener(() => notified++);
    final onError = FlutterError.onError;
    FlutterError.onError = (details) => reported.add(details.exception);
    addTearDown(() async {
      if (!_disposed) dispose();
      await account.idle;
      this.market.dispose();
      FlutterError.onError = onError;
      expect(opened, closed, reason: 'connections closed once each');
      if (audit && opened > 0) {
        final db = LedgerDatabase(_executor());
        expect(await runAudit(db), isEmpty);
        await db.close();
      }
      raw.close();
      expect(reported, isEmpty, reason: 'unexpected reported errors');
    });
  }

  /// Of a new player; at 3 nothing is locked.
  final int level;

  var raw = sqlite3.openInMemory();
  final faults = _Faults();
  final reported = <Object>[];
  late final FakeSource source;
  late final MarketController market;
  late final AccountController account;

  int now = noon;
  int notified = 0;
  int opened = 0;
  int closed = 0;
  int openAttempts = 0;
  bool audit = true;
  bool _disposed = false;

  /// When set, opening the ledger throws it.
  Object? openError;

  /// The result of the audit after a migration.
  Future<Object?> openAudit = Future.value();

  /// When set, closing the ledger throws it, after it is closed.
  Object? closeError;

  /// When set, opening the ledger waits for it.
  Completer<void>? openGate;

  QueryExecutor _executor() =>
      NativeDatabase.opened(raw, closeUnderlyingOnClose: false);

  Future<LedgerDatabase> _open() async {
    openAttempts++;
    await openGate?.future;
    final error = openError;
    if (error != null) throw error;
    opened++;
    return _CountedLedger(
        _executor().interceptWith(faults), openAudit, () {
      closed++;
      if (closeError case final error?) throw error;
    }, startLevel: level);
  }

  /// The reasons for which the ledger was put aside; there is a new one then.
  final archived = <ArchiveReason>[];

  /// When set, putting the ledger aside waits for it.
  Completer<void>? archiveGate;

  Future<void> _archive(ArchiveReason reason) async {
    expect(opened, closed, reason: 'only a closed ledger can be moved');
    archived.add(reason);
    await archiveGate?.future;
    raw.close();
    raw = sqlite3.openInMemory();
    faults
      ..failWhere = null
      ..failWith = null;
  }

  /// Leaves something in the ledger that only its audit finds (A-14).
  void spoil() =>
      raw.execute("INSERT INTO lesson_progress VALUES ('x', 9000000000000000)");

  void dispose() {
    _disposed = true;
    account.dispose();
  }

  Future<void> start() async {
    account.start();
    await market.start();
    await account.idle;
  }

  Future<void> tickAt(int ms) {
    now = ms;
    account.tick();
    return account.idle;
  }

  Future<void> pause() {
    _appState(AppLifecycleState.paused);
    return account.idle;
  }

  /// Until the refresh has ended, unless that is held open.
  Future<void> resume() async {
    _appState(AppLifecycleState.resumed);
    await pumpEventQueue();
    await account.idle;
  }

  Future<OrderResult> buy(int qty, {String id = 'buy-1'}) => account.tradeStock(
      clientOrderId: id, companyId: 'C1', side: TradeSide.buy, qty: qty);

  Future<OrderResult> stop(int qty, int trigger) => account.placeStop(
      clientOrderId: 'stop-$trigger',
      companyId: 'C1',
      qty: qty,
      triggerKurus: trigger);

  /// Straight from the file, past the controller.
  int count(String table) =>
      raw.select('SELECT COUNT(*) AS n FROM $table').single['n'] as int;
  int cursor() =>
      raw.select('SELECT applied_ms FROM market_cursor').single['applied_ms']
          as int;

  List<String> get events =>
      [for (final e in account.appliedEvents) describeApplied(e)];

  List<String> get notices =>
      [for (final e in account.notices) describeApplied(e)];

  /// The stored time of leaving and the total at it.
  (int?, int?) get mark {
    int? setting(String key) => switch (
            raw.select('SELECT value FROM settings WHERE "key" = ?', [key])) {
          final rows when rows.isEmpty => null,
          final rows => int.parse(rows.single['value'] as String),
        };
    return (setting('away_since_ms'), setting('away_total_kurus'));
  }

  /// The market of the last [restart].
  late MarketController current;

  /// The app is started again on the same ledger, at [at] by the device clock.
  /// The run before it ends without a pause.
  Future<AccountController> restart({int? at}) async {
    if (!_disposed) dispose();
    await account.idle;
    await _endRestarted?.call();
    now = at ?? now;
    _appState(AppLifecycleState.resumed);
    final market = current = MarketController(source: source);
    final next = AccountController(market: market, openLedger: _open);
    var ended = false;
    Future<void> end() async {
      if (ended) return;
      ended = true;
      next.dispose();
      await next.idle;
      market.dispose();
    }

    _endRestarted = end;
    addTearDown(end); // before the teardown of the rig, which counts them
    next.start();
    await market.start();
    await next.idle;
    return next;
  }

  Future<void> Function()? _endRestarted;
}

/// Overwrites the first 100 bytes, the header of the database.
void _damage(File file) => file.openSync(mode: FileMode.append)
  ..setPositionSync(0)
  ..writeFromSync(List.filled(100, 65))
  ..closeSync();

void _appState(AppLifecycleState state) =>
    TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(state);

void main() {
  group('start', () {
    test('nothing happens before the first refresh has finished', () async {
      final rig = _Rig();
      final gate = rig.source.refreshGate = Completer<RefreshResult>();
      rig.account.start();
      final started = rig.market.start();
      await pumpEventQueue();
      await rig.tickAt(noon + 10000);
      expect(rig.market.snapshot, isNotNull);
      expect(rig.market.settled, isFalse);
      expect(rig.openAttempts, 0);
      expect(rig.account.account, isNull);
      expect(rig.account.status, AccountStatus.loading);
      expect(rig.account.tradeBlock(noon + 10000), TradeBlock.loading);

      // The refresh corrects a device clock that was 10 s ahead.
      rig.source.clock.offsetMs = -10000;
      gate.complete(RefreshResult.unchanged);
      await started;
      await rig.account.idle;
      expect(rig.market.settled, isTrue);
      expect(rig.account.status, AccountStatus.ready);
      expect(rig.account.account!.cashKurus, 10000000);
      expect(rig.cursor(), noon);
      expect(rig.account.canTrade(noon), isTrue);
      expect(rig.notified, 1);
    });

    test('a failed refresh with a cache is enough', () async {
      final rig = _Rig(results: [const RefreshResult.failed('offline')]);
      await rig.start();
      expect(rig.account.status, AccountStatus.ready);
      expect(rig.account.account!.cashKurus, 10000000);
    });

    test('a failed refresh without a cache is not', () async {
      final rig = _Rig(results: [const RefreshResult.failed('offline')]);
      rig.source.cached = null;
      await rig.start();
      expect(rig.market.settled, isFalse);
      expect(rig.openAttempts, 0);
      expect(rig.account.status, AccountStatus.loading);

      rig.source
        ..cached = _market()
        ..results.add(RefreshResult.updated);
      await rig.market.refreshNow();
      await rig.account.idle;
      expect(rig.account.status, AccountStatus.ready);
    });

    test('offline with a clock far ahead stops at the end of the data',
        () async {
      final rig = _Rig(results: [const RefreshResult.failed('offline')]);
      rig.now = noon + 72 * _hour;
      await rig.start();
      // The last tick of the four hours.
      expect(rig.cursor(), noon + 4 * _hour - 10000);
      expect(rig.account.tradeBlock(rig.now), TradeBlock.dataEnded);
      expect(rig.account.canTrade(rig.now), isFalse);
      expect(await rig.buy(1), rejectedWith(TradeError.noPrice));
    });

    test('a clock that never saw the server is not used', () async {
      final rig = _Rig(results: [const RefreshResult.failed('offline')]);
      rig.source.clock.synced = false;
      await rig.start();
      expect(rig.openAttempts, 0);
      expect(rig.account.tradeBlock(noon), TradeBlock.clockUnsynced);
      expect(await rig.buy(1), rejectedWith(TradeError.eventsPending));

      rig.source.clock.synced = true;
      await rig.tickAt(noon);
      expect(rig.account.status, AccountStatus.ready);
    });

    test('a new ledger waits for the first published tick', () async {
      final rig = _Rig();
      rig.now = noon - 1;
      await rig.start();
      expect(rig.account.status, AccountStatus.loading);
      expect(rig.count('meta'), 0);
      await rig.tickAt(noon);
      expect(rig.account.status, AccountStatus.ready);
      expect(rig.cursor(), noon);
    });

    test('an order while loading is refused, not lost or kept', () async {
      final rig = _Rig();
      rig.source.refreshGate = Completer<RefreshResult>();
      rig.account.start();
      final started = rig.market.start();
      await pumpEventQueue();
      expect(await rig.buy(1), rejectedWith(TradeError.eventsPending));
      rig.source.refreshGate!.complete(RefreshResult.unchanged);
      await started;
      await rig.account.idle;
      expect(rig.count('trades'), 0);
    });

    test('an order while the ledger opens waits for it', () async {
      final rig = _Rig();
      rig.account.start();
      await rig.market.start();
      expect(rig.account.account, isNull);
      expect(await rig.buy(10), isA<OrderDone>());
      expect(rig.opened, 1);
      expect(rig.account.account!.cashKurus, 9957858);
    });
  });

  group('events', () {
    test('a stop that fires at a tick notifies once', () async {
      final rig = _Rig(market: _market(c1: {3: 3990}));
      await rig.start();
      await rig.buy(10);
      await rig.stop(10, 4000);
      rig.notified = 0;

      await rig.tickAt(noon + 20000);
      expect(rig.notified, 0);
      await rig.tickAt(noon + 30000);
      expect(rig.notified, 1);
      expect(rig.events, ['30 stop 1 triggered: 10 at 3990']);
      expect(rig.account.account!.cashKurus, 9997718);
      expect(rig.account.account!.positions, isEmpty);
      expect(rig.account.account!.activeStops, isEmpty);

      await rig.tickAt(noon + 40000);
      expect(rig.notified, 1);
      expect(rig.events, hasLength(1));
    });

    test('an event applied by an order is reported too', () async {
      final rig = _Rig(
          market: _market(dividends: [dividend(noon + 30000, 25)]));
      await rig.start();
      await rig.buy(10);
      rig
        ..notified = 0
        ..now = noon + 35000;
      await rig.buy(10, id: 'buy-2');
      expect(rig.notified, 1);
      expect(rig.events, ['30 C1 pays 10 x 25 = 250']);
      // 9 957 858 + 250 - 42 142
      expect(rig.account.account!.cashKurus, 9915966);
      expect(rig.account.account!.position('C1')!.qty, 20);
    });

    test('and also when the order itself is refused', () async {
      final rig = _Rig(
          market: _market(dividends: [dividend(noon + 30000, 25)]));
      await rig.start();
      await rig.buy(10);
      rig
        ..notified = 0
        ..now = noon + 35000;
      expect(await rig.buy(0, id: 'buy-2'), rejectedWith(TradeError.invalidQty));
      expect(rig.notified, 1);
      expect(rig.events, hasLength(1));
      expect(rig.account.account!.cashKurus, 9958108);
    });

    test('new market data is applied without waiting for a tick', () async {
      final rig = _Rig();
      await rig.start();
      await rig.buy(10);
      rig
        ..now = noon + 30000
        ..source.cached = _market(dividends: [dividend(noon + 20000, 25)])
        ..source.results.add(RefreshResult.updated);
      await rig.market.refreshNow();
      await rig.account.idle;
      expect(rig.events, ['20 C1 pays 10 x 25 = 250']);
    });

    test('new market data opens trading after the old has run out', () async {
      final rig = _Rig(results: [const RefreshResult.failed('offline')]);
      rig.now = noon + 5 * _hour;
      await rig.start();
      expect(rig.account.tradeBlock(rig.now), TradeBlock.dataEnded);
      rig
        ..source.cached = _market(hours: 12)
        ..source.results.add(RefreshResult.updated);
      await rig.market.refreshNow();
      await rig.account.idle;
      expect(rig.account.tradeBlock(rig.now), isNull);
      expect(await rig.buy(10), isA<OrderDone>());
    });

    test('a missing company with an active stop closes trading', () async {
      final rig = _Rig();
      await rig.start();
      await rig.buy(10);
      await rig.stop(10, 4000);
      rig
        ..notified = 0
        ..source.cached = handSnapshot(windows: [
          ticksFrom(noon, {'C2': List.filled(1440, 100)}),
        ])
        ..source.results.add(RefreshResult.updated)
        ..now = noon + 30000;
      await rig.market.refreshNow();
      await rig.account.idle;
      expect(rig.account.status, AccountStatus.ready);
      expect(rig.account.tradeBlock(rig.now), TradeBlock.pricesMissing);
      expect(rig.account.canTrade(rig.now), isFalse);
      expect(rig.notified, 1);
      expect(await rig.account.cancelStop(1),
          rejectedWith(TradeError.eventsPending));
      expect(rig.account.account!.activeStops, hasLength(1));

      rig.source.cached = _market();
      await rig.market.refreshNow();
      await rig.account.idle;
      expect(rig.account.canTrade(rig.now), isTrue);
    });
  });

  group('cursor', () {
    test('is written once a minute and nobody is notified', () async {
      final rig = _Rig();
      await rig.start();
      rig.notified = 0;
      final written = <int>{};
      for (var t = 10000; t <= 3 * _minute; t += 10000) {
        await rig.tickAt(noon + t);
        written.add(rig.cursor() - noon);
      }
      expect(written, {0, 60000, 120000, 180000});
      expect(rig.notified, 0);
    });

    test('is written when the app is paused', () async {
      final rig = _Rig();
      await rig.start();
      await rig.tickAt(noon + 30000);
      expect(rig.cursor(), noon);
      await rig.pause();
      expect(rig.cursor(), noon + 30000);

      rig.now = noon + 50 * _minute;
      await rig.resume();
      expect(rig.cursor(), noon + 50 * _minute);
    });

    test('a clock set back 2 hours: closed until the time is reached',
        () async {
      final rig = _Rig();
      rig.now = noon + 3 * _hour;
      await rig.start();
      rig.notified = 0;
      rig.source.clock.offsetMs = -2 * _hour;
      await rig.tickAt(noon + 3 * _hour);
      expect(rig.account.status, AccountStatus.clockBehind);
      expect(rig.account.tradeBlock(rig.market.nowMs()), TradeBlock.clockBehind);
      expect(rig.notified, 1);
      expect(await rig.buy(1), rejectedWith(TradeError.clockBehind));

      await rig.tickAt(noon + 5 * _hour - 10000);
      expect(rig.account.status, AccountStatus.clockBehind);
      expect(rig.notified, 1);
      await rig.tickAt(noon + 5 * _hour);
      expect(rig.account.status, AccountStatus.ready);
      expect(rig.notified, 2);
      expect(await rig.buy(10), isA<OrderDone>());
    });
  });

  test('a cursor less than a second ahead does not show', () async {
    // The Date header has whole seconds: a refresh can move the clock back.
    final rig = _Rig();
    rig.now = noon + 10000;
    await rig.start();
    rig.source.clock.offsetMs = -999;
    expect(rig.account.status, AccountStatus.ready);
    expect(rig.account.tradeBlock(noon + 9001), isNull);
    expect(await rig.buy(1), rejectedWith(TradeError.clockBehind));
    rig.source.clock.offsetMs = -1000;
    expect(rig.account.status, AccountStatus.clockBehind);
    expect(rig.account.tradeBlock(noon + 9000), TradeBlock.clockBehind);
  });

  group('resume', () {
    /// 10 shares with a stop at 40.00, which the price reaches after 2 hours.
    Future<_Rig> withStop() async {
      final rig = _Rig(market: _market(hours: 12, c1: {720: 3990}));
      await rig.start();
      await rig.buy(10);
      await rig.stop(10, 4000);
      return rig;
    }

    test('a device clock 6 hours ahead sells nothing', () async {
      final rig = await withStop();
      await rig.pause();
      final gate = rig.source.refreshGate = Completer<RefreshResult>();
      rig.now = noon + 6 * _hour;
      await rig.resume();
      await rig.tickAt(noon + 6 * _hour + 10000);
      expect(rig.account.status, AccountStatus.loading);
      expect(rig.account.tradeBlock(rig.now), TradeBlock.loading);
      expect(await rig.buy(1, id: 'early'),
          rejectedWith(TradeError.eventsPending));
      expect(rig.cursor(), noon);
      expect(rig.events, isEmpty);
      expect(rig.account.account!.cashKurus, 9957858);

      rig.source.clock.offsetMs = -6 * _hour;
      gate.complete(RefreshResult.unchanged);
      await pumpEventQueue();
      await rig.account.idle;
      expect(rig.account.status, AccountStatus.ready);
      expect(rig.account.canTrade(rig.market.nowMs()), isTrue);
      expect(rig.events, isEmpty);
      expect(rig.account.account!.activeStops, hasLength(1));
      expect(rig.account.account!.position('C1')!.qty, 10);
    });

    test('a pause before the start is not missed', () async {
      final rig = _Rig();
      await rig.market.start();
      await rig.pause();
      rig.account.start();
      await rig.account.idle;
      expect(rig.openAttempts, 0);
      expect(rig.account.tradeBlock(noon), TradeBlock.loading);

      final gate = rig.source.refreshGate = Completer<RefreshResult>();
      await rig.resume();
      expect(rig.openAttempts, 0);
      expect(rig.account.tradeBlock(noon), TradeBlock.loading);

      // The device clock was moved 6 hours ahead during the pause.
      rig.source.clock.offsetMs = -6 * _hour;
      rig.now = noon + 6 * _hour + 10000;
      gate.complete(RefreshResult.unchanged);
      await pumpEventQueue();
      await rig.account.idle;
      expect(rig.account.status, AccountStatus.ready);
      expect(rig.cursor(), noon + 10000);
    });

    test('a pause and a resume before the start open nothing', () async {
      final rig = _Rig();
      await rig.market.start();
      await rig.pause();
      await rig.resume();
      expect(rig.openAttempts, 0);
      expect(await rig.buy(1), rejectedWith(TradeError.eventsPending));
      expect(rig.openAttempts, 0);
      rig.account.start();
      await rig.account.idle;
      expect(rig.account.status, AccountStatus.ready);
    });

    test('catches up when the refresh fails', () async {
      final rig = await withStop();
      await rig.pause();
      final gate = rig.source.refreshGate = Completer<RefreshResult>();
      rig.now = noon + 3 * _hour;
      await rig.resume();
      expect(rig.events, isEmpty);
      gate.complete(const RefreshResult.failed('offline'));
      await pumpEventQueue();
      await rig.account.idle;
      expect(rig.events, ['7200 stop 1 triggered: 10 at 3990']);
      expect(rig.account.canTrade(rig.now), isTrue);
    });

    test('nothing is applied while the app is paused', () async {
      final rig = await withStop();
      await rig.pause();
      rig.now = noon + 3 * _hour;
      await rig.market.refreshNow();
      await rig.account.idle;
      expect(rig.events, isEmpty);
      expect(rig.cursor(), noon);
    });

    test('a flush that starts late uses the time of the pause', () async {
      final rig = await withStop();
      final hold = rig.faults.gate = Completer<void>();
      final order = rig.buy(1, id: 'running');
      await pumpEventQueue();
      rig.now = noon + 20000;
      _appState(AppLifecycleState.paused);
      rig.now = noon + 6 * _hour;
      final gate = rig.source.refreshGate = Completer<RefreshResult>();
      _appState(AppLifecycleState.resumed);
      rig.faults.gate = null;
      hold.complete();
      expect(await order, isA<OrderDone>());
      await rig.account.idle;
      expect(rig.cursor(), noon + 20000);
      expect(rig.events, isEmpty);
      rig.source.clock.offsetMs = -6 * _hour + 30000;
      gate.complete(RefreshResult.unchanged);
      await pumpEventQueue();
    });

    test('paused again before the refresh ends: the next one decides',
        () async {
      final rig = await withStop();
      await rig.pause();
      final first = rig.source.refreshGate = Completer<RefreshResult>();
      rig.now = noon + 6 * _hour;
      await rig.resume();
      await rig.pause();
      expect(rig.cursor(), noon);
      await rig.resume();
      final second = rig.source.refreshGate = Completer<RefreshResult>();
      first.complete(RefreshResult.unchanged);
      await pumpEventQueue();
      await rig.tickAt(noon + 6 * _hour + 10000);
      expect(rig.account.tradeBlock(rig.now), TradeBlock.loading);
      expect(rig.cursor(), noon);

      rig.source.clock.offsetMs = -6 * _hour;
      second.complete(RefreshResult.unchanged);
      await pumpEventQueue();
      await rig.account.idle;
      expect(rig.account.canTrade(rig.market.nowMs()), isTrue);
      expect(rig.events, isEmpty);
    });

    test('paused again and the refresh ends in the background', () async {
      final rig = await withStop();
      await rig.pause();
      final gate = rig.source.refreshGate = Completer<RefreshResult>();
      await rig.resume();
      await rig.pause();
      gate.complete(RefreshResult.unchanged);
      rig.now = noon + 3 * _hour;
      await pumpEventQueue();
      await rig.account.idle;
      expect(rig.events, isEmpty);
      expect(rig.account.tradeBlock(rig.now), TradeBlock.loading);
      rig.source.refreshGate = null;
      await rig.resume();
      expect(rig.events, hasLength(1));
    });

    test('resumed twice: one refresh, one opening', () async {
      final rig = await withStop();
      await rig.pause();
      final calls = rig.source.refreshCalls;
      final gate = rig.source.refreshGate = Completer<RefreshResult>();
      await rig.resume();
      _appState(AppLifecycleState.inactive);
      await rig.resume();
      expect(rig.account.tradeBlock(rig.now), TradeBlock.loading);
      rig.notified = 0;
      gate.complete(RefreshResult.unchanged);
      await pumpEventQueue();
      await rig.account.idle;
      expect(rig.source.refreshCalls, calls + 1);
      expect(rig.account.canTrade(rig.now), isTrue);
      expect(rig.notified, 1);
    });

    test('neither a flicker nor the periodic refresh closes trading', () async {
      final rig = await withStop();
      final gate = rig.source.refreshGate = Completer<RefreshResult>();
      _appState(AppLifecycleState.hidden);
      await rig.resume();
      expect(rig.market.refreshing, isTrue);
      expect(rig.account.canTrade(rig.now), isTrue);
      expect(await rig.buy(1, id: 'buy-2'), isA<OrderDone>());
      gate.complete(RefreshResult.unchanged);
      await pumpEventQueue();
    });
  });

  group('orders', () {
    test('two buys at once run one after the other', () async {
      final rig = _Rig();
      await rig.start();
      rig.notified = 0;
      final results =
          await Future.wait([rig.buy(10), rig.buy(10, id: 'buy-2')]);
      expect(results, everyElement(isA<OrderDone>()));
      expect(rig.account.account!.cashKurus, 9915716);
      expect(rig.account.account!.position('C1')!.qty, 20);
      expect(rig.notified, 2);
    });

    test('a double tap is one trade', () async {
      final rig = _Rig();
      await rig.start();
      final results = await Future.wait([rig.buy(10), rig.buy(10)]);
      expect([for (final r in results) (r as OrderDone).trade.id], [1, 1]);
      expect(rig.account.account!.cashKurus, 9957858);
    });

    test('the time is read when the order starts, not when it is queued',
        () async {
      final rig = _Rig(market: _market(c1: {1: 4230}));
      await rig.start();
      final gate = rig.faults.gate = Completer<void>();
      final first = rig.buy(1);
      final second = rig.buy(1, id: 'buy-2');
      await pumpEventQueue();
      rig.now = noon + 10000;
      rig.faults.gate = null;
      gate.complete();
      expect(((await first) as OrderDone).trade.priceKurus, 4210);
      expect(((await second) as OrderDone).trade.priceKurus, 4230);
    });

    test('every kind of order goes through', () async {
      final rig = _Rig();
      await rig.start();
      await rig.buy(10);
      expect(await rig.stop(5, 4000), isA<StopPlaced>());
      expect(await rig.account.cancelStop(1), isA<OrderCancelled>());
      expect(
          await rig.account.buyFund(
              clientOrderId: 'f-1', fundId: 'F1', amountKurus: 10000),
          isA<OrderQueued>());
      expect(rig.account.account!.availableKurus, 9947848);
      expect(await rig.account.cancelFundOrder(1), isA<OrderCancelled>());
      expect(rig.account.account!.availableKurus, 9957858);
      expect(
          await rig.account
              .sellFund(clientOrderId: 'f-2', fundId: 'F1', units: 5),
          rejectedWith(TradeError.insufficientQty));
      expect(
          await rig.account.tradeStock(
              clientOrderId: 'sell-1',
              companyId: 'C1',
              side: TradeSide.sell,
              qty: 10),
          isA<OrderDone>());
      // 9 957 858 + 42 100 - 42
      expect(rig.account.account!.cashKurus, 9999916);
    });

    test('a refused order notifies nobody', () async {
      final rig = _Rig();
      await rig.start();
      rig.notified = 0;
      expect(await rig.buy(100000), rejectedWith(TradeError.insufficientCash));
      expect(rig.notified, 0);
    });
  });

  group('movements', () {
    List<int> quantities(_Rig rig) =>
        [for (final m in rig.account.movements) m.qty];

    test('follow orders and events, before listeners are told', () async {
      final rig = _Rig(market: _market(c1: {30: 3950}));
      expect(rig.account.movements, isEmpty);
      await rig.start();
      expect(rig.account.movements, isEmpty);
      final seen = <int>[];
      rig.account.addListener(() => seen.add(rig.account.movements.length));
      await rig.buy(10);
      expect(quantities(rig), [10]);
      await rig.stop(4, 4000);
      await rig.tickAt(noon + 300000);
      expect(quantities(rig), [4, 10]);
      expect(rig.account.movements.first.kind, MovementKind.stopSale);
      expect(seen, [1, 1, 2]);
    });

    test('are not read again when only time passes', () async {
      final rig = _Rig();
      await rig.start();
      await rig.buy(10);
      final before = rig.account.movements;
      await rig.tickAt(noon + 10000);
      await rig.tickAt(noon + 2 * _minute); // writes the cursor
      expect(rig.cursor(), noon + 2 * _minute);
      expect(rig.account.movements, same(before));
    });

    test('are complete after a read that failed', () async {
      final rig = _Rig();
      await rig.start();
      rig.faults.failReadsAfterTrade = true;
      expect(await rig.buy(10), isA<OrderDone>());
      expect(rig.account.movements, isEmpty);
      rig.faults.failReadsAfterTrade = false;
      await rig.tickAt(noon + 10000);
      expect(quantities(rig), [10]);
    });
  });

  group('progress', () {
    /// The part of the evaluation that no other action reads.
    const allBalances = 'SELECT time_ms, balance_after_kurus FROM cash_ledger';
    int evaluations(_Rig rig) =>
        rig.faults.statements.where((s) => s.startsWith(allBalances)).length;

    test('level 2 after the third good close, in one notification', () async {
      final rig = _Rig(market: _threeGoodDays(), level: 1);
      expect(rig.account.progress, isNull);
      await rig.start();
      expect(rig.account.progress!.level, 1);
      expect(rig.account.progress!.next!.conditions.first.heldDays, 0);
      await rig.buy(1000);
      for (final id in _lessons) {
        expect(await rig.account.completeLesson(id), isTrue);
      }
      await rig.tickAt(_close3);
      expect(rig.account.progress!.level, 1);
      expect(rig.account.progress!.next!.conditions.first.heldDays, 2);

      final levels = <int>[];
      rig.account.addListener(() => levels.add(rig.account.progress!.level));
      await rig.tickAt(_close3 + 60000);
      expect(levels, [2]);
      expect(rig.account.progress!.level, 2);
      expect(rig.raw.select('SELECT level, attained_ms FROM level_events').rows,
          [
            [2, _close3]
          ]);
      await rig.tickAt(_close3 + 120000);
      expect(levels, [2]);
    });

    test('the last lesson raises the level in one notification', () async {
      final rig = _Rig(market: _threeGoodDays(), level: 1);
      await rig.start();
      await rig.buy(1000);
      for (final id in _lessons.skip(1)) {
        await rig.account.completeLesson(id);
      }
      await rig.tickAt(_close3 + 60000);
      expect(rig.account.progress!.level, 1);
      rig.notified = 0;
      expect(await rig.account.completeLesson('al-sat'), isTrue);
      expect(rig.account.progress!.level, 2);
      expect(rig.notified, 1);
      await rig.account.idle;
      expect(rig.notified, 1);
    });

    test('is evaluated after a day closes or new data, not at every tick',
        () async {
      final rig = _Rig(market: _threeGoodDays(), level: 1);
      await rig.start();
      expect(evaluations(rig), 1);
      await rig.tickAt(noon + 10000);
      await rig.tickAt(noon + 5 * _minute); // writes the cursor
      await rig.buy(1000);
      expect(evaluations(rig), 1);
      await rig.tickAt(_close3 + 60000);
      expect(evaluations(rig), 2);
      await rig.tickAt(_close3 + 120000);
      expect(evaluations(rig), 2);

      rig.notified = 0;
      rig.source
        ..cached = _threeGoodDays()
        ..results.add(RefreshResult.updated);
      await rig.market.refreshNow();
      await rig.account.idle;
      expect(evaluations(rig), 3);
      expect(rig.notified, 0); // nothing is different
    });

    test('an order that is already waiting goes first', () async {
      final rig = _Rig(market: _threeGoodDays(), level: 1);
      await rig.start();
      rig.faults.statements.clear();
      rig.now = _close3 + 60000;
      rig.account.tick();
      expect(await rig.buy(1), isA<OrderDone>());
      expect(evaluations(rig), 0);
      await rig.account.idle;
      expect(evaluations(rig), 1);
    });

    test('an order that the level does not allow is refused', () async {
      final rig = _Rig(level: 1);
      await rig.start();
      await rig.buy(10);
      expect(await rig.stop(10, 4000), rejectedWith(TradeError.levelLocked));
      expect(rig.count('stop_orders'), 0);
    });

    test('marks are stored and shown at once', () async {
      final rig = _Rig(level: 1);
      await rig.start();
      rig.notified = 0;
      expect(await rig.account.markPopupSeen('al-sat'), isTrue);
      expect(await rig.account.markNewsSeen(400), isTrue);
      expect(await rig.account.markNewsSeen(500, companyId: 'C1'), isTrue);
      expect(await rig.account.markLevelShown(2), isTrue);
      expect(rig.notified, 4);
      expect(await rig.account.markTourDone(), isTrue);
      expect(rig.account.progress!.tourDone, isTrue);
      expect(rig.account.progress!.guestWarned, isFalse);
      expect(await rig.account.markGuestWarned(), isTrue);
      expect(rig.account.progress!.guestWarned, isTrue);
      expect(rig.notified, 6);
      final progress = rig.account.progress!;
      expect(progress.popupsSeen, {'al-sat'});
      expect(progress.newsSeenMs, 400);
      expect(progress.companyNewsSeenMs, {'C1': 500});
      expect(progress.levelShown, 2);
      expect(progress.next, isNotNull);

      expect(await rig.account.markNewsSeen(300), isTrue);
      expect(rig.notified, 6);
    });

    test('a trade is known at once', () async {
      final rig = _Rig(level: 1);
      expect(rig.account.hasTraded, isFalse);
      await rig.start();
      expect(rig.account.hasTraded, isFalse);
      var seen = false;
      rig.account.addListener(() => seen |= rig.account.hasTraded);
      expect(await rig.buy(1), isA<OrderDone>());
      expect(seen, isTrue);
    });

    test('nothing can be stored before the ledger is open', () async {
      final rig = _Rig(results: [const RefreshResult.failed('offline')]);
      rig.source.clock.synced = false;
      expect(await rig.account.completeLesson('al-sat'), isFalse);
      await rig.start();
      expect(await rig.account.completeLesson('al-sat'), isFalse);
      expect(await rig.account.markPopupSeen('al-sat'), isFalse);
      expect(await rig.account.markNewsSeen(1), isFalse);
      expect(await rig.account.markLevelShown(1), isFalse);
      expect(await rig.account.markTourDone(), isFalse);
      expect(await rig.account.markGuestWarned(), isFalse);
      expect(rig.openAttempts, 0);
      expect(rig.account.progress, isNull);
    });

    test('a closed market does not stop a lesson', () async {
      final rig = _Rig(level: 1);
      rig.now = noon + 3 * _hour;
      await rig.start();
      rig.now = noon + 2 * _hour;
      expect(rig.account.tradeBlock(rig.now), TradeBlock.clockBehind);
      expect(await rig.account.completeLesson('al-sat'), isTrue);
      rig.now = noon + 72 * _hour;
      expect(rig.account.tradeBlock(rig.now), TradeBlock.dataEnded);
      expect(await rig.account.completeLesson('komisyon'), isTrue);
      expect(rig.account.progress!.lessonsDone,
          {'al-sat': noon + 3 * _hour, 'komisyon': noon + 3 * _hour});
    });

    test('a full disk refuses a lesson and leaves trading open', () async {
      final rig = _Rig(level: 1);
      await rig.start();
      rig.faults
        ..failWhere = 'lesson_progress'
        ..failWhereWith = _diskFull;
      expect(await rig.account.completeLesson('al-sat'), isFalse);
      expect(rig.account.canTrade(noon), isTrue);
      rig.faults.failWhere = null;
      expect(await rig.account.completeLesson('al-sat'), isTrue);
    });

    test('a mark that could not be read back shows after the next tick',
        () async {
      final rig = _Rig(level: 1);
      await rig.start();
      rig.faults
        ..failWhere = 'SELECT * FROM "lesson_popups"'
        ..failWhereWith = _diskFull;
      expect(await rig.account.markPopupSeen('al-sat'), isTrue);
      expect(rig.count('lesson_popups'), 1);
      expect(rig.account.progress!.popupsSeen, isEmpty);
      rig.faults.failWhere = null;
      await rig.tickAt(noon + 10000);
      expect(rig.account.progress!.popupsSeen, {'al-sat'});
    });

    test('a lesson done while the clock is checked raises the level', () async {
      final rig = _Rig(market: _threeGoodDays(), level: 1);
      await rig.start();
      await rig.buy(1000);
      for (final id in _lessons.skip(1)) {
        await rig.account.completeLesson(id);
      }
      await rig.tickAt(_close3 + 60000);
      await rig.pause();
      final gate = rig.source.refreshGate = Completer<RefreshResult>();
      await rig.resume();
      expect(rig.account.tradeBlock(rig.now), TradeBlock.loading);
      expect(await rig.account.completeLesson('al-sat'), isTrue);
      expect(rig.account.progress!.level, 2);
      expect(rig.account.tradeBlock(rig.now), TradeBlock.loading);
      gate.complete(RefreshResult.unchanged);
      await pumpEventQueue();
      await rig.account.idle;
      expect(rig.account.canTrade(rig.now), isTrue);
    });

    test('a bug in storing a mark is reported without its values', () async {
      final rig = _Rig(level: 1);
      await rig.start();
      rig.raw.execute('CREATE TEMP TRIGGER bug BEFORE INSERT ON settings '
          "BEGIN SELECT RAISE(ABORT, 'injected'); END");
      expect(await rig.account.markNewsSeen(777001), isFalse);
      expect(rig.account.canTrade(noon), isTrue);
      final text = rig.reported.single.toString();
      expect(text, contains('injected'));
      expect(text, isNot(contains('777001')));
      rig.reported.clear();
      rig.raw.execute('DROP TRIGGER bug');
    });

    test('an evaluation that cannot write is tried at the next tick', () async {
      final rig = _Rig(market: _threeGoodDays(), level: 1);
      await rig.start();
      await rig.buy(1000);
      for (final id in _lessons) {
        await rig.account.completeLesson(id);
      }
      rig.faults
        ..failWhere = 'INTO "level_events"'
        ..failWhereWith = _diskFull;
      await rig.tickAt(_close3 + 60000);
      expect(rig.account.progress!.level, 1);
      expect(rig.account.canTrade(rig.now), isTrue);
      rig.faults.failWhere = null;
      await rig.tickAt(_close3 + 70000);
      expect(rig.account.progress!.level, 2);
    });

    test('a bug in the evaluation is reported once and trading goes on',
        () async {
      final rig = _Rig(market: _threeGoodDays(), level: 1);
      await rig.start();
      rig.faults
        ..failWhere = allBalances
        ..failWhereWith = StateError('bug');
      await rig.tickAt(_close3 + 60000);
      await rig.tickAt(_close3 + 120000);
      await rig.tickAt(_close3 + 180000);
      expect(rig.reported.map((e) => '$e'), ['Bad state: bug']);
      expect(await rig.buy(1), isA<OrderDone>());
      rig.reported.clear();
    });
  });

  group('away', () {
    /// C1 at 42.10 from [noon]; it falls to 39.50 at [fallMs] and stays there.
    MarketSnapshot falling(int fallMs, {int hours = 12}) => _market(
        hours: hours,
        c1: {for (var i = fallMs ~/ 10000; i < hours * 360; i++) i: 3950});

    /// 10 shares with a stop at 40.00; the player has left at [noon].
    Future<_Rig> left(MarketSnapshot market,
        {List<RefreshResult>? results}) async {
      final rig = _Rig(market: market, results: results);
      await rig.start();
      await rig.buy(10);
      await rig.stop(10, 4000);
      await rig.pause();
      return rig;
    }

    List<String> events(AwaySummary? s) =>
        [for (final e in s!.events) describeApplied(e)];

    test('a sale while away, until the player has seen it', () async {
      final rig = await left(falling(_hour));
      expect(rig.mark, (noon, 9999958));
      rig.now = noon + 2 * _hour;
      await rig.resume();

      final summary = rig.account.awaySummary!;
      expect((summary.sinceMs, summary.untilMs), (noon, noon + 2 * _hour));
      expect((summary.beforeKurus, summary.afterKurus), (9999958, 9997318));
      expect(summary.differenceKurus, -2640);
      expect(events(summary), ['3600 stop 1 triggered: 10 at 3950']);
      expect(summary.presentation, AwayPresentation.window);
      expect(summary.newLevel, isNull);
      expect(rig.account.awayPending, isFalse);
      expect(rig.mark, (noon, 9999958));

      rig.notified = 0;
      expect(await rig.account.markAwayShown(), isTrue);
      expect(rig.account.awaySummary, isNull);
      expect(rig.account.awayPending, isFalse);
      expect(rig.notified, 1);
      expect(rig.mark, (noon + 2 * _hour, 9997318));
      expect(await rig.account.markAwayShown(), isFalse);
    });

    test('it comes again after a restart, but not once it was seen', () async {
      final rig = await left(falling(_hour));
      rig.now = noon + 2 * _hour;
      await rig.resume();
      expect(rig.account.awaySummary, isNotNull);

      // The app dies: no pause, and nothing of the first run is left.
      final second = await rig.restart();
      final summary = second.awaySummary!;
      expect(second.appliedEvents, isEmpty);
      expect((summary.sinceMs, summary.untilMs), (noon, noon + 2 * _hour));
      expect((summary.beforeKurus, summary.afterKurus), (9999958, 9997318));
      expect(events(summary), ['3600 stop 1 triggered: 10 at 3950']);
      expect(await second.markAwayShown(), isTrue);

      final third = await rig.restart();
      expect(third.awaySummary, isNull);
      expect(third.awayPending, isFalse);
    });

    test('a new player and one who has just updated get none', () async {
      final rig = _Rig(market: _market(hours: 12));
      await rig.start();
      expect(rig.mark, (null, null));
      expect(rig.account.awaySummary, isNull);
      expect(rig.account.awayPending, isFalse);
      await rig.tickAt(noon + 30000);
      await rig.pause();
      expect(rig.mark, (noon + 30000, 10000000));
    });

    test('8 hours without an event: a window', () async {
      final rig = _Rig(market: _market(hours: 12));
      await rig.start();
      await rig.pause();
      rig.now = noon + 8 * _hour;
      await rig.resume();
      expect(rig.account.awaySummary!.presentation, AwayPresentation.window);
      expect(rig.account.awaySummary!.events, isEmpty);
    });

    test('10 seconds less: nothing, and the next absence counts anew',
        () async {
      final rig = _Rig(market: _market(hours: 12));
      await rig.start();
      await rig.pause();
      rig.now = noon + 8 * _hour - 10000;
      await rig.resume();
      expect(rig.account.awaySummary, isNull);
      expect(rig.account.awayPending, isFalse);
      await rig.pause();
      expect(rig.mark, (noon + 8 * _hour - 10000, 10000000));
    });

    test('the last seconds count although the cursor hardly lags', () async {
      final rig = await left(falling(10000));
      rig.now = noon + 50000;
      await rig.resume();
      expect(rig.account.awaySummary!.presentation, AwayPresentation.notice);
      expect(rig.account.awaySummary!.untilMs, noon + 50000);

      final still = _Rig();
      await still.start();
      await still.pause();
      still.now = noon + 50000;
      await still.resume();
      expect(still.cursor(), noon + 50000);
    });

    test('leaving again before it was seen keeps the time of leaving',
        () async {
      final rig = await left(falling(_hour));
      rig.now = noon + 2 * _hour;
      await rig.resume();
      await rig.pause();
      expect(rig.mark, (noon, 9999958));
      expect(rig.account.awayPending, isTrue);
      rig.now = noon + 3 * _hour;
      await rig.resume();
      final summary = rig.account.awaySummary!;
      expect((summary.sinceMs, summary.untilMs), (noon, noon + 3 * _hour));
      expect(summary.events, hasLength(1));
    });

    test('leaving while the refresh still runs keeps it too', () async {
      final rig = await left(falling(_hour));
      rig.now = noon + 2 * _hour;
      final gate = rig.source.refreshGate = Completer<RefreshResult>();
      await rig.resume();
      expect(rig.account.awayPending, isTrue);
      expect(rig.account.awaySummary, isNull);
      await rig.pause();
      gate.complete(RefreshResult.unchanged);
      await pumpEventQueue();
      await rig.account.idle;
      expect(rig.account.awaySummary, isNull);
      expect(rig.mark, (noon, 9999958));

      rig.source.refreshGate = null;
      await rig.resume();
      expect(rig.account.awaySummary!.sinceMs, noon);
      expect(rig.account.awaySummary!.events, hasLength(1));
    });

    test('leaving while the events are being applied keeps it too', () async {
      final rig = await left(falling(_hour));
      rig.now = noon + 2 * _hour;
      final gate = rig.source.refreshGate = Completer<RefreshResult>();
      await rig.resume();
      final hold = rig.faults.gate = Completer<void>();
      gate.complete(RefreshResult.unchanged);
      await pumpEventQueue(); // the catch-up has begun
      _appState(AppLifecycleState.paused);
      rig.faults.gate = null;
      hold.complete();
      await rig.account.idle;
      expect(rig.count('trades'), 2);
      expect(rig.account.awaySummary, isNull);
      expect(rig.mark, (noon, 9999958));

      rig.source.refreshGate = null;
      await rig.resume();
      expect(events(rig.account.awaySummary),
          ['3600 stop 1 triggered: 10 at 3950']);
    });

    test('leaving while the summary is being read: the next one has it all',
        () async {
      final rig = await left(_market(hours: 12, c1: {
        for (var i = 360; i < 12 * 360; i++) i: 3950,
      }, dividends: [
        dividend(noon + 30 * _minute, 85),
      ]));
      rig.now = noon + 45 * _minute;
      final hold = rig.faults.gate = Completer<void>();
      rig.faults.gateWhere = 'FROM "dividend_payouts"';
      _appState(AppLifecycleState.resumed);
      await pumpEventQueue();
      expect(rig.cursor(), noon + 45 * _minute);
      _appState(AppLifecycleState.paused);
      rig.faults.gate = null;
      hold.complete();
      await rig.account.idle;
      expect(rig.account.awaySummary, isNull);
      expect(rig.mark, (noon, 9999958));

      rig.now = noon + 2 * _hour;
      await rig.resume();
      expect(events(rig.account.awaySummary), [
        '3600 stop 1 triggered: 10 at 3950',
        '1800 C1 pays 10 x 85 = 850',
      ]);
    });

    test('a resume that overtakes the pause: the time counts from the pause',
        () async {
      final rig = _Rig(market: _market(hours: 12));
      await rig.start();
      final hold = rig.faults.gate = Completer<void>();
      final order = rig.buy(10);
      await pumpEventQueue();
      _appState(AppLifecycleState.paused);
      rig.now = noon + 9 * _hour;
      _appState(AppLifecycleState.resumed);
      await pumpEventQueue();
      rig.faults.gate = null;
      hold.complete();
      await order;
      await rig.account.idle;
      expect(rig.account.awaySummary!.sinceMs, noon);
      expect(rig.account.awaySummary!.untilMs, noon + 9 * _hour);
    });

    test('a resume that overtakes the pause loses nothing', () async {
      final rig = _Rig(market: falling(_hour));
      await rig.start();
      await rig.buy(10);
      await rig.stop(10, 4000);
      // An order holds the queue from before the pause until the player is back
      // and the clock has been checked.
      final hold = rig.faults.gate = Completer<void>();
      final order = rig.buy(1, id: 'running');
      await pumpEventQueue();
      _appState(AppLifecycleState.paused);
      rig.now = noon + 2 * _hour;
      _appState(AppLifecycleState.resumed);
      await pumpEventQueue();
      rig.faults.gate = null;
      hold.complete();
      expect(await order, isA<OrderDone>());
      await rig.account.idle;
      expect(rig.cursor(), noon + 2 * _hour);
      final summary = rig.account.awaySummary!;
      expect(summary.sinceMs, noon);
      expect(events(summary), ['3600 stop 1 triggered: 10 at 3950']);
    });

    test('an event of the last seconds before leaving is still told', () async {
      // It is applied when the player is already gone.
      final rig = _Rig(market: falling(30000));
      await rig.start();
      await rig.buy(10);
      await rig.stop(10, 4000);
      await rig.tickAt(noon + 20000);
      rig.now = noon + 35000;
      await rig.pause();
      expect(rig.events, hasLength(1));
      expect(rig.mark, (noon, 9999958));

      final next = await rig.restart(at: noon + 2 * _hour);
      expect(events(next.awaySummary), ['30 stop 1 triggered: 10 at 3950']);
    });

    test('also if the queue applied it between the pause and its turn',
        () async {
      final rig = _Rig(market: falling(30000));
      await rig.start();
      await rig.buy(10);
      await rig.stop(10, 4000);
      rig.now = noon + 35000;
      final hold = rig.faults.gate = Completer<void>();
      final order = rig.buy(1, id: 'running');
      await pumpEventQueue();
      _appState(AppLifecycleState.paused);
      rig.faults.gate = null;
      hold.complete();
      expect(await order, isA<OrderDone>());
      await rig.account.idle;
      expect(rig.events, hasLength(1));
      expect(rig.mark, (noon, 9999958));
    });

    test('the first time of leaving is stored without the server too',
        () async {
      final rig = _Rig(results: [const RefreshResult.failed('offline')]);
      await rig.start();
      await rig.pause();
      expect(rig.mark, (noon, 10000000));
    });

    test('an event seen while playing is not told again', () async {
      final rig = _Rig(market: falling(30000));
      await rig.start();
      await rig.buy(10);
      await rig.stop(10, 4000);
      await rig.tickAt(noon + 30000);
      expect(rig.events, hasLength(1));
      expect(rig.notices, ['30 stop 1 triggered: 10 at 3950']);
      rig.account.markNoticeShown(rig.account.notices.single);
      expect(rig.notices, isEmpty);
      await rig.pause();
      expect(rig.mark, (noon + 30000, 9997318));
      rig.now = noon + 9 * _hour;
      await rig.resume();
      expect(rig.account.awaySummary!.events, isEmpty);
    });

    test('an event whose notice was not shown does not count as told',
        () async {
      final rig = _Rig(market: falling(30000));
      await rig.start();
      await rig.buy(10);
      await rig.stop(10, 4000);
      await rig.tickAt(noon + 30000);
      // It waits behind an open sheet; the player leaves and the app dies.
      expect(rig.notices, ['30 stop 1 triggered: 10 at 3950']);
      await rig.pause();
      expect(rig.mark, (noon, 9999958));
      final next = await rig.restart(at: noon + 2 * _hour);
      expect(events(next.awaySummary), ['30 stop 1 triggered: 10 at 3950']);
    });

    test('the summary has only the events whose notice was not shown',
        () async {
      final rig = _Rig(
          market: _market(hours: 12, c1: {
        for (var i = 3; i < 12 * 360; i++) i: 3950,
      }, dividends: [
        dividend(noon + 20000, 85),
      ]));
      await rig.start();
      await rig.buy(10);
      await rig.stop(10, 4000);
      await rig.tickAt(noon + 30000);
      expect(rig.notices,
          ['20 C1 pays 10 x 85 = 850', '30 stop 1 triggered: 10 at 3950']);
      rig.account.markNoticeShown(rig.account.notices.first);
      await rig.pause();
      rig.now = noon + 50000;
      await rig.resume();
      final summary = rig.account.awaySummary;
      expect(events(summary), ['30 stop 1 triggered: 10 at 3950']);
      expect(summary!.presentation, AwayPresentation.notice);
      expect(rig.notices, isEmpty); // not there as well
    });

    test('a dividend of 0 is not worth a notice', () async {
      final rig = _Rig(market: _market(dividends: [dividend(noon + 20000, 0)]));
      await rig.start();
      await rig.buy(10);
      await rig.tickAt(noon + 20000);
      expect(rig.events, hasLength(1));
      expect(rig.notices, isEmpty);
    });

    /// 20 shares and a stop for 10 of them; the player has left at [noon].
    Future<_Rig> leftWithMore(MarketSnapshot market) async {
      final rig = _Rig(market: market);
      await rig.start();
      await rig.buy(20);
      await rig.stop(10, 4000);
      await rig.pause();
      return rig;
    }

    void offline(_Rig rig) => rig.source.results
      ..clear()
      ..add(const RefreshResult.failed('offline'));

    Future<void> online(_Rig rig) async {
      rig.source.results
        ..clear()
        ..add(RefreshResult.updated);
      await rig.market.refreshNow();
      await rig.account.idle;
    }

    test('published data that has ended: it waits, and nothing waits for it',
        () async {
      final rig = await leftWithMore(_market(hours: 1));
      rig.now = noon + 2 * _hour;
      await rig.resume();
      expect(rig.account.tradeBlock(rig.now), TradeBlock.dataEnded);
      expect(rig.account.awaySummary, isNull);
      expect(rig.account.awayPending, isFalse);
      await rig.pause();
      expect(rig.mark, (noon, 9999916));

      await rig.resume();
      rig
        ..source.cached = _market(hours: 12, c1: {
          for (var i = 360; i < 12 * 360; i++) i: 3950,
        }, dividends: [
          dividend(noon + 150 * _minute, 85),
        ])
        ..now = noon + 3 * _hour;
      await online(rig);
      final summary = rig.account.awaySummary!;
      expect((summary.sinceMs, summary.untilMs), (noon, noon + 2 * _hour));
      expect(events(summary), ['3600 stop 1 triggered: 10 at 3950']);
      // 99,157.16 + 394.60 in cash, 395.00 in shares; not yet the dividend.
      expect((summary.beforeKurus, summary.afterKurus), (9999916, 9994676));
      expect(rig.notices, ['9000 C1 pays 10 x 85 = 850']);
    });

    test('missing prices: the same', () async {
      final rig = await leftWithMore(_market(hours: 1));
      final holed = handSnapshot(windows: [
        ticksFrom(noon, {'C1': List.filled(360, 4210)}),
        ticksFrom(noon + 2 * _hour, {'C1': List.filled(3600, 3950)}),
      ]);
      rig
        ..source.cached = holed
        ..source.results.add(RefreshResult.updated)
        ..now = noon + 3 * _hour;
      await rig.resume();
      expect(rig.account.tradeBlock(rig.now), TradeBlock.pricesMissing);
      expect(rig.account.awaySummary, isNull);
      expect(rig.account.awayPending, isFalse);

      rig
        ..source.cached = falling(90 * _minute)
        ..now = noon + 4 * _hour;
      await online(rig);
      final summary = rig.account.awaySummary!;
      expect((summary.sinceMs, summary.untilMs), (noon, noon + 3 * _hour));
      expect(events(summary), ['5400 stop 1 triggered: 10 at 3950']);
    });

    test('an offline return: the summary ends at it, notices tell the rest',
        () async {
      final rig = await leftWithMore(_market(hours: 12, c1: {
        for (var i = 360; i < 12 * 360; i++) i: 3950,
      }, dividends: [
        dividend(noon + 150 * _minute, 85),
      ]));
      offline(rig);
      rig.now = noon + 2 * _hour;
      await rig.resume();
      expect(rig.account.awaySummary, isNull);
      expect(rig.notices, isEmpty);
      await rig.tickAt(noon + 150 * _minute);
      expect(rig.notices, ['9000 C1 pays 10 x 85 = 850']);
      rig.account.markNoticeShown(rig.account.notices.single);

      rig.now = noon + 3 * _hour;
      await online(rig);
      final summary = rig.account.awaySummary!;
      expect((summary.sinceMs, summary.untilMs), (noon, noon + 2 * _hour));
      expect(events(summary), ['3600 stop 1 triggered: 10 at 3950']);
      expect((summary.beforeKurus, summary.afterKurus), (9999916, 9994676));
      expect(rig.notices, isEmpty);
      expect(await rig.account.markAwayShown(), isTrue);
      expect(rig.mark, (noon + 2 * _hour, 9994676));
      await rig.pause();
      expect(rig.mark, (noon + 3 * _hour, 9995526));
    });

    test('with a device clock that is behind, up to the real return', () async {
      final rig = await leftWithMore(_market(hours: 12, c1: {
        for (var i = 360; i < 12 * 360; i++) i: 3950,
      }, dividends: [
        dividend(noon + 125 * _minute, 85),
      ]));
      offline(rig);
      rig
        ..source.clock.offsetMs = -90 * _minute
        ..now = noon + 2 * _hour;
      await rig.resume();
      expect(rig.cursor(), noon + 30 * _minute);
      rig
        ..source.clock.offsetMs = 0
        ..now = noon + 130 * _minute;
      await online(rig);
      final summary = rig.account.awaySummary!;
      expect((summary.sinceMs, summary.untilMs), (noon, noon + 2 * _hour));
      expect(events(summary), ['3600 stop 1 triggered: 10 at 3950']);
      expect(rig.notices, ['7500 C1 pays 10 x 85 = 850']);
    });

    test('what a notice has told is not in a later summary', () async {
      final rig = await leftWithMore(_market(hours: 12, c1: {
        for (var i = 360; i < 12 * 360; i++) i: 3950,
      }, dividends: [
        dividend(noon + 150 * _minute, 85),
      ]));
      offline(rig);
      rig.now = noon + 2 * _hour;
      await rig.resume();
      await rig.tickAt(noon + 150 * _minute);
      rig.account.markNoticeShown(rig.account.notices.single);
      await rig.pause();
      expect(rig.mark, (noon, 9999916));
      rig
        ..source.results.clear()
        ..source.results.add(RefreshResult.unchanged)
        ..now = noon + 4 * _hour;
      await rig.resume();
      expect(rig.account.awaySummary!.untilMs, noon + 4 * _hour);
      expect(events(rig.account.awaySummary),
          ['3600 stop 1 triggered: 10 at 3950']);
    });

    test('killed after one of two notices: the next summary has the other',
        () async {
      final rig = _Rig(
          market: _market(hours: 12, c1: {
        for (var i = 3; i < 12 * 360; i++) i: 3950,
      }, dividends: [
        dividend(noon + 20000, 85),
      ]));
      await rig.start();
      await rig.buy(10);
      await rig.stop(10, 4000);
      await rig.tickAt(noon + 30000);
      expect(rig.notices, hasLength(2));
      rig.account.markNoticeShown(rig.account.notices.first);
      await rig.pause();
      final next = await rig.restart(at: noon + 2 * _hour);
      expect(events(next.awaySummary), ['30 stop 1 triggered: 10 at 3950']);
    });

    /// An offline return after 2 hours, the sale at 3 hours told by a notice,
    /// 100 shares bought, left after 6 hours, killed, online 10 minutes later.
    Future<AccountController> killedAfterPlay(
        {List<DividendRecord> dividends = const []}) async {
      final rig = await leftWithMore(_market(hours: 12, c1: {
        for (var i = 3 * 360; i < 12 * 360; i++) i: 3950,
      }, dividends: dividends));
      offline(rig);
      rig.now = noon + 2 * _hour;
      await rig.resume();
      await rig.tickAt(noon + 3 * _hour);
      expect(rig.notices, ['10800 stop 1 triggered: 10 at 3950']);
      rig.account.markNoticeShown(rig.account.notices.single);
      expect(await rig.buy(100, id: 'more'), isA<OrderDone>());
      await rig.tickAt(noon + 6 * _hour);
      await rig.pause();
      rig.source.results
        ..clear()
        ..add(RefreshResult.unchanged);
      return rig.restart(at: noon + 6 * _hour + 10 * _minute);
    }

    test('killed after an offline visit: what was told is not repeated',
        () async {
      final next = await killedAfterPlay();
      expect(next.awaySummary, isNull);
      expect(next.awayPending, isFalse);
    });

    test('what was not told comes, without a time or a change of the total',
        () async {
      final next =
          await killedAfterPlay(dividends: [dividend(noon + 5 * _hour, 85)]);
      final summary = next.awaySummary!;
      expect(events(summary), ['18000 C1 pays 110 x 85 = 9350']);
      expect(summary.presentation, AwayPresentation.window);
      expect(summary.awayMs, isNull);
      expect(summary.differenceKurus, isNull);
    });

    test('two absences without an order between them: the change is known',
        () async {
      final rig = await left(falling(_hour));
      offline(rig);
      rig.now = noon + 2 * _hour;
      await rig.resume();
      await rig.pause();
      rig
        ..now = noon + 3 * _hour
        ..source.results.clear()
        ..source.results.add(RefreshResult.unchanged);
      await rig.resume();
      final summary = rig.account.awaySummary!;
      expect(summary.awayMs, isNull);
      expect(summary.differenceKurus, -2640);
    });

    test('killed while playing: the own order is no change while away',
        () async {
      final rig = await left(_market(hours: 12));
      rig.now = noon + _minute;
      await rig.resume();
      expect(await rig.buy(10, id: 'more'), isA<OrderDone>());
      final next = await rig.restart(at: noon + 9 * _hour);
      final summary = next.awaySummary!;
      expect(summary.awayMs, isNull);
      expect(summary.differenceKurus, isNull);
    });

    test('the time away counts from the leaving, not from an unshown notice',
        () async {
      for (final (minutes, presentation) in [
        (1, AwayPresentation.notice),
        (180, AwayPresentation.window),
      ]) {
        final rig = _Rig(market: falling(30000));
        await rig.start();
        await rig.buy(10);
        await rig.stop(10, 4000);
        await rig.tickAt(noon + 30000); // it waits behind an open sheet
        await rig.tickAt(noon + 2 * _hour);
        await rig.pause();
        rig.now = noon + 2 * _hour + minutes * _minute;
        await rig.resume();
        final summary = rig.account.awaySummary!;
        expect(events(summary), ['30 stop 1 triggered: 10 at 3950']);
        expect(summary.awayMs, minutes * 60000);
        expect(summary.presentation, presentation);
        // The rest of it was before the leaving.
        expect(summary.differenceKurus, isNull);
      }
    });

    test('a full disk: a told notice is not told again in this run', () async {
      final rig = _Rig(market: falling(30000));
      await rig.start();
      await rig.buy(10);
      await rig.stop(10, 4000);
      await rig.tickAt(noon + 30000);
      rig.faults
        ..failWhere = 'settings'
        ..failWhereWith = _diskFull;
      rig.account.markNoticeShown(rig.account.notices.single);
      await rig.account.idle;
      expect(rig.notices, isEmpty);
      expect(rig.account.canTrade(rig.now), isTrue);
      await rig.pause(); // the leaving cannot be stored either
      rig.faults.failWhere = null;
      rig.now = noon + 2 * _hour;
      await rig.resume();
      expect(rig.account.awaySummary, isNull);
      expect(rig.account.awayPending, isFalse);
    });

    test('a second pause does not replace the first one that still waits',
        () async {
      final rig = _Rig(market: falling(_hour));
      await rig.start();
      await rig.buy(10);
      await rig.stop(10, 4000);
      await rig.pause();
      await rig.resume();
      await rig.tickAt(noon + 10 * _minute);
      final hold = rig.faults.gate = Completer<void>();
      final order = rig.buy(1, id: 'running');
      await pumpEventQueue();
      _appState(AppLifecycleState.paused);
      rig.now = noon + 2 * _hour;
      _appState(AppLifecycleState.resumed);
      await pumpEventQueue(); // the clock has been checked
      _appState(AppLifecycleState.paused);
      rig.faults.gate = null;
      hold.complete();
      expect(await order, isA<OrderDone>());
      await rig.account.idle;
      expect(rig.mark, (noon + 10 * _minute, 9999954));

      rig.now = noon + 3 * _hour;
      await rig.resume();
      expect(rig.account.awaySummary!.sinceMs, noon + 10 * _minute);
      expect(events(rig.account.awaySummary),
          ['3600 stop 1 triggered: 10 at 3950']);
    });

    test('seen during the refresh of the next return: the rest comes', () async {
      final rig = await left(_market(hours: 12, c1: {
        for (var i = 360; i < 12 * 360; i++) i: 3950,
      }, dividends: [
        dividend(noon + 30 * _minute, 85),
      ]));
      rig.now = noon + 45 * _minute;
      await rig.resume();
      expect(events(rig.account.awaySummary), ['1800 C1 pays 10 x 85 = 850']);

      // Its window is open while the player leaves and returns.
      await rig.pause();
      rig.now = noon + 2 * _hour;
      final gate = rig.source.refreshGate = Completer<RefreshResult>();
      await rig.resume();
      expect(await rig.account.markAwayShown(), isTrue);
      expect(rig.mark, (noon + 45 * _minute, 10000808));
      expect(rig.account.awayPending, isTrue);
      gate.complete(RefreshResult.unchanged);
      await pumpEventQueue();
      await rig.account.idle;
      expect(events(rig.account.awaySummary),
          ['3600 stop 1 triggered: 10 at 3950']);
    });

    test('and also when the new summary is made before that is stored',
        () async {
      final rig = await left(_market(hours: 12, c1: {
        for (var i = 360; i < 12 * 360; i++) i: 3950,
      }, dividends: [
        dividend(noon + 30 * _minute, 85),
      ]));
      rig.now = noon + 45 * _minute;
      await rig.resume();
      await rig.pause();
      rig.now = noon + 2 * _hour;
      final gate = rig.source.refreshGate = Completer<RefreshResult>();
      await rig.resume();
      final hold = rig.faults.gate = Completer<void>();
      gate.complete(RefreshResult.unchanged);
      await pumpEventQueue(); // the catch-up has begun
      final marked = rig.account.markAwayShown();
      rig.faults.gate = null;
      hold.complete();
      expect(await marked, isTrue);
      await rig.account.idle;
      expect(events(rig.account.awaySummary),
          ['3600 stop 1 triggered: 10 at 3950']);
      expect(rig.mark, (noon + 45 * _minute, 10000808));
    });

    test('the device clock 30 days ahead: the real time counts', () async {
      final rig = await left(falling(_hour));
      final gate = rig.source.refreshGate = Completer<RefreshResult>();
      final restarted = rig.restart(at: noon + (30 * 24 + 2) * _hour);
      await pumpEventQueue();
      expect(rig.cursor(), noon);
      // The refresh corrects the clock: 2 hours have passed.
      rig.source.clock.offsetMs = -30 * 24 * _hour;
      gate.complete(RefreshResult.unchanged);
      final summary = (await restarted).awaySummary!;
      expect((summary.sinceMs, summary.untilMs), (noon, noon + 2 * _hour));
    });

    test('without the server it waits, and leaving does not lose it', () async {
      final rig = await left(falling(_hour));
      rig.source.results
        ..clear()
        ..add(const RefreshResult.failed('offline'));
      final next = await rig.restart(at: noon + 30 * 24 * _hour);
      expect(rig.count('trades'), 2); // the sale is in the ledger
      expect(next.awaySummary, isNull);
      expect(next.awayPending, isFalse);
      _appState(AppLifecycleState.paused);
      await next.idle;
      expect(rig.mark, (noon, 9999958));

      // Back with the right clock, and then with a connection.
      rig.now = noon + 3 * _hour;
      _appState(AppLifecycleState.resumed);
      await pumpEventQueue();
      await next.idle;
      expect(next.awaySummary, isNull);
      expect(next.awayPending, isFalse);
      rig.source.results
        ..clear()
        ..add(RefreshResult.unchanged);
      await rig.current.refreshNow();
      await next.idle;
      expect(events(next.awaySummary), ['3600 stop 1 triggered: 10 at 3950']);
    });

    test('listeners hear that an offline return waits for nothing', () async {
      final rig = await left(_market());
      rig.source.results
        ..clear()
        ..add(const RefreshResult.failed('offline'));
      final seen = <bool>[];
      rig.account.addListener(() => seen.add(rig.account.awayPending));
      await rig.resume();
      expect(seen.last, isFalse);
    });

    test('pending ends without any market data', () async {
      final rig = _Rig(results: [const RefreshResult.failed('offline')]);
      rig.source.cached = null;
      expect(rig.account.awayPending, isTrue);
      await rig.start();
      expect(rig.account.awayPending, isFalse);
    });

    test('a stock without a price: no total, but the events', () async {
      final rig = await left(_market(
          hours: 12, dividends: [dividend(noon + 30 * _minute, 85)]));
      await rig.resume();
      await rig.account.cancelStop(1);
      await rig.pause();
      rig
        ..source.cached = handSnapshot(windows: [
          ticksFrom(noon, {'C2': List.filled(4320, 100)}),
        ], dividends: [
          dividend(noon + 30 * _minute, 85)
        ])
        ..source.results.add(RefreshResult.updated)
        ..now = noon + 2 * _hour;
      await rig.resume();
      final summary = rig.account.awaySummary!;
      expect((summary.beforeKurus, summary.afterKurus), (9999958, null));
      expect(events(summary), ['1800 C1 pays 10 x 85 = 850']);
      expect(await rig.account.markAwayShown(), isTrue);
      expect(rig.mark, (noon + 2 * _hour, null));
    });

    NewsItem news(String id, int timeMs) => NewsItem(
        id: id,
        timeMs: timeMs,
        kind: 'major',
        templateId: 't',
        companyId: 'C1',
        sectorId: null,
        params: const {},
        followUpOf: null);

    test('news of what was sold, none that is not out yet', () async {
      final prices = [for (var i = 0; i < 4320; i++) i < 360 ? 4210 : 3950];
      final rig = await left(handSnapshot(windows: [
        ticksFrom(noon, {'C1': prices})
      ], news: [
        news('old', noon - 10000),
        news('out', noon + _hour),
        news('future', noon + 3 * _hour),
      ]));
      rig.now = noon + 2 * _hour;
      await rig.resume();
      expect([for (final n in rig.account.awaySummary!.news) n.id], ['out']);
    });

    test('nor when a wrong clock has moved the cursor ahead', () async {
      final rig = await left(handSnapshot(windows: [
        ticksFrom(noon, {'C1': List.filled(4320, 4210)})
      ], news: [
        news('out', noon + _hour),
        news('future', noon + 3 * _hour),
      ]));
      rig.source.results
        ..clear()
        ..add(const RefreshResult.failed('offline'));
      rig.now = noon + 10 * _hour;
      await rig.resume();
      expect(rig.cursor(), noon + 10 * _hour);

      rig.source.clock.offsetMs = -8 * _hour;
      rig.source.results
        ..clear()
        ..add(RefreshResult.unchanged);
      await rig.market.refreshNow();
      await rig.account.idle;
      expect(rig.account.status, AccountStatus.clockBehind);
      final summary = rig.account.awaySummary!;
      expect(summary.untilMs, noon + 10 * _hour);
      expect([for (final n in summary.news) n.id], ['out']);
    });

    test('with the new level, all in one notification', () async {
      final rig = _Rig(market: _threeGoodDays(), level: 1);
      await rig.start();
      await rig.buy(1000);
      for (final id in _lessons) {
        await rig.account.completeLesson(id);
      }
      await rig.pause();
      rig.now = _close3 + 60000;
      final levels = <(int, int?, bool)>[];
      rig.account.addListener(() => levels.add((
            rig.account.progress!.level,
            rig.account.awaySummary?.newLevel,
            rig.account.awayPending
          )));
      await rig.resume();
      expect(levels, [(1, null, true), (2, 2, false)]);
    });

    test('a full disk keeps the summary; it can be marked later', () async {
      final rig = await left(falling(_hour));
      rig.now = noon + 2 * _hour;
      await rig.resume();
      rig.faults
        ..failWhere = 'settings'
        ..failWhereWith = _diskFull;
      expect(await rig.account.markAwayShown(), isFalse);
      expect(rig.account.awaySummary, isNotNull);
      expect(rig.account.canTrade(rig.now), isTrue);
      rig.faults.failWhere = null;
      expect(await rig.account.markAwayShown(), isTrue);
      expect(rig.account.awaySummary, isNull);
    });

    test('a summary that cannot be read is tried at the next tick', () async {
      final rig = await left(falling(_hour));
      rig.faults
        ..failWhere = 'FROM "dividend_payouts"'
        ..failWhereWith = _diskFull;
      rig.now = noon + 2 * _hour;
      await rig.resume();
      expect(rig.account.awaySummary, isNull);
      expect(rig.account.awayPending, isTrue);
      expect(rig.account.canTrade(rig.now), isTrue);
      rig.faults.failWhere = null;
      await rig.tickAt(noon + 2 * _hour + 10000);
      expect(rig.account.awaySummary!.events, hasLength(1));
    });

    test('damage that only the summary meets closes trading', () async {
      final rig = await left(falling(_hour));
      rig.faults
        ..failWhere = 'FROM "dividend_payouts"'
        ..failWhereWith = _corrupt;
      rig.now = noon + 2 * _hour;
      await rig.resume();
      expect(rig.account.tradeBlock(rig.now), TradeBlock.ledgerDamaged);
      expect(rig.account.awaySummary, isNull);
      expect(rig.account.awayPending, isFalse);
      expect(rig.reported, hasLength(1));
      rig.reported.clear();

      // It was a single false error: the summary is not lost.
      rig.faults.failWhere = null;
      expect(await rig.account.startOver(), StartOver.kept);
      await rig.account.idle;
      expect(events(rig.account.awaySummary),
          ['3600 stop 1 triggered: 10 at 3950']);
    });

    test('and so does damage that only storing the leaving meets', () async {
      final rig = _Rig();
      await rig.start();
      rig.faults
        ..failWhere = 'settings'
        ..failWhereWith = _corrupt;
      await rig.pause();
      expect(rig.account.tradeBlock(noon), TradeBlock.ledgerDamaged);
      expect(rig.reported, hasLength(1));
      rig.reported.clear();
      rig.faults.failWhere = null;
      rig.spoil();
      await rig.resume();
      expect(rig.account.tradeBlock(noon), TradeBlock.ledgerDamaged);
      expect(await rig.account.startOver(), StartOver.startedOver);
      expect(rig.account.canTrade(noon), isTrue);
    });

    for (final (name, code) in [('full', 13), ('busy', 5)]) {
      test('a $name disk while leaving leaves trading open', () async {
        final rig = _Rig();
        await rig.start();
        rig.faults
          ..failWhere = 'settings'
          ..failWhereWith =
              SqliteException(extendedResultCode: code, message: name);
        await rig.pause();
        expect(rig.mark, (null, null));
        rig.faults.failWhere = null;
        await rig.resume();
        expect(rig.account.canTrade(noon), isTrue);
      });
    }

    test('a bug in it is reported once, holds nothing up and loses nothing',
        () async {
      final rig = await left(falling(_hour));
      rig.faults
        ..failWhere = 'FROM "dividend_payouts"'
        ..failWhereWith = StateError('bug');
      rig.now = noon + 2 * _hour;
      await rig.resume();
      await rig.tickAt(noon + 2 * _hour + 10000);
      expect(rig.account.awayPending, isFalse);
      expect(rig.account.canTrade(rig.now), isTrue);
      expect(rig.reported.map((e) => '$e'), ['Bad state: bug']);
      rig.reported.clear();
      await rig.pause();
      expect(rig.mark, (noon, 9999958));
      rig.faults.failWhere = null;
      await rig.resume();
      expect(rig.account.awaySummary!.events, hasLength(1));
    });
  });

  group('failures', () {
    test('a full disk closes trading until a tick finds room', () async {
      final rig = _Rig();
      await rig.start();
      rig
        ..notified = 0
        ..faults.failWith = _diskFull;
      expect(await rig.buy(10), rejectedWith(TradeError.storage));
      expect(rig.account.status, AccountStatus.storageError);
      expect(rig.account.tradeBlock(noon), TradeBlock.storage);
      expect(rig.account.account!.cashKurus, 10000000);
      await rig.tickAt(noon + 10000);
      expect(rig.account.status, AccountStatus.storageError);
      expect(rig.notified, 1);

      rig.faults.failWith = null;
      await rig.tickAt(noon + 20000);
      expect(rig.account.status, AccountStatus.ready);
      expect(rig.notified, 2);
      expect(await rig.buy(10), isA<OrderDone>());
      expect(rig.account.account!.cashKurus, 9957858);
      expect(rig.reported, isEmpty);
    });

    test('a failed open is retried at the next tick', () async {
      final rig = _Rig()..openError = const FileSystemException('no space');
      await rig.start();
      expect(rig.account.status, AccountStatus.storageError);
      expect(await rig.buy(1), rejectedWith(TradeError.storage));
      rig.openError = null;
      await rig.tickAt(noon + 10000);
      expect(rig.account.status, AccountStatus.ready);
      expect(rig.account.account!.cashKurus, 10000000);
    });

    test('an open that takes too long frees the queue and is closed later',
        () async {
      final rig = _Rig(openTimeout: Duration.zero);
      final gate = rig.openGate = Completer<void>();
      rig.account.start();
      await rig.market.start();
      expect(await rig.buy(1), rejectedWith(TradeError.storage));
      expect(rig.account.tradeBlock(noon), TradeBlock.storage);
      // Never two connections: the first may still be migrating the file.
      await rig.tickAt(noon + 10000);
      expect(rig.openAttempts, 1);
      expect(rig.account.status, AccountStatus.storageError);

      gate.complete();
      await pumpEventQueue();
      expect((rig.opened, rig.closed), (1, 1));
      await rig.tickAt(noon + 20000);
      expect((rig.opened, rig.closed), (2, 1));
      expect(rig.account.status, AccountStatus.ready);
    });

    test('a bug is reported once and not repeated at every tick', () async {
      final rig = _Rig();
      await rig.start();
      rig.faults.failWith = StateError('bug');
      expect(await rig.buy(1), rejectedWith(TradeError.storage));
      expect(rig.account.tradeBlock(noon), TradeBlock.storage);
      rig.faults.failWith = null;
      await rig.tickAt(noon + 2 * _minute);
      expect(rig.account.status, AccountStatus.storageError);
      expect(await rig.buy(1), rejectedWith(TradeError.storage));
      expect(rig.count('trades'), 0);

      await rig.account.retry();
      expect(rig.account.status, AccountStatus.ready);
      expect((rig.opened, rig.closed), (2, 1));
      expect(await rig.buy(10), isA<OrderDone>());
      expect(rig.reported.map((e) => '$e'), ['Bad state: bug']);
      rig.reported.clear();
    });

    test('an order that was written is done even if reading it back fails',
        () async {
      final rig = _Rig();
      await rig.start();
      rig.faults.failReadsAfterTrade = true;
      expect(await rig.buy(10), isA<OrderDone>());
      expect(rig.account.status, AccountStatus.storageError);
      expect(rig.account.account!.cashKurus, 10000000);
      rig.faults.failReadsAfterTrade = false;
      await rig.tickAt(noon + 10000);
      expect(rig.account.status, AccountStatus.ready);
      expect(rig.account.account!.cashKurus, 9957858);
    });

    test('a constraint failure inside an order is reported', () async {
      final rig = _Rig();
      await rig.start();
      rig.raw.execute('CREATE TEMP TRIGGER bug BEFORE INSERT ON positions '
          "BEGIN SELECT RAISE(ABORT, 'injected'); END");
      expect(await rig.buy(1), rejectedWith(TradeError.storage));
      expect(rig.account.status, AccountStatus.storageError);
      expect(rig.count('trades'), 0);
      final text = rig.reported.single.toString();
      expect(text, contains('injected'));
      // The amounts of the order stay out of the device log.
      expect(text, contains('INSERT INTO positions'));
      expect(text, contains('VALUES (?, ?, ?, ?)'));
      expect(text, isNot(contains('parameters')));
      expect(text, isNot(contains('4214'))); // 42.10 and commission
      rig.reported.clear();
      rig.raw.execute('DROP TRIGGER bug');
    });

    test('a failure of the first opening is reported without the install id',
        () async {
      final rig = _Rig()..audit = false;
      final empty = LedgerDatabase(rig._executor());
      expect(await empty.isInitialized(), isFalse); // creates the tables
      await empty.close();
      rig.raw.execute('CREATE TEMP TRIGGER bug AFTER INSERT ON main.meta '
          "BEGIN SELECT RAISE(ABORT, 'injected'); END");
      await rig.start();
      expect(rig.account.status, AccountStatus.storageError);
      expect(rig.count('meta'), 0);
      final text = rig.reported.single.toString();
      expect(text, contains('injected'));
      expect(text, contains('INSERT INTO meta'));
      expect(text, isNot(contains('parameters')));
      expect(text, isNot(matches(RegExp('[0-9a-f]{8}-[0-9a-f]{4}-'))));
      expect(text, isNot(contains('10000000')));
      rig.reported.clear();
    });

    test('a failure to close is reported without the values too', () async {
      final rig = _Rig();
      await rig.start();
      rig.closeError = SqliteException(
          extendedResultCode: 1,
          message: 'injected',
          causingStatement: 'UPDATE meta SET install_id = ?',
          parametersToStatement: ['secret']);
      rig.dispose();
      await rig.account.idle;
      final text = rig.reported.single.toString();
      expect(text, contains('UPDATE meta SET install_id = ?'));
      expect(text, isNot(contains('secret')));
      rig.reported.clear();
    });

    test('market data that cannot be read is an error too', () async {
      final data = _BrokenSnapshot(_market());
      final rig = _Rig(market: data);
      await rig.start();
      data.broken = true;
      await rig.tickAt(noon + 10000);
      expect(rig.account.status, AccountStatus.storageError);
      expect(rig.account.account!.cashKurus, 10000000);
      data.broken = false;
      await rig.account.retry();
      expect(rig.account.status, AccountStatus.ready);
      expect(rig.reported.map((e) => '$e'), ['Bad state: broken']);
      rig.reported.clear();
    });

    test('resuming the app opens the ledger again', () async {
      final rig = _Rig()..openError = StateError('cannot be opened');
      await rig.start();
      await rig.tickAt(noon + 10000);
      expect(rig.openAttempts, 1);
      rig.openError = null;
      await rig.pause();
      expect(rig.openAttempts, 1);
      await rig.resume();
      expect(rig.account.status, AccountStatus.ready);
      expect(rig.reported, hasLength(1));
      rig.reported.clear();
    });

    test('audit findings are reported once per start and trading goes on',
        () async {
      final audit = Completer<Object?>();
      final rig = _Rig()..openAudit = audit.future;
      await rig.start();
      // Not finished yet.
      expect(rig.account.canTrade(noon), isTrue);
      expect(await rig.buy(10), isA<OrderDone>());
      expect(rig.reported, isEmpty);

      audit.complete(const LedgerAuditFindings(['A-3', 'A-13']));
      await pumpEventQueue();
      expect(rig.reported.map((e) => '$e'), ['LedgerAuditFindings([A-3, A-13])']);
      expect(rig.account.canTrade(noon), isTrue);

      // The ledger is opened again in the same run of the app.
      rig.faults.failWith = _diskFull;
      await rig.buy(1, id: 'buy-2');
      rig.faults.failWith = null;
      await rig.account.retry();
      await pumpEventQueue();
      expect(rig.opened, 2);
      expect(rig.account.canTrade(noon), isTrue);
      expect(rig.reported, hasLength(1));
      rig.reported.clear();
    });

    test('an audit that failed is reported without its values', () async {
      final rig = _Rig()
        ..openAudit = Future.value(SqliteException(
            extendedResultCode: 11,
            message: 'malformed',
            causingStatement: 'SELECT ?',
            parametersToStatement: [777001]));
      await rig.start();
      await pumpEventQueue();
      final text = rig.reported.single.toString();
      expect(text, contains('malformed'));
      expect(text, isNot(contains('777001')));
      expect(rig.account.canTrade(noon), isTrue);
      rig.reported.clear();
    });

    for (final (name, damage, reports, files) in [
      ('a clean migrated ledger', null, <String>[], ['ledger.sqlite']),
      (
        'a migrated ledger with a wrong cost',
        'UPDATE positions SET cost_basis_kurus = 25284 '
            "WHERE instrument_id = 'C1'",
        ['LedgerAuditFindings([A-13])'],
        ['ledger.sqlite', 'ledger.sqlite.backup-v1'],
      ),
    ]) {
      test('$name reports $reports', () async {
        final rig = _Rig(); // for its market; its own ledger is not opened
        final file = TempLedger.create().file;
        File('test/fixtures/ledger_v1.sqlite').copySync(file.path);
        if (damage != null) {
          final raw = sqlite3.open(file.path);
          raw.execute(damage);
          raw.close();
        }
        late LedgerDatabase ledger;
        final account = AccountController(
            market: rig.market,
            openLedger: () async => ledger = await LedgerDatabase.open(file));
        account.start();
        await rig.market.start();
        await account.idle;
        expect(account.account!.cashKurus, isPositive);
        await ledger.openAudit;
        await pumpEventQueue();
        expect(rig.reported.map((e) => '$e'), reports);
        account.dispose();
        await account.idle;
        expect([
          for (final entry in file.parent.listSync()) p.basename(entry.path)
        ]..sort(), files);
        rig.reported.clear();
      });
    }

    for (final (name, prepare, block, error, reports) in [
      (
        'a damaged file',
        (File f) => f.writeAsBytesSync(List.filled(8192, 65)),
        TradeBlock.ledgerDamaged,
        TradeError.ledgerDamaged,
        1,
      ),
      (
        'a ledger of a newer app',
        (File f) {
          final raw = sqlite3.open(f.path);
          raw.execute('CREATE TABLE later (x); PRAGMA user_version = 9');
          raw.close();
        },
        TradeBlock.appOutdated,
        TradeError.storage,
        0,
      ),
    ]) {
      test('$name stays as it is and only closes trading', () async {
        final rig = _Rig(); // for its market; its own ledger is not opened
        final file = TempLedger.create().file;
        prepare(file);
        final before = file.readAsBytesSync();
        final account = AccountController(
            market: rig.market, openLedger: () => LedgerDatabase.open(file));
        account.start();
        await rig.market.start();
        await account.idle;
        expect(account.status, AccountStatus.storageError);
        expect(account.tradeBlock(noon), block);
        expect(rig.market.status, MarketStatus.live);
        await account.retry();
        expect(
            await account.tradeStock(
                clientOrderId: 'x',
                companyId: 'C1',
                side: TradeSide.buy,
                qty: 1),
            rejectedWith(error));
        account.dispose();
        await account.idle;
        expect(file.readAsBytesSync(), before);
        expect(file.parent.listSync(), hasLength(1));
        expect(rig.reported, hasLength(reports));
        rig.reported.clear();
      });
    }

    test('a ledger on a real file is there again after a restart', () async {
      final rig = _Rig();
      final file = TempLedger.create().file;
      await rig.market.start();
      for (final cash in [9957858, 9915716]) {
        final account = AccountController(
            market: rig.market, openLedger: () => LedgerDatabase.open(file));
        account.start();
        await account.tradeStock(
            clientOrderId: 'buy-$cash',
            companyId: 'C1',
            side: TradeSide.buy,
            qty: 10);
        expect(account.account!.cashKurus, cash);
        account.dispose();
        await account.idle;
      }
    });
  });

  group('starting over', () {
    /// A ledger with trades whose first 100 bytes are gone.
    Future<File> damagedLedger() async {
      final temp = TempLedger.create();
      final db = await temp.open();
      await db.ensureInitialized(marketMs: ledgerStartMs);
      await seedLedger(db);
      await db.closeNow();
      _damage(temp.file);
      return temp.file;
    }

    final open = <AccountController>{};
    Future<void> close(AccountController account) async {
      if (!open.remove(account)) return;
      account.dispose();
      await account.idle;
    }

    AccountController onFile(_Rig rig, File file, {File Function()? moved}) {
      final account = AccountController(
          market: rig.market,
          openLedger: () => LedgerDatabase.open(file),
          archiveLedger: (reason) =>
              archiveLedger(moved?.call() ?? file, reason));
      open.add(account);
      addTearDown(() => close(account));
      return account;
    }

    /// Everything beside the ledger, directories included.
    List<String> beside(File file) => [
          for (final entry in file.parent.listSync()) p.basename(entry.path)
        ]..sort();

    test('keeps the damaged file and opens a new account at once', () async {
      final rig = _Rig(); // for its market; its own ledger is not opened
      final file = await damagedLedger();
      final first = file.readAsBytesSync();
      final account = onFile(rig, file);
      account.start();
      await rig.market.start();
      await account.idle;
      expect(account.tradeBlock(noon), TradeBlock.ledgerDamaged);
      expect(rig.reported, hasLength(1));

      File kept(int n) => File(
          p.join(file.parent.path, 'ledger-damaged-$n', 'ledger.sqlite'));
      expect(await account.startOver(), StartOver.startedOver);
      expect(account.canTrade(noon), isTrue);
      expect(account.account!.cashKurus, 10000000);
      expect(account.progress!.level, 1);
      expect(kept(1).readAsBytesSync(), first);
      expect(
          await account.tradeStock(
              clientOrderId: 'x',
              companyId: 'C1',
              side: TradeSide.buy,
              qty: 10),
          isA<OrderDone>());
      expect(account.account!.cashKurus, 9957858);

      // The new one breaks as well, after a restart of the app.
      await close(account);
      _damage(file);
      final second = file.readAsBytesSync();
      final again = onFile(rig, file);
      again.start();
      await again.idle;
      expect(await again.startOver(), StartOver.startedOver);
      expect(again.account!.cashKurus, 10000000);
      expect(kept(1).readAsBytesSync(), first);
      expect(kept(2).readAsBytesSync(), second);
      rig.reported.clear();
    });

    test('a move that failed is repeated by the next try', () async {
      final rig = _Rig();
      final file = await damagedLedger();
      final before = file.readAsBytesSync();
      var stuck = true;
      final account = onFile(rig, file, moved: () {
        if (!stuck) return file;
        // Not before the check, which opens the ledger: SQLite removes it then.
        File('${file.path}-wal').writeAsStringSync('wal');
        return StuckFile(file);
      });
      account.start();
      await rig.market.start();
      await account.idle;

      expect(await account.startOver(), StartOver.failed);
      expect(account.tradeBlock(noon), TradeBlock.ledgerDamaged);
      expect(file.readAsBytesSync(), before);
      expect(beside(file), ['ledger-damaged-1', 'ledger.sqlite']);

      stuck = false;
      expect(await account.startOver(), StartOver.startedOver);
      expect(account.account!.cashKurus, 10000000);
      final kept = p.join(file.parent.path, 'ledger-damaged-1');
      expect(File(p.join(kept, 'ledger.sqlite')).readAsBytesSync(), before);
      expect(File(p.join(kept, 'ledger.sqlite-wal')).readAsStringSync(), 'wal');
      expect(Directory(p.join(file.parent.path, 'ledger-damaged-2'))
          .existsSync(), isFalse);
      rig.reported.clear();
    });

    /// A new ledger in which the page of [name], a table or an index, is
    /// overwritten. It still opens.
    Future<File> ledgerWithout(String name) async {
      final temp = TempLedger.create();
      final db = await temp.open();
      await db.ensureInitialized(marketMs: ledgerStartMs);
      final page = await db.value(
          'SELECT rootpage FROM sqlite_master WHERE name = ?', [name]) as int;
      await db.closeNow();
      temp.file.openSync(mode: FileMode.append)
        ..setPositionSync((page - 1) * 4096)
        ..writeFromSync(List.filled(4096, 65))
        ..closeSync();
      return temp.file;
    }

    test('damage that only storing a lesson meets is a reason too', () async {
      final rig = _Rig();
      final file = await ledgerWithout('sqlite_autoindex_lesson_progress_1');
      final account = onFile(rig, file);
      account.start();
      await rig.market.start();
      await account.idle;
      expect(account.canTrade(noon), isTrue);
      final blocks = <TradeBlock?>[];
      account.addListener(() => blocks.add(account.tradeBlock(noon)));

      expect(await account.completeLesson('al-sat'), isFalse);
      expect(blocks, [TradeBlock.ledgerDamaged]);
      expect(rig.reported, hasLength(1));
      expect(await account.startOver(), StartOver.startedOver);
      expect(await account.completeLesson('al-sat'), isTrue);
      expect(account.progress!.lessonsDone.keys, ['al-sat']);
      rig.reported.clear();
    });

    test('and so is damage that only the check of the level meets', () async {
      final rig = _Rig();
      final account = onFile(rig, await ledgerWithout('level_events'));
      account.start();
      await rig.market.start();
      await account.idle;
      expect(account.account!.cashKurus, 10000000);
      expect(account.tradeBlock(noon), TradeBlock.ledgerDamaged);
      expect(rig.reported, hasLength(1));
      expect(await account.startOver(), StartOver.startedOver);
      await account.idle;
      expect(account.canTrade(noon), isTrue);
      expect(account.progress!.next, isNotNull);
      rig.reported.clear();
    });

    test('damage is remembered after a resume and new market data', () async {
      final rig = _Rig();
      await rig.start();
      rig.faults
        ..failWhere = 'INTO "trades"'
        ..failWhereWith = _corrupt;
      expect(await rig.buy(1), rejectedWith(TradeError.ledgerDamaged));
      rig.faults.failWhere = null; // it would open and work again
      rig.spoil();
      await rig.pause();
      await rig.resume();
      expect(rig.account.tradeBlock(noon), TradeBlock.ledgerDamaged);
      rig.source
        ..cached = _market(hours: 5)
        ..results.add(RefreshResult.updated);
      await rig.market.refreshNow();
      await rig.account.retry();
      expect(rig.account.tradeBlock(noon), TradeBlock.ledgerDamaged);
      expect(rig.openAttempts, 1);

      expect(await rig.account.startOver(), StartOver.startedOver);
      expect(rig.archived, hasLength(1));
      expect(rig.account.canTrade(noon), isTrue);
      rig.reported.clear();
    });

    test('a single false error on a healthy ledger costs nothing', () async {
      final rig = _Rig();
      final file = TempLedger.create().file;
      final faults = _Faults();
      final account = AccountController(
          market: rig.market,
          openLedger: () => LedgerDatabase.openWith(
              file, (e) => LedgerDatabase(e.interceptWith(faults))),
          archiveLedger: (reason) => archiveLedger(file, reason));
      open.add(account);
      addTearDown(() => close(account));
      Future<OrderResult> buy(String id, int qty) => account.tradeStock(
          clientOrderId: id, companyId: 'C1', side: TradeSide.buy, qty: qty);
      account.start();
      await rig.market.start();
      await buy('x', 10);
      await account.completeLesson('al-sat');
      faults
        ..failWhere = 'INTO "trades"'
        ..failWhereWith = _corrupt;
      expect(await buy('y', 1), rejectedWith(TradeError.ledgerDamaged));
      faults.failWhere = null;

      expect(await account.startOver(), StartOver.kept);
      expect(beside(file).where((n) => n.startsWith('ledger-')), isEmpty);
      expect(account.canTrade(noon), isTrue);
      expect(account.account!.cashKurus, 9957858);
      expect(account.movements, hasLength(1));
      expect(account.progress!.lessonsDone.keys, ['al-sat']);
      expect(await buy('y', 1), isA<OrderDone>());
      expect(account.account!.cashKurus, 9953644);
      rig.reported.clear();
    });

    test('while the app is paused a healthy ledger waits for the clock',
        () async {
      final rig = _Rig();
      await rig.start();
      await rig.buy(10);
      rig.faults
        ..failWhere = 'INTO "trades"'
        ..failWhereWith = _corrupt;
      await rig.buy(1, id: 'buy-2');
      rig.faults.failWhere = null;
      await rig.pause();
      expect(await rig.account.startOver(), StartOver.kept);
      expect(rig.account.canTrade(noon), isFalse);
      await rig.resume();
      expect(rig.account.canTrade(noon), isTrue);
      expect(rig.account.account!.cashKurus, 9957858);
      expect(rig.archived, isEmpty);
      rig.reported.clear();
    });

    test('a check that fails is no proof: the ledger is put aside', () async {
      final rig = _Rig();
      await rig.start();
      await rig.buy(10);
      rig.faults
        ..failWhere = 'INTO "trades"'
        ..failWhereWith = _corrupt;
      await rig.buy(1, id: 'buy-2');
      rig.faults
        ..failWhere = 'integrity_check'
        ..failWhereWith = StateError('no check');
      expect(await rig.account.startOver(), StartOver.startedOver);
      expect(rig.archived, [ArchiveReason.damaged]);
      expect(rig.account.account!.cashKurus, 10000000);
      rig.reported.clear();
    });

    for (final (name, code) in [('full', 13), ('failing', 10), ('busy', 5)]) {
      test('a $name disk during the check moves nothing', () async {
        final rig = _Rig();
        await rig.start();
        await rig.buy(10);
        rig.faults
          ..failWhere = 'INTO "trades"'
          ..failWhereWith = _corrupt;
        await rig.buy(1, id: 'buy-2');
        rig.faults
          ..failWhere = 'integrity_check'
          ..failWhereWith =
              SqliteException(extendedResultCode: code, message: name);
        expect(await rig.account.startOver(), StartOver.failed);
        expect(rig.archived, isEmpty);
        expect(rig.account.tradeBlock(noon), TradeBlock.ledgerDamaged);
        rig.faults.failWhere = null;
        expect(await rig.account.startOver(), StartOver.kept);
        expect(rig.account.account!.cashKurus, 9957858);
        rig.reported.clear();
      });
    }

    test('damage that the check meets as an error is damage', () async {
      final rig = _Rig()..openError = _corrupt;
      await rig.start();
      rig
        ..openError = null
        ..faults.failWhere = 'integrity_check'
        ..faults.failWhereWith = _corrupt;
      expect(await rig.account.startOver(), StartOver.startedOver);
      expect(rig.archived, hasLength(1));
      rig.reported.clear();
    });

    test('nothing is moved while the check still opens the ledger', () async {
      final rig = _Rig(openTimeout: const Duration(milliseconds: 50))
        ..openError = _corrupt;
      await rig.start();
      rig.openError = null;
      final gate = rig.openGate = Completer<void>();
      expect(await rig.account.startOver(), StartOver.failed);
      expect(rig.archived, isEmpty);
      gate.complete();
      await pumpEventQueue();
      expect(await rig.account.startOver(), StartOver.startedOver);
      expect(rig.archived, hasLength(1));
      rig.reported.clear();
    });

    test('a healthy ledger is not touched', () async {
      final rig = _Rig();
      final file = TempLedger.create().file;
      final account = onFile(rig, file);
      expect(await account.startOver(), StartOver.failed); // not even open yet
      account.start();
      await rig.market.start();
      await account.tradeStock(
          clientOrderId: 'x', companyId: 'C1', side: TradeSide.buy, qty: 10);
      await account.idle;
      final before = beside(file);
      expect(await account.startOver(), StartOver.failed);
      expect(beside(file), before);
      expect(account.account!.cashKurus, 9957858);
      expect(account.canTrade(noon), isTrue);
    });

    test('a backup of the damaged ledger is kept as a lost one', () async {
      final rig = _Rig();
      final file = await damagedLedger();
      File('${file.path}.backup-v1').writeAsStringSync('backup');
      final account = onFile(rig, file);
      account.start();
      await rig.market.start();
      expect(await account.startOver(), StartOver.startedOver);
      expect(File('${file.path}.lost-v1').readAsStringSync(), 'backup');
      expect(File('${file.path}.backup-v1').existsSync(), isFalse);
      rig.reported.clear();
    });

    for (final (name, error, block, reports) in [
      ('a full disk', _diskFull, TradeBlock.storage, 0),
      (
        'a constraint failure',
        SqliteException(extendedResultCode: 19, message: 'constraint'),
        TradeBlock.storage,
        1
      ),
      (
        'a newer ledger',
        const LedgerTooNew(found: 9, supported: 2),
        TradeBlock.appOutdated,
        0
      ),
    ]) {
      test('$name is no reason for it', () async {
        final rig = _Rig()..openError = error;
        await rig.start();
        expect(rig.account.tradeBlock(noon), block);
        expect(await rig.account.startOver(), StartOver.failed);
        expect(rig.archived, isEmpty);
        expect(rig.reported, hasLength(reports));
        rig.reported.clear();
      });
    }

    test('nothing waits for a summary after it', () async {
      final rig = _Rig()..openError = _corrupt;
      await rig.start();
      rig.openError = null;
      expect(await rig.account.startOver(), StartOver.startedOver);
      // Without a tick, for which the first tour would wait.
      expect(rig.account.awayPending, isFalse);
      expect(rig.account.awaySummary, isNull);
      rig.reported.clear();
    });

    test('nothing of the old account is left', () async {
      final rig = _Rig(
          market: _market(
              c1: {30: 3990}, dividends: [dividend(noon + 60000, 85)]));
      await rig.start();
      await rig.buy(10);
      await rig.stop(4, 4000);
      await rig.account.markPopupSeen('al-sat');
      await rig.tickAt(noon + 300000);
      expect(rig.events, hasLength(2));
      expect(rig.account.hasDividend, isTrue);

      rig.faults
        ..failWhere = 'INTO "trades"'
        ..failWhereWith = _corrupt;
      expect(await rig.buy(1, id: 'buy-2'),
          rejectedWith(TradeError.ledgerDamaged));
      expect(rig.account.tradeBlock(rig.now), TradeBlock.ledgerDamaged);
      expect(rig.account.account!.positions, isNotEmpty);
      rig.spoil();

      rig.notified = 0;
      expect(await rig.account.startOver(), StartOver.startedOver);
      expect(rig.archived, [ArchiveReason.damaged]);
      expect(rig.notified, 1);
      final account = rig.account;
      expect(account.account!.cashKurus, 10000000);
      expect(account.account!.positions, isEmpty);
      expect(account.account!.cursorMs, noon + 300000);
      expect(account.movements, isEmpty);
      expect(account.appliedEvents, isEmpty);
      expect(account.hasDividend, isFalse);
      expect(account.progress!.popupsSeen, isEmpty);
      expect(await rig.buy(1), isA<OrderDone>());
      rig.reported.clear();
    });

    test('a double tap starts over once', () async {
      final rig = _Rig(level: 1)..openError = _corrupt;
      await rig.start();
      rig.openError = null;
      expect(
          await Future.wait([rig.account.startOver(), rig.account.startOver()]),
          [StartOver.startedOver, StartOver.failed]);
      expect(rig.archived, hasLength(1));
      await rig.account.idle;
      expect(rig.account.progress!.next, isNotNull);
      expect(rig.account.account!.cashKurus, 10000000);
      rig.reported.clear();
    });

    test('ticks, new market data and orders wait for it', () async {
      final rig = _Rig()..openError = _corrupt;
      await rig.start();
      expect(rig.openAttempts, 1);
      rig.openError = null;
      final gate = rig.archiveGate = Completer<void>();
      final done = rig.account.startOver();
      await pumpEventQueue();
      rig.account.tick();
      rig.source
        ..cached = _market(hours: 5)
        ..results.add(RefreshResult.updated);
      await rig.market.refreshNow();
      final order = rig.buy(10);
      await pumpEventQueue();
      expect(rig.openAttempts, 2); // the second one was the check
      gate.complete();
      expect(await done, StartOver.startedOver);
      expect(await order, isA<OrderDone>());
      expect(rig.openAttempts, 3);
      expect(rig.account.account!.cashKurus, 9957858);
      rig.reported.clear();
    });

    test('while the app is paused the new ledger waits for the clock',
        () async {
      final rig = _Rig()..openError = _corrupt;
      await rig.start();
      rig.openError = null;
      final gate = rig.archiveGate = Completer<void>();
      final done = rig.account.startOver();
      await pumpEventQueue();
      _appState(AppLifecycleState.paused);
      rig.now = noon + _hour;
      gate.complete();
      expect(await done, StartOver.startedOver);
      await rig.account.idle;
      await rig.resume();
      expect(rig.account.canTrade(rig.now), isTrue);
      expect(rig.account.account!.cashKurus, 10000000);
      rig.reported.clear();
    });

    test('a full disk when the check opens the ledger moves nothing', () async {
      final rig = _Rig()..openError = _corrupt;
      await rig.start();
      rig.openError = _diskFull;
      expect(await rig.account.startOver(), StartOver.failed);
      expect(rig.archived, isEmpty);
      expect(rig.account.tradeBlock(noon), TradeBlock.ledgerDamaged);
      rig.reported.clear();
    });

    test('a full disk after the move is tried again at the next tick',
        () async {
      final rig = _Rig()..openError = _corrupt;
      await rig.start();
      final gate = rig.archiveGate = Completer<void>();
      final done = rig.account.startOver();
      await pumpEventQueue();
      rig.openError = _diskFull;
      gate.complete();
      expect(await done, StartOver.startedOver);
      expect(rig.account.tradeBlock(noon), TradeBlock.storage);
      rig.openError = null;
      await rig.tickAt(noon + 10000);
      expect(rig.account.account!.cashKurus, 10000000);
      expect(rig.archived, hasLength(1));
      rig.reported.clear();
    });

    test('a ledger that did not close is not moved', () async {
      final rig = _Rig();
      await rig.start();
      rig.faults
        ..failWhere = 'INTO "trades"'
        ..failWhereWith = _corrupt;
      await rig.buy(1);
      rig.spoil();
      rig.closeError = StateError('still open');
      expect(await rig.account.startOver(), StartOver.failed);
      expect(rig.archived, isEmpty);
      expect(rig.account.tradeBlock(noon), TradeBlock.ledgerDamaged);
      rig.closeError = null;
      expect(await rig.account.startOver(), StartOver.startedOver);
      expect(rig.account.canTrade(noon), isTrue);
      rig.reported.clear();
    });
  });

  group('dispose', () {
    test('lets the running order finish and drops the queued one', () async {
      final rig = _Rig();
      await rig.start();
      rig.notified = 0;
      final gate = rig.faults.gate = Completer<void>();
      final running = rig.buy(10);
      final queued = rig.buy(10, id: 'buy-2');
      await pumpEventQueue();
      rig.dispose();
      expect(rig.closed, 0);
      rig.faults.gate = null;
      gate.complete();
      expect(await running, isA<OrderDone>());
      expect(await queued, rejectedWith(TradeError.storage));
      await rig.account.idle;
      expect(rig.closed, 1);
      expect(rig.count('trades'), 1);
      expect(rig.notified, 0);
      expect(await rig.buy(1, id: 'late'), rejectedWith(TradeError.storage));
      expect(rig.opened, 1);
    });

    test('before anything was opened', () async {
      final rig = _Rig();
      rig.dispose();
      await rig.account.idle;
      expect(rig.openAttempts, 0);
    });

    test('while the ledger opens', () async {
      final rig = _Rig()..openGate = Completer<void>();
      rig.account.start();
      await rig.market.start();
      await pumpEventQueue();
      expect((rig.openAttempts, rig.opened), (1, 0));
      rig.dispose();
      rig.openGate!.complete();
      await rig.account.idle;
      expect((rig.opened, rig.closed), (1, 1));
    });
  });

  group('widgets', () {
    testWidgets('the app is there while the ledger never opens',
        (tester) async {
      final source = FakeSource(cached: _market(), deviceNowMs: () => noon)
        ..clock.synced = true;
      final market = MarketController(source: source);
      addTearDown(market.dispose);
      final account = AccountController(
          market: market, openLedger: () => Completer<LedgerDatabase>().future);
      addTearDown(account.dispose);
      await tester.pumpWidget(StockGameApp(controller: market, account: account));
      account.start();
      await market.start();
      await tester.pump();
      expect(find.text('Seviye —'), findsOneWidget);
      expect(account.status, AccountStatus.loading);
      await tester.pump(const Duration(seconds: 30));
      expect(find.text('Seviye —'), findsOneWidget);
      expect(account.status, AccountStatus.storageError);
    });

    testWidgets('the clock ticks by itself and stops in the background',
        (tester) async {
      var now = noon;
      var asked = 0;
      final source = FakeSource(cached: _market(), deviceNowMs: () => now)
        ..clock.synced = true;
      final market = MarketController(source: source);
      addTearDown(market.dispose);
      final account = AccountController(
          market: market,
          openLedger: () async {
            asked++;
            throw const FileSystemException('no space');
          });
      addTearDown(account.dispose);
      account.start();
      await market.start();
      await tester.pump();
      expect(asked, 1);
      now += 10000;
      await tester.pump(const Duration(seconds: 10));
      expect(asked, 2);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      final paused = asked;
      now += _minute;
      await tester.pump(const Duration(minutes: 1));
      expect(asked, paused);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      final resumed = asked;
      expect(resumed, greaterThan(paused));
      now += 10000;
      await tester.pump(const Duration(seconds: 10));
      expect(asked, resumed + 1);
    });

    testWidgets('accountOf rebuilds when the account changes', (tester) async {
      final source = FakeSource(cached: _market(), deviceNowMs: () => noon)
        ..clock.synced = true;
      final market = MarketController(source: source);
      addTearDown(market.dispose);
      final account = AccountController(
          market: market,
          openLedger: () async => throw const FileSystemException('no space'));
      addTearDown(account.dispose);
      final seen = <AccountStatus>[];
      await tester.pumpWidget(AppScope(
        controller: market,
        account: account,
        child: Builder(builder: (context) {
          seen.add(AppScope.accountOf(context).status);
          return const SizedBox();
        }),
      ));
      account.start();
      await market.start();
      await tester.pump();
      expect(seen, [AccountStatus.loading, AccountStatus.storageError]);
    });
  });
}
