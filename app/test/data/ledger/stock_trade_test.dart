import 'dart:math';

import 'package:drift/drift.dart' show TableInfo;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show SqliteException, sqlite3;
import 'package:stockgame/data/ledger/ledger_database.dart';
import 'package:stockgame/data/ledger/ledger_store.dart';
import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/domain/account.dart';

import '../../support/hand_snapshot.dart';
import '../../support/ledger_harness.dart';

/// 2027-01-01 12:00:00 UTC, a tick; the ledger starts here.
const noon = 1798804800000;

/// One window of 10 s ticks from [start].
MarketSnapshot market(Map<String, List<int>> prices, {int start = noon}) =>
    handSnapshot(windows: [
      TickWindow(startMs: start, stepMs: 10000, prices: prices),
    ]);

/// C1 costs 42.10, then 43.00, then 44.00; the data ends at 12:00:30.
final c1 = market({
  'C1': [4210, 4300, 4400],
});

Matcher rejectedWith(TradeError error) =>
    isA<OrderRejected>().having((r) => r.error, 'error', error);

void main() {
  late LedgerDatabase db;
  late LedgerStore store;
  var orders = 0;

  Future<void> useMemory() async {
    db = await openMemoryLedger(marketMs: noon);
    store = LedgerStore(db);
  }

  /// A database on a background isolate, like the app's.
  Future<TempLedger> useFile() async {
    final temp = TempLedger.create();
    db = await temp.open();
    await db.ensureInitialized(marketMs: noon);
    store = LedgerStore(db);
    return temp;
  }

  Future<OrderResult> trade(TradeSide side, int qty,
          {String? id, String company = 'C1', int at = noon,
          MarketSnapshot? on}) =>
      store.tradeStock(
        clientOrderId: id ?? 'order-${++orders}',
        companyId: company,
        side: side,
        qty: qty,
        snapshot: on ?? c1,
        nowMs: at,
      );

  Future<TradeRecord> done(Future<OrderResult> result) async {
    final value = await result;
    expect(value, isA<OrderDone>());
    return (value as OrderDone).trade;
  }

  Future<List<Object?>> everything() async => [
        for (final table in [
          'trades', 'cash_ledger', 'positions', 'market_cursor', //
          'stop_orders', 'fund_orders',
        ])
          await db.rows('SELECT * FROM $table ORDER BY 1'),
      ];

  group('in memory', () {
    setUp(useMemory);

    test('load returns the starting account', () async {
      final account = await store.load();
      expect(account.cashKurus, 10000000);
      expect(account.startingCashKurus, 10000000);
      expect(account.cursorMs, noon);
      expect(account.positions, isEmpty);
      expect(account.activeStops, isEmpty);
      expect(account.pendingFundOrders, isEmpty);
    });

    test('load on a ledger without a starting state is an error', () async {
      final empty = LedgerStore(await openMemoryLedger(marketMs: null));
      await expectLater(empty.load(), throwsStateError);
    });

    test('load returns held positions and open orders only', () async {
      final seeded = await openMemoryLedger();
      await seedLedger(seeded);
      final account = await LedgerStore(seeded).load();
      expect(account.cashKurus, 9964042);
      expect(account.cursorMs, 6000);
      expect(account.positions, const [
        Position(
            instrumentId: 'C1',
            kind: InstrumentKind.stock,
            qty: 6,
            costBasisKurus: 25285),
        Position(
            instrumentId: 'F1',
            kind: InstrumentKind.fund,
            qty: 33333333,
            costBasisKurus: 10010),
      ]);
      final stop = account.activeStops.single;
      expect(
          (stop.id, stop.clientOrderId, stop.instrumentId, stop.qty),
          (2, 'stop-order-2', 'C1', 6));
      expect((stop.triggerPriceKurus, stop.createdMs, stop.closedMs),
          (3500, 6000, null));
      expect(stop.status, StopOrderStatus.active);
      expect([
        for (final o in account.pendingFundOrders)
          (o.id, o.fundId, o.side, o.amountKurus, o.qty, o.status),
      ], [
        (2, 'F1', TradeSide.buy, 50000, null, FundOrderStatus.pending),
        (3, 'F1', TradeSide.sell, null, 1000000, FundOrderStatus.pending),
      ]);
    });

    test('T-03 buy_writes_trade_ledger_position_consistently', () async {
      final buy = await done(trade(TradeSide.buy, 10, id: 'buy-1'));
      expect((buy.id, buy.clientOrderId, buy.timeMs), (1, 'buy-1', noon));
      expect((buy.kind, buy.instrumentId, buy.side, buy.qty),
          (InstrumentKind.stock, 'C1', TradeSide.buy, 10));
      expect((buy.priceKurus, buy.navE4, buy.grossKurus, buy.commissionKurus),
          (4210, null, 42100, 42));
      expect((buy.source, buy.stopOrderId, buy.fundOrderId),
          (TradeSource.user, null, null));
      var account = await store.load();
      expect(account.cashKurus, 9957858);
      expect(account.positions.single.qty, 10);
      expect(account.positions.single.costBasisKurus, 42142);

      final sale =
          await done(trade(TradeSide.sell, 3, id: 'sell-1', at: noon + 10000));
      expect((sale.side, sale.qty, sale.priceKurus), (TradeSide.sell, 3, 4300));
      expect((sale.grossKurus, sale.commissionKurus), (12900, 13));
      account = await store.load();
      expect(account.cashKurus, 9970745);
      expect(account.positions.single.qty, 7);
      expect(account.positions.single.costBasisKurus, 29499);
      expect(account.cursorMs, noon + 10000);

      expect(
          await db.rows('SELECT kind, amount_kurus, balance_after_kurus, '
              'time_ms, trade_id FROM cash_ledger WHERE id > 1 ORDER BY id'),
          [
            for (final (kind, amount, balance, time, id) in [
              ('buy', -42100, 9957900, noon, 1),
              ('commission', -42, 9957858, noon, 1),
              ('sell', 12900, 9970758, noon + 10000, 2),
              ('commission', -13, 9970745, noon + 10000, 2),
            ])
              {
                'kind': kind,
                'amount_kurus': amount,
                'balance_after_kurus': balance,
                'time_ms': time,
                'trade_id': id,
              },
          ]);
    });

    test('a second buy adds to the cost, also after everything was sold',
        () async {
      await done(trade(TradeSide.buy, 10));
      await done(trade(TradeSide.buy, 10, at: noon + 10000));
      // 42142 + 43000 + 43
      expect((await store.load()).positions.single.costBasisKurus, 85185);
      await done(trade(TradeSide.sell, 20, at: noon + 10000));
      expect((await store.load()).positions, isEmpty);
      await done(trade(TradeSide.buy, 1, at: noon + 20000));
      final again = (await store.load()).positions.single;
      expect((again.qty, again.costBasisKurus), (1, 4404));
    });

    test('a commission that rounds to 0 writes no row', () async {
      final cheap = market({
        'C1': [499],
      });
      final buy = await done(trade(TradeSide.buy, 1, on: cheap));
      expect(buy.commissionKurus, 0);
      expect((await store.load()).cashKurus, 9999501);
      expect(await db.value('SELECT COUNT(*) FROM cash_ledger'), 2);
    });

    test('T-04 duplicate_client_order_id_applies_once', () async {
      final first = await done(trade(TradeSide.buy, 10, id: 'same'));
      final before = await everything();
      final second = await done(
          trade(TradeSide.buy, 10, id: 'same', at: noon + 10000));
      expect((second.id, second.timeMs, second.priceKurus), (1, noon, 4210));
      expect(second.id, first.id);
      expect(await everything(), before);
    });

    test('a repeated id wins over every other check', () async {
      await done(trade(TradeSide.buy, 10, id: 'same', at: noon + 10000));
      final before = await everything();
      // Data ended, clock behind, and different order details.
      for (final repeat in [
        trade(TradeSide.buy, 10, id: 'same', at: noon + 30000),
        trade(TradeSide.buy, 10, id: 'same', at: noon),
        trade(TradeSide.sell, 0, id: 'same', company: 'C9', at: noon + 10000),
      ]) {
        final result = await done(repeat);
        expect((result.id, result.side, result.qty), (1, TradeSide.buy, 10));
      }
      expect(await everything(), before);
    });

    test('T-07 insufficient_cash_rejected', () async {
      // 2373 x 42.10 = 9 990 330, commission 9 990: 320 kurus too much.
      final before = await everything();
      expect(await trade(TradeSide.buy, 2373),
          rejectedWith(TradeError.insufficientCash));
      expect(await everything(), before);
      // 2372 x 42.10 = 9 986 120, commission 9 986.
      await done(trade(TradeSide.buy, 2372));
      expect((await store.load()).cashKurus, 3894);
    });

    test('the commission counts towards the cash that is needed', () async {
      final exact = market({
        'C1': [9990010],
        'C2': [9990011],
      });
      // 9 990 011 + 9 990 is one kurus more than the player has.
      expect(await trade(TradeSide.buy, 1, company: 'C2', on: exact),
          rejectedWith(TradeError.insufficientCash));
      await done(trade(TradeSide.buy, 1, on: exact));
      expect((await store.load()).cashKurus, 0);
    });

    test('cash reserved for a pending fund buy cannot be spent', () async {
      final prices = market({
        'BIG': [9890110],
        'C1': [40000],
        'C2': [39901],
        'C3': [39900],
      });
      await done(trade(TradeSide.buy, 1, company: 'BIG', on: prices));
      expect((await store.load()).cashKurus, 100000);
      await db.run("INSERT INTO fund_orders VALUES (1, 'fund-1', 'F1', 'buy', "
          "60000, NULL, 'pending', $noon, NULL)");
      expect((await store.load()).availableKurus, 39940);
      for (final company in ['C1', 'C2']) {
        expect(await trade(TradeSide.buy, 1, company: company, on: prices),
            rejectedWith(TradeError.insufficientCash));
      }
      // 399.00 + 0.40 is exactly what is left.
      await done(trade(TradeSide.buy, 1, company: 'C3', on: prices));
      expect((await store.load()).cashKurus, 60060);
    });

    group('T-08 oversell_rejected', () {
      test('more than held, and nothing held', () async {
        expect(await trade(TradeSide.sell, 1),
            rejectedWith(TradeError.insufficientQty));
        await done(trade(TradeSide.buy, 10));
        final before = await everything();
        expect(await trade(TradeSide.sell, 11),
            rejectedWith(TradeError.insufficientQty));
        // Too large for int64 as money, but first of all not held.
        expect(await trade(TradeSide.sell, 9223372036854775807),
            rejectedWith(TradeError.insufficientQty));
        expect(await everything(), before);
        await done(trade(TradeSide.sell, 10));
        expect(await trade(TradeSide.sell, 1),
            rejectedWith(TradeError.insufficientQty));
      });

      test('a position update that changes no row rolls back', () async {
        await done(trade(TradeSide.buy, 10));
        final before = await everything();
        await db.customStatement('CREATE TRIGGER lost_update BEFORE UPDATE '
            'ON positions BEGIN SELECT RAISE(IGNORE); END');
        await expectLater(
            trade(TradeSide.sell, 3, at: noon + 10000), throwsStateError);
        expect(await everything(), before);
      });
    });

    test('a quantity that is not positive is invalidQty', () async {
      for (final side in TradeSide.values) {
        for (final qty in [0, -1]) {
          expect(await trade(side, qty), rejectedWith(TradeError.invalidQty));
        }
      }
      expect(await db.value('SELECT COUNT(*) FROM trades'), 0);
    });

    test('amounts outside int64 are overflow', () async {
      expect(await trade(TradeSide.buy, 9223372036854775807),
          rejectedWith(TradeError.overflow));
      await done(trade(TradeSide.buy, 2));
      final huge = market({
        'C1': [9223372036854775807],
      });
      // The gross of two shares, then the balance after one.
      for (final qty in [2, 1]) {
        expect(await trade(TradeSide.sell, qty, on: huge),
            rejectedWith(TradeError.overflow));
      }
      expect(await db.value('SELECT COUNT(*) FROM trades'), 1);
    });

    test('queries that are watched see the trade and the cursor', () async {
      Stream<Object?> watch(String sql, TableInfo table) => db
          .customSelect(sql, readsFrom: {table})
          .watchSingleOrNull()
          .map((row) => row?.data.values.single);
      final qty = expectLater(
          watch('SELECT qty FROM positions', db.positions),
          emitsInOrder([null, 10, 7]));
      final cursor = expectLater(
          watch('SELECT applied_ms FROM market_cursor', db.marketCursor),
          emitsInOrder([noon, noon + 10000]));
      await pumpEventQueue();
      await done(trade(TradeSide.buy, 10));
      await pumpEventQueue();
      await done(trade(TradeSide.sell, 3, at: noon + 10000));
      await Future.wait([qty, cursor]);
    });

    test('T-01 trade_exception_mid_transaction_rolls_back', () async {
      await done(trade(TradeSide.buy, 10));
      final before = await everything();
      // Fails only once this trade's cash rows are there.
      await db.customStatement('CREATE TRIGGER boom BEFORE UPDATE ON positions '
          'WHEN (SELECT COUNT(*) FROM cash_ledger WHERE trade_id = 2) = 2 '
          "BEGIN SELECT RAISE(ABORT, 'boom'); END");
      for (final side in TradeSide.values) {
        await expectLater(trade(side, 3, at: noon + 10000), throwsSql('boom'));
        expect(await everything(), before);
      }
      await db.customStatement('DROP TRIGGER boom');
      await done(trade(TradeSide.sell, 3, at: noon + 10000));
    });

    group('market time', () {
      test('the tick that covers now gives price and time', () async {
        final before = await done(trade(TradeSide.buy, 1, at: noon + 9999));
        expect((before.priceKurus, before.timeMs), (4210, noon));
        final after = await done(trade(TradeSide.buy, 1, at: noon + 10000));
        expect((after.priceKurus, after.timeMs), (4300, noon + 10000));
      });

      test('no covering tick or no price is noPrice', () async {
        final before = await everything();
        // The last tick covers up to 12:00:30.
        expect(await trade(TradeSide.buy, 1, at: noon + 30000),
            rejectedWith(TradeError.noPrice));
        expect(await trade(TradeSide.buy, 1, on: handSnapshot()),
            rejectedWith(TradeError.noPrice));
        final later = market({
          'C1': [1],
        }, start: noon + 10000);
        expect(await trade(TradeSide.buy, 1, on: later),
            rejectedWith(TradeError.noPrice));
        expect(await trade(TradeSide.buy, 1, company: 'C9'),
            rejectedWith(TradeError.noPrice));
        final free = market({
          'C1': [0],
        });
        expect(await trade(TradeSide.buy, 1, on: free),
            rejectedWith(TradeError.noPrice));
        // Checked before the quantity.
        expect(await trade(TradeSide.buy, 0, at: noon + 30000),
            rejectedWith(TradeError.noPrice));
        expect(await everything(), before);
      });

      test('now behind the cursor is clockBehind and writes nothing', () async {
        await done(trade(TradeSide.buy, 10, at: noon + 20000));
        final before = await everything();
        for (final side in TradeSide.values) {
          expect(await trade(side, 1, at: noon + 19999),
              rejectedWith(TradeError.clockBehind));
        }
        // Checked before the price and the quantity.
        expect(await trade(TradeSide.buy, 0, at: noon - 1),
            rejectedWith(TradeError.clockBehind));
        expect(await everything(), before);
        await done(trade(TradeSide.sell, 1, at: noon + 20000));
      });

      test('a tick behind the cursor is clockBehind too', () async {
        // Ticks of this data are 5 s off the cursor.
        final shifted = market({
          'C1': [100, 200],
        }, start: noon - 5000);
        final before = await everything();
        expect(await trade(TradeSide.buy, 1, at: noon + 1, on: shifted),
            rejectedWith(TradeError.clockBehind));
        expect(await everything(), before);
      });

      test('a rejected order still moves the cursor to the tick', () async {
        expect(await trade(TradeSide.sell, 1, at: noon + 12345),
            rejectedWith(TradeError.insufficientQty));
        expect((await store.load()).cursorMs, noon + 10000);
        expect(await db.value('SELECT COUNT(*) FROM cash_ledger'), 1);
      });
    });

    group('active stop order', () {
      final both = market({
        'C1': [4210, 4300],
        'C2': [100, 100],
      });

      setUp(() async {
        await done(trade(TradeSide.buy, 10, on: both));
        await done(trade(TradeSide.buy, 10, company: 'C2', on: both));
        await db.run("INSERT INTO stop_orders VALUES "
            "(1, 's-1', 'C1', 10, 4000, 'active', $noon, NULL), "
            "(2, 's-2', 'C2', 10, 90, 'active', $noon, NULL)");
      });

      Future<List<Object?>> stops() async => [
            for (final row in await db
                .rows('SELECT status, closed_ms FROM stop_orders ORDER BY id'))
              (row['status'], row['closed_ms']),
          ];

      test('is cancelled when everything is sold', () async {
        await done(trade(TradeSide.sell, 10, at: noon + 12345, on: both));
        expect(await stops(), [('cancelled', noon + 12345), ('active', null)]);
        expect((await store.load()).activeStops.single.instrumentId, 'C2');
      });

      test('stays after a partial sale and is cancelled by the last one',
          () async {
        await done(trade(TradeSide.sell, 9));
        expect(await stops(), [('active', null), ('active', null)]);
        await done(trade(TradeSide.sell, 1));
        expect(await stops(), [('cancelled', noon), ('active', null)]);
      });

      test('stays after a buy', () async {
        await done(trade(TradeSide.buy, 10));
        expect(await stops(), [('active', null), ('active', null)]);
      });

      test('keeps the sale out if it cannot be cancelled', () async {
        final before = await everything();
        await db.customStatement('CREATE TRIGGER boom BEFORE UPDATE '
            "ON stop_orders BEGIN SELECT RAISE(ABORT, 'boom'); END");
        await expectLater(trade(TradeSide.sell, 10), throwsSql('boom'));
        expect(await everything(), before);
      });
    });

    test('order ids are random version 4 UUIDs', () {
      final id = newClientOrderId(Random(1));
      expect(
          id,
          matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-'
              r'[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
      expect(newClientOrderId(Random(2)), isNot(id));
    });
  });

  group('on a file', () {
    test('two calls at once with one id give one trade', () async {
      await useFile();
      final results = await Future.wait([
        done(trade(TradeSide.buy, 10, id: 'same')),
        done(trade(TradeSide.buy, 10, id: 'same')),
      ]);
      expect([for (final r in results) r.id], [1, 1]);
      expect(await db.value('SELECT COUNT(*) FROM trades'), 1);
      expect((await store.load()).cashKurus, 9957858);
    });

    test('two buys at once cannot spend the same cash', () async {
      await useFile();
      // 1500 x 42.10 = 63 150.00: either fits, both do not.
      final results = await Future.wait([
        trade(TradeSide.buy, 1500),
        trade(TradeSide.buy, 1500),
      ]);
      expect(results.whereType<OrderDone>(), hasLength(1));
      expect(results.whereType<OrderRejected>().single,
          rejectedWith(TradeError.insufficientCash));
      expect((await store.load()).cashKurus, 3678685);
    });

    test('trades are there after the file is reopened', () async {
      final temp = await useFile();
      await done(trade(TradeSide.buy, 10, id: 'kept'));
      final before = await everything();
      await db.closeNow();
      db = await temp.open();
      store = LedgerStore(db);
      expect(await everything(), before);
      expect((await done(trade(TradeSide.buy, 10, id: 'kept'))).id, 1);
    });

    test('a locked database is a storage rejection', () async {
      final temp = await useFile();
      final before = await everything();
      final other = sqlite3.open(temp.file.path);
      addTearDown(other.close);
      other.execute('BEGIN IMMEDIATE');
      expect(await trade(TradeSide.buy, 10, id: 'retry'),
          rejectedWith(TradeError.storage));
      other.execute('ROLLBACK');
      expect(await everything(), before);
      await done(trade(TradeSide.buy, 10, id: 'retry'));
    });

    test('a COMMIT that fails is a storage rejection too', () async {
      final temp = await useFile();
      // Without WAL a reader does not stop the writes, only the COMMIT.
      await db.customStatement('PRAGMA journal_mode = DELETE');
      final before = await everything();
      final reader = sqlite3.open(temp.file.path);
      addTearDown(reader.close);
      reader.execute('BEGIN');
      reader.select('SELECT * FROM meta');
      expect(await trade(TradeSide.buy, 10, id: 'retry'),
          rejectedWith(TradeError.storage));
      expect(await everything(), before);
      reader.execute('ROLLBACK');
      await done(trade(TradeSide.buy, 10, id: 'retry'));
      expect(await db.value('SELECT COUNT(*) FROM trades'), 1);
      expect((await store.load()).cashKurus, 9957858);
    });

    test('a full disk is a storage rejection and writes nothing', () async {
      await useFile();
      final pages = await db.value('PRAGMA page_count');
      await db.customStatement('PRAGMA max_page_count = $pages');
      // The pages that exist have some room left.
      var before = await everything();
      var result = await trade(TradeSide.buy, 1, id: 'full-0');
      var n = 0;
      while (result is OrderDone && n < 500) {
        before = await everything();
        result = await trade(TradeSide.buy, 1, id: 'full-${++n}');
      }
      expect(result, rejectedWith(TradeError.storage));
      expect(await everything(), before);

      await db.customStatement('PRAGMA max_page_count = 1000000');
      final retried = await done(trade(TradeSide.buy, 1, id: 'full-$n'));
      expect(retried.id, n + 1);
    });

    test('a constraint failure is thrown, not reported as storage', () async {
      await useFile();
      final before = await everything();
      // With ROLLBACK, SQLite ends the transaction before drift can.
      for (final action in ['ABORT', 'ROLLBACK']) {
        await db.customStatement('CREATE TRIGGER boom BEFORE INSERT '
            "ON positions BEGIN SELECT RAISE($action, 'boom'); END");
        await expectLater(
            trade(TradeSide.buy, 1),
            throwsA(predicate<Object>((e) {
              final cause = ledgerErrorCause(e);
              return cause is SqliteException && cause.resultCode == 19;
            }, 'a constraint failure')));
        await db.customStatement('DROP TRIGGER boom');
        expect(await everything(), before);
      }
      await done(trade(TradeSide.buy, 1));
    });
  });
}
