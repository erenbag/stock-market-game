import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sqlite;
import 'package:stockgame/account_controller.dart';
import 'package:stockgame/data/ledger/audit.dart';
import 'package:stockgame/data/ledger/ledger_archive.dart';
import 'package:stockgame/data/ledger/ledger_carry.dart';
import 'package:stockgame/data/ledger/ledger_database.dart';
import 'package:stockgame/data/market_repository.dart';
import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/market_controller.dart';

import '../support/fake_market_source.dart';
import '../support/reset_market.dart';
import '../support/trading_app.dart';
import '../support/trading_desk.dart';

const _hour = 3600000;

const _sixLessons = [
  'al-sat', 'emir-turleri', 'komisyon', 'parayi-bolmek', 'fon-ve-risk', //
  'mum-grafikleri',
];

/// Another market, in which C1 costs 50.00.
MarketSnapshot _other({int start = noon, List<String> without = const []}) =>
    resetMarket(c1Close: 4051, c1Price: 5000, start: start, without: without);

/// The files of a phone and the app on it. The app can be started again, and
/// [died] is another phone with the files as they are at that moment.
class _Phone {
  _Phone(this.dir);

  factory _Phone.fresh() {
    TestWidgetsFlutterBinding.ensureInitialized();
    final dir = Directory.systemTemp.createTempSync('market_reset_');
    addTearDown(() => dir.deleteSync(recursive: true));
    return _Phone(dir);
  }

  final Directory dir;
  late final file = File(p.join(dir.path, 'ledger.sqlite'));
  late final carry = _HookedCarry(File(p.join(dir.path, 'carry.json')), this);

  /// Called at every step of the change to a new market.
  void Function(String step)? onStep;
  Object? archiveError;

  /// Called at every change of the market, before the account hears of it.
  void Function()? onMarket;

  /// Awaited when the ledger has been opened.
  Future<void> Function()? onOpen;

  /// How often listeners were told while there was a summary.
  int summaries = 0;

  int now = noon;
  FakeSource? source;
  MarketController? market;
  AccountController? _account;
  AccountController get account => _account!;
  final reported = <Object>[];

  _Phone died() {
    final copy = _Phone.fresh()..now = now;
    for (final entry in dir.listSync(recursive: true)) {
      final to = p.join(copy.dir.path, p.relative(entry.path, from: dir.path));
      if (entry is Directory) Directory(to).createSync(recursive: true);
      if (entry is! File || entry.path.endsWith('-shm')) continue;
      File(to)
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(entry.readAsBytesSync());
    }
    return copy;
  }

  Future<void> start(MarketSnapshot snapshot) async {
    await end();
    TestWidgetsFlutterBinding.instance
        .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final source = this.source =
        FakeSource(cached: snapshot, deviceNowMs: () => now)
          ..clock.synced = true;
    final market = this.market = MarketController(source: source)
      ..addListener(() => onMarket?.call());
    final account = _account = AccountController(
      market: market,
      openLedger: () async {
        final isNew = !file.existsSync();
        final db = await LedgerDatabase.open(file);
        if (isNew) onStep?.call('new file');
        await onOpen?.call();
        return db;
      },
      archiveLedger: (reason) async {
        onStep?.call('closed');
        if (archiveError case final error?) throw error;
        await archiveLedger(file, reason);
        onStep?.call('moved');
      },
      carry: carry,
    );
    final onError = FlutterError.onError;
    FlutterError.onError = (details) => reported.add(details.exception);
    addTearDown(() async {
      await end();
      FlutterError.onError = onError;
      expect(reported, isEmpty);
    });
    account.addListener(() {
      if (account.awaySummary != null) summaries++;
    });
    account.start();
    await market.start();
    await account.idle;
  }

  Future<void> end() async {
    final account = _account;
    _account = null;
    if (account == null) return;
    account.dispose();
    await account.idle;
    market!.dispose();
  }

  /// New market data arrives.
  Future<void> download(MarketSnapshot snapshot) async {
    source!
      ..cached = snapshot
      ..results.add(RefreshResult.updated);
    await market!.refreshNow();
    await account.idle;
  }

