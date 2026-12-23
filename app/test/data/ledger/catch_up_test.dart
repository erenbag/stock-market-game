import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;
import 'package:stockgame/data/ledger/ledger_database.dart';
import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/domain/catch_up_result.dart';
import 'package:stockgame/domain/trade_math.dart';

import '../../support/hand_snapshot.dart';
import '../../support/ledger_harness.dart';
import '../../support/trading_desk.dart';

/// C1 falls below 40.00 at 12:00:30.
MarketSnapshot falling({
  List<DividendRecord> dividends = const [],
  Map<String, List<(int, int)>> navs = const {},
}) =>
    handSnapshot(windows: [
      ticksFrom(noon, {
        'C1': [4210, 4300, 4100, 3950, 3900],
        'C2': [100, 100, 100, 100, 100],
      }),
    ], dividends: dividends, navs: navs);

void main() {
  late TradingDesk desk;

  /// Ten C1 with a stop at 40.00.
  Future<void> open(MarketSnapshot market) async {
    desk = await TradingDesk.inMemory(market);
    await desk.buy(10);
    await desk.stop(10, 4000);
  }

  Future<List<String>> visit(int nowMs) async =>
      [...(await desk.catchUp(nowMs)).events.map(describeApplied)];

  test('T-09 retroactive_stop_loss_applied_once', () async {
    await open(falling());
    final result = await desk.catchUp(noon + 49999);
    expect(result.pending, isFalse);
    final sold = result.events.single as StopSold;
    expect((sold.timeMs, sold.order.status, sold.order.closedMs),
        (noon + 30000, StopOrderStatus.triggered, noon + 30000));
    final trade = sold.trade;
    expect((trade.clientOrderId, trade.source, trade.stopOrderId),
        ('stop:1', TradeSource.stopLoss, 1));
    expect((trade.timeMs, trade.qty, trade.priceKurus),
        (noon + 30000, 10, 3950));
    expect((trade.grossKurus, trade.commissionKurus), (39500, 40));
    final account = await desk.store.load();
    // 9 957 858 + 39 460
    expect((account.cashKurus, account.cursorMs), (9997318, noon + 40000));
    expect(account.positions, isEmpty);
    expect(account.activeStops, isEmpty);
    expect(await desk.orders('stop_orders'), [('triggered', noon + 30000)]);

    final before = await desk.everything();
    final again = await desk.catchUp(noon + 49999);
    expect(again.events, isEmpty);
    expect(again.pending, isFalse);
    expect(await desk.everything(), before);
  });

  test('T-12 events_applied_in_time_order', () async {
    for (final (ex, events, cash) in [
      (
        noon + 40000,
        ['30 stop 1 triggered: 10 at 3950'],
        9997318,
      ),
      (
        noon + 20000,
        ['20 C1 pays 10 x 85 = 850', '30 stop 1 triggered: 10 at 3950'],
        9998168,
      ),
      // At the same tick the dividend comes first.
      (
        noon + 30000,
        ['30 C1 pays 10 x 85 = 850', '30 stop 1 triggered: 10 at 3950'],
        9998168,
      ),
    ]) {
      await open(falling(dividends: [dividend(ex, 85)]));
      expect(await visit(noon + 40000), events);
      expect(await desk.cash(), cash);
    }
  });

  group('dividends', () {
    test('T-10 dividend_applied_once_with_qty_at_ex', () async {
      desk = await TradingDesk.inMemory(
          falling(dividends: [dividend(noon + 10000, 85)]));
      await desk.buy(10);
      // Bought on the ex tick: not entitled.
      await desk.buy(5, at: noon + 10000);
      await desk.buy(5, company: 'C2', at: noon + 10000);
      expect(await visit(noon + 40000), isEmpty);
      expect(
          await desk.db.rows('SELECT company_id, ex_ms, status, qty_held, '
              'amount_per_share_kurus, amount_kurus FROM dividend_payouts'),
          [
            {
              'company_id': 'C1',
              'ex_ms': noon + 10000,
              'status': 'paid',
              'qty_held': 10,
              'amount_per_share_kurus': 85,
              'amount_kurus': 850,
            }
          ]);
      expect(
          await desk.db.rows('SELECT time_ms, amount_kurus, '
              "balance_after_kurus FROM cash_ledger WHERE kind = 'dividend'"),
          [
            {
              'time_ms': noon + 10000,
              'amount_kurus': 850,
              'balance_after_kurus': 9958708,
            }
          ]);
      // It is income; the cost stays 42 142 + 21 500 + 22.
      expect((await desk.store.load()).position('C1')?.costBasisKurus, 63664);
    });

    test('nothing is paid on shares bought on the ex tick only', () async {
      desk = await TradingDesk.inMemory(
          falling(dividends: [dividend(noon + 10000, 85)]));
      await desk.buy(10, at: noon + 10000);
      expect(await visit(noon + 40000), isEmpty);
      expect(await desk.db.rows('SELECT * FROM dividend_payouts'), isEmpty);
    });

    test('T-20 zero_dividend_skipped_once', () async {
      desk = await TradingDesk.inMemory(
          falling(dividends: [dividend(noon + 10000, 0)]));
      await desk.buy(10);
      expect(await visit(noon + 20000), ['10 C1 pays 10 x 0 = 0']);
      expect(await visit(noon + 40000), isEmpty);
      expect(await desk.db.rows('SELECT status FROM dividend_payouts'), [
        {'status': 'skipped'}
      ]);
      expect(await desk.cash(), 9957858);
    });

    test('one that is already recorded is passed over', () async {
      desk = await TradingDesk.inMemory(
          falling(dividends: [dividend(noon + 10000, 85)]));
      await desk.buy(10);
      await desk.db.run('INSERT INTO dividend_payouts VALUES '
          "(1, 'C1', ${noon + 10000}, 'skipped', 10, 0, 0)");
      expect(await visit(noon + 40000), isEmpty);
      expect(await desk.cash(), 9957858);
      expect(await desk.cursor(), noon + 40000);
    });
  });

  test('T-30 same_instant_events_all_applied_once', () async {
    const at = noon + 30000;
    desk = await TradingDesk.inMemory(falling(
      dividends: [dividend(at, 2, company: 'C2'), dividend(at, 85)],
      navs: {
        'F1': [(noon, 10250), (at, 10250)],
      },
    ));
    await desk.buy(10);
    await desk.buy(10, company: 'C2');
    await desk.stop(10, 4000);
    await desk.buyFund(10000);
    const events = [
      '30 C1 pays 10 x 85 = 850',
      '30 C2 pays 10 x 2 = 20',
      '30 fund 1 filled: buy 97560975 for 10000',
      '30 stop 1 triggered: 10 at 3950',
    ];
    expect(await visit(at), events);
    // 10 000 000 - 42 142 - 1 001 + 850 + 20 - 10 010 + 39 460
    expect(await desk.cash(), 9987177);
    final before = await desk.everything();
    expect(await visit(at), isEmpty);
    expect(await desk.everything(), before);
  });

  group('all or nothing', () {
    final market = falling(dividends: [dividend(noon + 20000, 85)]);

    test('an error halfway writes no event and no cursor', () async {
      await open(market);
      final before = await desk.everything();
      await desk.db.customStatement('CREATE TRIGGER boom BEFORE UPDATE '
          "ON stop_orders BEGIN SELECT RAISE(ABORT, 'boom'); END");
      await expectLater(desk.catchUp(noon + 40000), throwsSql('boom'));
      // An order that runs into it throws as well and writes nothing.
      await expectLater(desk.buy(1, at: noon + 40000), throwsSql('boom'));
      expect(await desk.everything(), before);

      await desk.db.customStatement('DROP TRIGGER boom');
      await desk.catchUp(noon + 40000);
      final after = await desk.everything();
      await open(market);
      await desk.catchUp(noon + 40000);
      expect(after, await desk.everything());
    });

    test('an amount outside int64 is thrown, also from an order', () async {
      for (final perShare in [
        9223372036854775807, // the dividend itself
        922337203685477580, // the balance after it
      ]) {
        desk = await TradingDesk.inMemory(
            falling(dividends: [dividend(noon + 10000, perShare)]));
        await desk.buy(10);
        final before = await desk.everything();
        final overflows = throwsA(isA<TradeOverflow>());
        await expectLater(desk.catchUp(noon + 20000), overflows);
        await expectLater(desk.buy(1, at: noon + 20000), overflows);
        await expectLater(desk.stop(1, 1, at: noon + 20000), overflows);
        await expectLater(desk.buyFund(1, at: noon + 20000), overflows);
        await expectLater(desk.cancelStop(1, at: noon + 20000), overflows);
        await expectLater(desk.cancelFund(1, at: noon + 20000), overflows);
        expect(await desk.everything(), before);
      }
    });

    test('a trade that is already there for an open order is an error',
        () async {
      desk = await TradingDesk.inMemory(market);
      await desk.buy(10, id: 'stop:1');
      await desk.stop(10, 4000);
      final before = await desk.everything();
      await expectLater(desk.catchUp(noon + 40000), throwsStateError);
      expect(await desk.everything(), before);
    });
  });

  group('a stop that has nothing to sell is void', () {
    test('no shares', () async {
      desk = await TradingDesk.inMemory(falling());
      // The store closes the order with the last share; this one it missed.
      await desk.db.run("INSERT INTO stop_orders VALUES "
          "(1, 's', 'C1', 10, 4000, 'active', $noon, NULL)");
      expect(await visit(noon + 40000), ['30 stop 1 voided']);
      expect(await desk.orders('stop_orders'), [('void', noon + 30000)]);
      expect(await desk.cash(), 10000000);
    });

    test('a price of 0', () async {
      await open(falling());
      desk.market = handSnapshot(windows: [
        ticksFrom(noon, {
          'C1': [4210, 0, 4210],
        }),
      ]);
      expect(await visit(noon + 20000), ['10 stop 1 voided']);
      expect((await desk.store.load()).positions.single.qty, 10);
    });
  });

  test('without news from the market nothing happens', () async {
    await open(falling());
    final before = await desk.everything();
    for (final (market, now) in [
      (handSnapshot(), noon + 40000),
      (falling(), noon),
      (falling(), noon + 9999),
      (falling(), noon - 1),
    ]) {
      desk.market = market;
      final result = await desk.catchUp(now);
      expect(result.events, isEmpty);
      expect(result.pending, isFalse);
    }
    expect(await desk.everything(), before);
  });

  test('after the end of the data the last tick is the target', () async {
    await open(falling());
    expect(await visit(noon + 99999999), ['30 stop 1 triggered: 10 at 3950']);
    expect(await desk.cursor(), noon + 40000);
  });

  group('orders and cancellations are rejected before their own checks', () {
    /// Everything the player can do, with ids and numbers that would work.
    Map<String, Future<OrderResult> Function()> actions(int at) => {
          'buy': () => desk.buy(1, at: at),
          'sell': () => desk.sell(1, at: at),
          'stop': () => desk.stop(1, 50, company: 'C2', at: at),
          'fund buy': () => desk.buyFund(100, at: at),
          'fund sale': () => desk.sellFund(1, at: at),
          'cancel stop': () => desk.cancelStop(1, at: at),
          'cancel fund': () => desk.cancelFund(1, at: at),
        };

    Future<void> expectAll(TradeError error, int at) async {
      for (final MapEntry(key: name, value: act) in actions(at).entries) {
        expect(await act(), rejectedWith(error), reason: name);
      }
    }

    const navs = {
      'F1': [(noon, 10250), (nav1, 10250)],
    };

    /// 12:00:00 to 12:00:20, then again from 13:00.
    MarketSnapshot withHole() => handSnapshot(
          windows: [
            ticksFrom(noon, {
              'C1': [4210, 4300, 4100],
              'C2': [100, 100, 100],
            }),
            ticksFrom(noon + 3600000, {
              'C1': [4100, 4100],
              'C2': [100, 100],
            }),
          ],
          navs: navs,
          dividends: [dividend(noon + 10000, 85)],
        );

    Future<void> openAll(MarketSnapshot market) async {
      await open(market);
      await desk.buy(10, company: 'C2');
      await desk.buyFund(10000);
    }

    test('T-21 trade_rejected_while_event_unapplied', () async {
      await openAll(withHole());
      const later = noon + 3610000;
      final result = await desk.catchUp(later);
      // What lies before the hole is applied, the cursor stops there.
      expect(result.pending, isTrue);
      expect(result.events.map(describeApplied), ['10 C1 pays 10 x 85 = 850']);
      expect(await desk.cursor(), noon + 20000);
      final before = await desk.everything();
      await expectAll(TradeError.eventsPending, later);
      expect(await desk.everything(), before);

      // The missing hour arrives: it hides a fall to 39.00.
      desk.market = handSnapshot(
        windows: [
          ticksFrom(noon, {
            'C1': [4210, 4300, 4100, for (var i = 3; i < 360; i++) 3900],
            'C2': List.filled(360, 100),
          }),
          ...withHole().windows.skip(1),
        ],
        navs: navs,
      );
      // The event first, then the order.
      expect(await desk.sell(1, at: later),
          rejectedWith(TradeError.insufficientQty));
      expect(await desk.orders('stop_orders'), [('triggered', noon + 30000)]);
      expect(await desk.cursor(), later);
      expect(await desk.buy(1, at: later), isA<OrderDone>());
    });

    test('events before the hole are kept when an order meets it', () async {
      await openAll(withHole());
      expect(await desk.buy(1, at: noon + 3610000),
          rejectedWith(TradeError.eventsPending));
      expect(await desk.cursor(), noon + 20000);
      expect(await desk.db.rows('SELECT amount_kurus FROM dividend_payouts'), [
        {'amount_kurus': 850}
      ]);
    });

    test('T-23 now behind the cursor is clockBehind', () async {
      await openAll(withHole());
      await desk.catchUp(noon + 20000);
      final before = await desk.everything();
      await expectAll(TradeError.clockBehind, noon + 19999);
      expect(await desk.everything(), before);
    });

    test('no tick that covers now is noPrice', () async {
      await openAll(withHole());
      final before = await desk.everything();
      await expectAll(TradeError.noPrice, noon + 30000);
      expect(await desk.everything(), before);
    });
  });

  group('on a file', () {
    test('a locked database is thrown by catchUp and rejects orders', () async {
      final temp = TempLedger.create();
      desk = await TradingDesk.onFile(temp, falling());
      await desk.buy(10);
      await desk.stop(10, 4000);
      final before = await desk.everything();
      final other = sqlite3.open(temp.file.path);
      addTearDown(other.close);
      other.execute('BEGIN IMMEDIATE');
      await expectLater(desk.catchUp(noon + 40000),
          throwsA(predicate<Object>(isLedgerStorageFailure)));
      for (final result in [
        await desk.stop(1, 1),
        await desk.buyFund(1),
        await desk.cancelStop(1),
        await desk.cancelFund(1),
      ]) {
        expect(result, rejectedWith(TradeError.storage));
      }
      other.execute('ROLLBACK');
      expect(await desk.everything(), before);
      expect(await visit(noon + 40000), ['30 stop 1 triggered: 10 at 3950']);
    });

    test('400 days away with 20 stops and 280 dividends is fast', () async {
      const day = 86400000;
      const hour = 3600000;
      const today = nav1 - day; // start of the market day of noon
      const from = today - 400 * day;
      final ids = [for (var i = 0; i < 20; i++) 'S${i + 10}'];
      List<Candle> flat(int start, int end, int size, {int? lowAt}) => [
            for (var t = start; t < end; t += size)
              Candle(
                  tMs: t, o: 4200, h: 4200, l: t == lowAt ? 3900 : 4200,
                  c: 4200),
          ];
      final desk = await TradingDesk.onFile(
        TempLedger.create(),
        handSnapshot(
          windows: [
            ticksFrom(from, {
              for (final id in ids) id: [4200],
            }),
            for (var t = noon - 2 * day; t <= noon; t += 6 * hour)
              ticksFrom(t, {for (final id in ids) id: List.filled(2160, 4200)}),
          ],
          c1h: {
            for (final id in ids)
              id: flat(noon - 31 * day, noon + 6 * hour, hour),
          },
          c1d: {
            for (final (i, id) in ids.indexed)
              // Every other stock falls below its stop once.
              id: flat(from, today + day, day,
                  lowAt: i.isEven ? today - (40 + 10 * i) * day : null),
          },
          dividends: [
            for (var d = 14; d < 400; d += 28)
              for (final id in ids)
                dividend(from + d * day + 9 * hour, 85, company: id),
          ],
        ),
        startMs: from,
      );
      for (final id in ids) {
        await desk.buy(10, company: id, at: from);
        await desk.stop(10, 4000, company: id, at: from);
      }
      final watch = Stopwatch()..start();
      final result = await desk.catchUp(noon + hour);
      watch.stop();
      // ignore: avoid_print
      print('catch-up on a file: ${result.events.length} events in '
          '${watch.elapsedMilliseconds} ms');
      expect(result.pending, isFalse);
      expect(result.events.whereType<StopSold>(), hasLength(10));
      expect(await desk.cursor(), noon + hour);
      // A generous limit: it only catches work that grows with the square.
      expect(watch.elapsedMilliseconds, lessThan(5000));
    });
  });
}