  Future<OrderResult> buy(int qty, {String id = 'x'}) => account.tradeStock(
      clientOrderId: id, companyId: 'C1', side: TradeSide.buy, qty: qty);

  /// Straight from the file, past the app.
  List<Map<String, Object?>> rows(String sql, {String? of}) {
    final db = sqlite.sqlite3.open(of ?? file.path);
    try {
      return [for (final row in db.select(sql)) Map.of(row)];
    } finally {
      db.close();
    }
  }

  void sql(String statement) {
    final db = sqlite.sqlite3.open(file.path);
    db.execute(statement);
    db.close();
  }

  int count(String table) =>
      rows('SELECT COUNT(*) AS n FROM $table').single['n']! as int;

  Object? get marker => rows(
          "SELECT value FROM settings WHERE \"key\" = 'market_marker'")
      .singleOrNull?['value'];

  List<String> get folders => [
        for (final entry in dir.listSync())
          if (entry is Directory) p.basename(entry.path),
      ]..sort();

  String get archived => p.join(dir.path, 'ledger-market-1', 'ledger.sqlite');

  /// The new ledger has the titles and lessons and nothing else of the old one.
  Future<void> expectNewAccount({int startMs = noon}) async {
    expect(account.canTrade(now), isTrue);
    expect(account.account!.cashKurus, 10000000);
    expect(account.account!.positions, isEmpty);
    expect(account.account!.activeStops, isEmpty);
    expect(account.account!.pendingFundOrders, isEmpty);
    expect(account.movements, isEmpty);
    expect(account.appliedEvents, isEmpty);
    expect(account.progress!.level, 2);
    expect(account.progress!.lessonsDone,
        {for (final id in _sixLessons) id: startMs});
    expect(account.progress!.popupsSeen, {'al-sat'});
    expect(rows('SELECT * FROM level_events'), [
      {'level': 2, 'attained_ms': startMs},
    ]);
    expect(rows('SELECT applied_ms FROM market_cursor').single['applied_ms'],
        startMs);
    expect(marker, resetMarker.replaceFirst('4050', '4051'));
    await end();
    expect(File(carry.file.path).existsSync(), isFalse);
    final db = await LedgerDatabase.open(file);
    expect(await runAudit(db), isEmpty);
    await db.close();
  }

  void expectOldLedger(String path) {
    expect(rows('SELECT COUNT(*) AS n FROM trades', of: path).single['n'], 1);
    expect(rows('PRAGMA integrity_check', of: path).single['integrity_check'],
        'ok');
    expect(
        rows('SELECT balance_after_kurus AS b FROM cash_ledger '
                'ORDER BY id DESC LIMIT 1', of: path)
            .single['b'],
        9957858);
  }
}

class _HookedCarry extends ProgressCarry {
  _HookedCarry(super.file, this.phone);

  final _Phone phone;

  /// How many reads fail from now on.
  int readErrors = 0;

  @override
  Future<CarriedProgress?> read() async {
    if (readErrors-- > 0) throw const FileSystemException('no read');
    return super.read();
  }

  @override
  Future<void> write(CarriedProgress progress) async {
    phone.onStep?.call('before the file');
    await super.write(progress);
    phone.onStep?.call('file written');
  }

  @override
  Future<void> clear() async {
    if (file.existsSync()) phone.onStep?.call('new ledger ready');
    await super.clear();
  }
}

/// A player at level 2 with six lessons, 10 shares of C1 bought at 42.10, a
/// stop and a fund order in [resetMarket].
Future<_Phone> _player() async {
  final phone = _Phone.fresh();
  await phone.start(resetMarket());
  await phone.end();
  phone
    ..sql('INSERT INTO level_events SELECT 2, applied_ms FROM market_cursor')
    ..sql('UPDATE progress SET level = 2');
  await phone.start(resetMarket());
  for (final id in _sixLessons) {
    expect(await phone.account.completeLesson(id), isTrue);
  }
  await phone.account.markPopupSeen('al-sat');
  await phone.account.markLevelShown(2);
  await phone.account.markNewsSeen(noon);
  expect(await phone.buy(10), isA<OrderDone>());
  expect(
      await phone.account.placeStop(
          clientOrderId: 's', companyId: 'C1', qty: 10, triggerKurus: 4000),
      isA<StopPlaced>());
  expect(
      await phone.account
          .buyFund(clientOrderId: 'f', fundId: 'F1', amountKurus: 10000),
      isA<OrderQueued>());
  return phone;
}

final _start = find.widgetWithText(FilledButton, 'Başla');
const _text = 'Piyasa yeniden başladı. Yeni piyasada 100.000 TL ile '
    'başlıyorsun. Unvanın ve derslerin duruyor.';

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _reset(TradingApp app) async {
  app.source
    ..cached = _other()
    ..results.add(RefreshResult.updated);
  await app.market.refreshNow();
  await app.account.idle;
  await app.tester.pumpAndSettle();
}

void main() {
  group('the marker', () {
    test('is stored with a new ledger', () async {
      final phone = _Phone.fresh();
      await phone.start(resetMarket());
      expect(phone.marker, resetMarker);
    });

    test('a ledger without one takes the market that is there', () async {
      final phone = await _player();
      await phone.end();
      phone.sql("DELETE FROM settings WHERE \"key\" = 'market_marker'");
      await phone.start(resetMarket(without: ['C2']));
      expect(phone.account.canTrade(noon), isTrue);
      expect(phone.marker, isNull); // not enough to tell a market by
      await phone.download(resetMarket());
      expect(phone.marker, resetMarker);
      expect(phone.account.account!.cashKurus, 9957858);
      // That may have been the old one, still in the cache.
      await phone.download(_other());
      expect(phone.account.tradeBlock(noon), TradeBlock.marketReset);
    });

    test('new days, a new company and a missing one close nothing', () async {
      final phone = await _player();
      for (final market in [
        resetMarket(days: 3),
        resetMarket(more: ['A1']),
        resetMarket(without: ['C2']),
        _other(without: ['C1']),
      ]) {
        await phone.download(market);
        expect(phone.account.tradeBlock(noon), isNot(TradeBlock.marketReset));
        expect(phone.marker, resetMarker);
      }
    });
  });

  group('another market', () {
    for (final (name, running) in [
      ('while the app runs', true),
      ('at the start', false),
    ]) {
      test('is noticed $name, before anything is applied', () async {
        final phone = await _player();
        // It would fire the stop, pay for the fund and pass the cursor.
        final other = resetMarket(
            c1Close: 4051, c1Price: 3000, hours: 8, start: noon + _hour);
        if (running) await phone.download(other);
        phone.now = noon + 2 * _hour;
        if (!running) await phone.start(other);
        final account = phone.account;
        expect(account.tradeBlock(phone.now), TradeBlock.marketReset);
        expect(await phone.buy(1, id: 'y'),
            rejectedWith(TradeError.marketReset));
        phone.now += 60000;
        account.tick();
        await account.idle;
        expect(phone.count('trades'), 1);
        expect(phone.rows('SELECT status FROM stop_orders'), [
          {'status': 'active'},
        ]);
        expect(phone.rows('SELECT applied_ms FROM market_cursor'), [
          {'applied_ms': noon},
        ]);
        // No old shares at new prices, but the title is the player's.
        expect(account.account, isNull);
        expect(account.movements, isEmpty);
        expect(account.progress!.level, 2);
        expect(account.awayPending, isFalse);
        expect(account.awaySummary, isNull);
        expect(phone.folders, isEmpty);
      });
    }

    test('even if it has no tick after the cursor', () async {
      final phone = await _player();
      await phone.download(_other(start: noon - 8 * _hour));
      expect(phone.account.tradeBlock(noon), TradeBlock.marketReset);
    });

    test('stays noticed after a pause and a restart', () async {
      final phone = await _player();
      await phone.download(_other());
      final binding = TestWidgetsFlutterBinding.instance;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await phone.account.idle;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await pumpEventQueue();
      await phone.account.idle;
      expect(phone.account.tradeBlock(noon), TradeBlock.marketReset);
      await phone.start(_other());
      expect(phone.account.tradeBlock(noon), TradeBlock.marketReset);
      expect(phone.count('trades'), 1);
    });

    test('never raises the level of the old ledger', () async {
      // The last lesson is stored when the new data is there but the ledger has
      // not been compared with it. In the new market C1 is up 6.9% on the three
      // days, which would be enough for level 2.
      final phone = _Phone.fresh();
      await phone.start(resetMarket(hours: 1, threeCloses: 4210));
      for (final id in _sixLessons.take(4)) {
        await phone.account.completeLesson(id);
      }
      await phone.buy(1000);
      phone.now = close3 + 120000;
      phone.account.tick();
      await phone.account.idle;
      expect(phone.account.progress!.level, 1);

      final market = phone.market!;
      final other = resetMarket(
          hours: 1, c1Close: 4051, c1Price: 4210, threeCloses: 4500);
      phone.onMarket = () {
        if (!identical(market.snapshot, other)) return;
        phone.onMarket = null;
        unawaited(phone.account.completeLesson('fon-ve-risk'));
      };
      await phone.download(other);
      expect(phone.account.tradeBlock(phone.now), TradeBlock.marketReset);
      expect(phone.account.progress!.lessonsDone, hasLength(5));
      expect(phone.account.progress!.level, 1);
      expect(phone.rows('SELECT * FROM level_events'), isEmpty);
    });

    test('that comes while the absence is worked out', () async {
      final phone = await _player();
      await phone.end();
      phone.sql("INSERT OR REPLACE INTO settings VALUES "
          "('away_since_ms', '${noon - 9 * _hour}')");
      phone.onOpen = () async {
        phone.onOpen = null;
        phone.source!
          ..cached = _other()
          ..results.add(RefreshResult.updated);
        await phone.market!.refreshNow();
      };
      await phone.start(resetMarket());
      expect(phone.account.tradeBlock(noon), TradeBlock.marketReset);
      expect(phone.summaries, 0);
    });
  });

  group('starting in it', () {
    test('new money; titles, lessons and pop-ups stay', () async {
      final phone = await _player();
      await phone.download(_other());
      expect(await phone.account.startInNewMarket(), isTrue);
      await phone.account.idle;
      expect(phone.account.progress!.levelShown, 2);
      expect(phone.account.progress!.newsSeenMs, isNull);
      expect(phone.account.progress!.awaySinceMs, isNull);
      expect(phone.account.progress!.next, isNotNull);
      expect(phone.account.awayPending, isFalse);
      expect(phone.account.awaySummary, isNull);
      expect(phone.folders, ['ledger-market-1']);
      phone.expectOldLedger(phone.archived);
      await phone.expectNewAccount();
      await phone.start(_other());
      expect(await phone.buy(10), isA<OrderDone>());
      expect(phone.account.account!.cashKurus, 9949950);
    });

    test('an absence from before is not told', () async {
      final phone = await _player();
      TestWidgetsFlutterBinding.instance
          .handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await phone.account.idle;
      expect(phone.rows("SELECT 1 FROM settings WHERE \"key\" = "
          "'away_since_ms'"), hasLength(1));
      phone.now = noon + 9 * _hour;
      await phone.start(_other(start: noon + 8 * _hour));
      expect(await phone.account.startInNewMarket(), isTrue);
      await phone.account.idle;
      expect(phone.account.awaySummary, isNull);
      expect(phone.account.awayPending, isFalse);
      await phone.expectNewAccount(startMs: noon + 9 * _hour);
    });

    test('nor is a summary that was waiting in the same run', () async {
      final phone = await _player();
      await phone.end();
      phone
        ..sql("INSERT OR REPLACE INTO settings VALUES "
            "('away_since_ms', '${noon - 9 * _hour}')")
        ..now = noon;
      await phone.start(resetMarket());
      expect(phone.account.awaySummary, isNotNull);
      await phone.download(_other());
      expect(phone.account.awaySummary, isNull);
      await phone.account.startInNewMarket();
      expect(phone.account.awaySummary, isNull);
      expect(await phone.account.markAwayShown(), isFalse);
    });

    test('before its first tick: the titles wait for the ledger', () async {
      final phone = await _player();
      await phone.download(_other(start: noon + _hour));
      expect(await phone.account.startInNewMarket(), isTrue);
      expect(phone.account.account, isNull);
      expect(phone.folders, ['ledger-market-1']);
      await phone.start(_other(start: noon + _hour));
      expect(phone.account.account, isNull);
      phone.now = noon + _hour;
      phone.account.tick();
      await phone.account.idle;
      await phone.expectNewAccount(startMs: noon + _hour);
    });

    test('a second reset has its own folder', () async {
      final phone = await _player();
      await phone.download(_other());
      await phone.account.startInNewMarket();
      await phone.download(resetMarket());
      expect(phone.account.tradeBlock(noon), TradeBlock.marketReset);
      expect(await phone.account.startInNewMarket(), isTrue);
      expect(phone.account.progress!.level, 2);
      expect(phone.folders, ['ledger-market-1', 'ledger-market-2']);
    });

    test('a double tap, and one without a reset', () async {
      final phone = await _player();
      expect(await phone.account.startInNewMarket(), isFalse);
      await phone.download(_other());
      expect(
          await Future.wait([
            phone.account.startInNewMarket(),
            phone.account.startInNewMarket(),
          ]),
          [true, false]);
      expect(phone.folders, ['ledger-market-1']);
      await phone.expectNewAccount();
    });

    test('a move that fails changes nothing and can be tried again', () async {
      final phone = await _player();
      await phone.download(_other());
      phone.archiveError = const FileSystemException('stuck');
      expect(await phone.account.startInNewMarket(), isFalse);
      expect(phone.account.tradeBlock(noon), TradeBlock.marketReset);
      phone.expectOldLedger(phone.file.path);
      // Between the tries a lesson still goes into the old ledger.
      expect(await phone.account.completeLesson('haber'), isTrue);
      phone.archiveError = null;
      expect(await phone.account.startInNewMarket(), isTrue);
      expect(phone.account.progress!.lessonsDone.keys,
          {..._sixLessons, 'haber'});
    });

    test('the ledger stays if its market is back by then', () async {
      final phone = await _player();
      await phone.download(_other());
      final back = resetMarket(days: 2);
      Future<bool>? started;
      phone.onMarket = () {
        if (!identical(phone.market!.snapshot, back)) return;
        phone.onMarket = null;
        started = phone.account.startInNewMarket();
      };
      await phone.download(back);
      expect(await started, isFalse);
      expect(phone.folders, isEmpty);
      expect(phone.account.canTrade(noon), isTrue);
      expect(phone.account.account!.cashKurus, 9957858);
    });

    test('nothing is moved while something still reads the log', () async {
      final phone = await _player();
      await phone.download(_other());
      final reader = sqlite.sqlite3.open(phone.file.path)
        ..execute('BEGIN')
        ..select('SELECT * FROM trades');
      await phone.account.markPopupSeen('komisyon');
      expect(await phone.account.startInNewMarket(), isFalse);
      expect(phone.account.marketReset, isTrue);
      expect(phone.folders, isEmpty);
      reader
        ..execute('ROLLBACK')
        ..close();
      expect(phone.reported, [isA<StateError>()]);
      phone.reported.clear();
      expect(await phone.account.startInNewMarket(), isTrue);
      expect(phone.account.progress!.popupsSeen, {'al-sat', 'komisyon'});
      phone.expectOldLedger(phone.archived);
    });

    test('titles that cannot be read are reported and do not block', () async {
      final phone = await _player();
      await phone.download(_other());
      phone.onStep = (step) {
        if (step == 'moved') phone.carry.file.writeAsStringSync('{');
      };
      expect(await phone.account.startInNewMarket(), isTrue);
      expect(phone.account.canTrade(noon), isTrue);
      expect(phone.account.progress!.level, 1);
      expect(phone.reported, [isA<FormatException>()]);
      phone.reported.clear();
      phone.expectOldLedger(phone.archived);
    });

    test('nor does a file that is not text', () async {
      final phone = await _player();
      await phone.download(_other());
      phone.onStep = (step) {
        if (step != 'moved') return;
        phone.carry.file.writeAsBytesSync([0x7b, 0xff, 0xfe, 0x80]);
      };
      expect(await phone.account.startInNewMarket(), isTrue);
      expect(phone.account.canTrade(noon), isTrue);
      expect(phone.reported, [isA<FormatException>()]);
      phone.reported.clear();
    });

    test('a file that cannot be read for a moment is read later', () async {
      final phone = await _player();
      await phone.download(_other());
      phone.carry.readErrors = 3;
      expect(await phone.account.startInNewMarket(), isTrue);
      expect(phone.account.tradeBlock(noon), TradeBlock.storage);
      for (var i = 0; i < 3; i++) {
        phone.account.tick();
        await phone.account.idle;
      }
      await phone.expectNewAccount();
    });

    test('one that never can be read does not lock the player out', () async {
      final phone = await _player();
      await phone.download(_other());
      phone.carry.readErrors = 1000;
      expect(await phone.account.startInNewMarket(), isTrue);
      for (var i = 0; i < 3; i++) {
        phone.account.tick();
        await phone.account.idle;
      }
      expect(phone.account.canTrade(noon), isTrue);
      expect(phone.account.progress!.level, 1);
      expect(phone.reported, [isA<FileSystemException>()]);
      phone.reported.clear();
      phone.expectOldLedger(phone.archived);
    });

    test('starting over later does not bring the titles again', () async {
      final phone = await _player();
      await phone.download(_other());
      await phone.account.startInNewMarket();
      await phone.end();
      phone.file.writeAsBytesSync(List.filled(8192, 65));
      await phone.start(_other());
      expect(phone.account.tradeBlock(noon), TradeBlock.ledgerDamaged);
      phone.reported.clear();
      expect(await phone.account.startOver(), StartOver.startedOver);
      expect(phone.account.progress!.level, 1);
    });
  });

  test('the app may die at any step', () async {
    final phone = await _player();
    await phone.download(_other());
    final deaths = <String, _Phone>{};
    phone.onStep = (step) => deaths[step] = phone.died();
    expect(await phone.account.startInNewMarket(), isTrue);
    phone.onStep = null;
    await phone.expectNewAccount();
    expect(deaths.keys, [
      'before the file', 'file written', 'closed', //
      'moved', 'new file', 'new ledger ready',
    ]);
    // Two that no hook can catch.
    final closed = deaths['closed']!;
    expect(File('${closed.file.path}-wal').existsSync(), isFalse);
    deaths['folder made'] = closed.died()
      ..dir.createTempSync()
      ..file.parent.createSync();
    Directory(p.join(deaths['folder made']!.dir.path, 'ledger-market-1'))
        .createSync();
    deaths['half a file'] = deaths['before the file']!.died();
    File('${deaths['half a file']!.carry.file.path}.tmp')
        .writeAsStringSync('{"lev');

    for (final MapEntry(key: step, value: copy) in deaths.entries) {
      printOnFailure('died at: $step');
      final moved = const {'moved', 'new file', 'new ledger ready'}
          .contains(step);
      await copy.start(_other());
      if (!moved) {
        expect(copy.account.tradeBlock(noon), TradeBlock.marketReset);
        expect(copy.count('trades'), 1);
        expect(await copy.account.startInNewMarket(), isTrue);
      }
      copy.expectOldLedger(copy.archived);
      await copy.expectNewAccount();
    }
  });

  group('the window', () {
    tradingTest('says so and starts the new account',
        market: resetMarket, startLevel: 2, (tester, app) async {
      await app.buy(10);
      await app.openPortfolio();
      await _reset(app);
      expect(find.text('Yeni piyasa'), findsOneWidget);
      expect(find.text(_text), findsOneWidget);
      // Neither a tap beside it nor the back button closes it.
      await tester.tapAt(const Offset(5, 5));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text(_text), findsOneWidget);
      expect(app.trades, 1);

      await _tap(tester, _start);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Nakit ₺100.000,00'), findsOneWidget);
      expect(app.trades, 0);
      expect(app.account.progress!.level, 2);
    });

    tradingTest('waits for an open trade sheet', market: resetMarket,
        (tester, app) async {
      await app.openStock();
      await app.openSheet('AL');
      await _reset(app);
      expect(find.byType(AlertDialog), findsNothing);
      expect(
          find.text('Piyasa yeniden başladı. Yeni piyasada başlayınca işlem '
              'açılır.'),
          findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text(_text), findsOneWidget);
      await _tap(tester, _start);
    });

    tradingTest('comes before the one for a new level',
        market: resetMarket,
        startLevel: 2,
        levelUp: true,
        hideCheck: true, (tester, app) async {
      await _reset(app);
      app.account
        ..hideCheck = false
        ..closeTrading(null); // tells the listeners
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text(_text), findsOneWidget);
      await _tap(tester, _start);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('2. seviyeye geçtin'), findsOneWidget);
      await _tap(tester, find.text('Devam'));
      expect(find.byType(AlertDialog), findsNothing);
    });

    tradingTest('a failure is said and can be tried again',
        market: resetMarket, (tester, app) async {
      await _reset(app);
      app.failArchive = true;
      await _tap(tester, _start);
      const failed = 'Yeni piyasada başlanamadı. Eski kaydın yerinde duruyor. '
          'Telefonunda yer azsa biraz yer aç, sonra tekrar dene.';
      expect(find.text(failed), findsOneWidget);
      app.failArchive = false;
      await _tap(tester, _start);
      expect(find.byType(AlertDialog), findsNothing);
      expect(app.account.canTrade(noon), isTrue);
    });

    tradingTest('goes when the old market is back', market: resetMarket,
        (tester, app) async {
      await app.buy(10);
      await _reset(app);
      app.source
        ..cached = resetMarket()
        ..results.add(RefreshResult.updated);
      await app.market.refreshNow();
      await app.account.idle;
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(app.trades, 1);
      expect(app.account.account!.cashKurus, 9957858);
    });

    tradingTest('a sound ledger of the old market is not said to go on',
        market: resetMarket, (tester, app) async {
      await app.buy(10);
      await app.openPortfolio();
      await app.damageLedger();
      app.sql('ALTER TABLE gone RENAME TO market_cursor');
      app.sql('PRAGMA user_version = 2');
      await _reset(app); // not looked at while the ledger counts as damaged
      await _tap(tester, find.widgetWithText(TextButton, 'Yeniden başla'));
      await _tap(tester, find.widgetWithText(FilledButton, 'Yeniden başla'));
      expect(find.textContaining('kaldığın yerden'), findsNothing);
      expect(find.text(_text), findsOneWidget);
      expect(app.trades, 1);
      await _tap(tester, _start);
    });

    tradingTest('large text', market: resetMarket, textScale: 2, height: 640,
        (tester, app) async {
      await _reset(app);
      expect(tester.takeException(), isNull);
      await _tap(tester, _start);
      expect(find.byType(AlertDialog), findsNothing);
    });

    tradingTest('English', market: resetMarket, locale: const Locale('en'),
        (tester, app) async {
      await _reset(app);
      expect(find.text('New market'), findsOneWidget);
      expect(
          find.text('The market has started again. You begin in the new one '
              'with 100,000 TL. Your title and your lessons stay.'),
          findsOneWidget);
      app.failArchive = true;
      await _tap(tester, find.text('Start'));
      expect(
          find.text('Starting in the new market did not work. Your old account '
              'is still in place. If your phone is low on space, free some up, '
              'then try again.'),
          findsOneWidget);
      app.failArchive = false;
      await _tap(tester, find.text('Start'));
      expect(find.byType(AlertDialog), findsNothing);
    });
  });
}
