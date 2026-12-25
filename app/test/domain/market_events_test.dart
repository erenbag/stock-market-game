import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/domain/market_events.dart';

import '../support/hand_snapshot.dart';

const int sec = 1000;
const int hour = 3600000;
const int day = 86400000;

/// 2026-12-31 21:00 UTC, the start of a market day.
const int d0 = 1798750800000;

/// 2027-01-01 00:00 UTC, the start of a tick window.
const int w0 = 1798761600000;

StopOrder stop(int id, int trigger,
        {String company = 'A', required int created}) =>
    StopOrder(
      id: id,
      clientOrderId: 's$id',
      instrumentId: company,
      qty: 10,
      triggerPriceKurus: trigger,
      status: StopOrderStatus.active,
      createdMs: created,
    );

FundOrder fundOrder(int id, {String fund = 'F', required int created}) =>
    FundOrder(
      id: id,
      clientOrderId: 'f$id',
      fundId: fund,
      side: TradeSide.buy,
      amountKurus: 10000,
      status: FundOrderStatus.pending,
      createdMs: created,
    );

AccountState account(
  int cursor, {
  List<String> held = const ['A'],
  List<StopOrder> stops = const [],
  List<FundOrder> funds = const [],
}) =>
    AccountState(
      cashKurus: 10000000,
      positions: [
        for (final id in held)
          Position(
              instrumentId: id,
              kind: InstrumentKind.stock,
              qty: 10,
              costBasisKurus: 40000),
      ],
      activeStops: stops,
      pendingFundOrders: funds,
      cursorMs: cursor,
      startingCashKurus: 10000000,
    );

TickWindow ticks(int start, List<int> prices, {String company = 'A'}) =>
    TickWindow(startMs: start, stepMs: 10000, prices: {company: prices});

/// [hours] of ticks at 4200, except the prices in [at] (time -> price).
TickWindow flatTicks(int start, int hours,
        {String company = 'A', Map<int, int> at = const {}}) =>
    ticks(
      start,
      [
        for (var t = start; t < start + hours * hour; t += 10 * sec)
          at[t] ?? 4200,
      ],
      company: company,
    );

Candle candle(int t, int o, int h, int l, int c) =>
    Candle(tMs: t, o: o, h: h, l: l, c: c);

/// Candles at 4200 from [from] up to [to] (exclusive), except those in [but].
List<Candle> flatCandles(int from, int to, int size,
    {List<Candle> but = const [], Set<int> without = const {}}) {
  final special = {for (final c in but) c.tMs: c};
  return [
    for (var t = from; t < to; t += size)
      if (!without.contains(t)) special[t] ?? candle(t, 4200, 4200, 4200, 4200),
  ];
}

DividendRecord dividend(int ex, int amount, {String company = 'A'}) =>
    DividendRecord(
        companyId: company,
        announceMs: ex - 172800000,
        exMs: ex,
        amountPerShareKurus: amount);

String describe(MarketEvent e) => switch (e) {
      DividendDue() =>
        '${e.timeMs} dividend ${e.companyId} ${e.amountPerShareKurus}',
      FundFillDue() => '${e.timeMs} fund ${e.orderId} ${e.navE4}',
      StopHit() => '${e.timeMs} stop ${e.orderId} ${e.priceKurus}',
    };

String? first(MarketSnapshot s, AccountState state, int until) {
  final e = nextEvent(s, state,
      after: EventKey.afterCursor(state.cursorMs), untilMs: until);
  return e == null ? null : describe(e);
}

/// The loop Task 6 runs, without a database: a triggered stop sells everything
/// and a filled order is closed.
({List<MarketEvent> events, AccountState state}) catchUp(
    MarketSnapshot s, AccountState start, int until) {
  var state = start;
  var after = EventKey.afterCursor(start.cursorMs);
  final events = <MarketEvent>[];
  AccountState next({int? cursor, StopHit? hit, FundFillDue? fill}) {
    final sold = hit == null
        ? null
        : state.activeStops.firstWhere((o) => o.id == hit.orderId).instrumentId;
    return AccountState(
      cashKurus: state.cashKurus,
      positions: [
        for (final p in state.positions)
          if (p.instrumentId != sold) p,
      ],
      activeStops: [
        for (final o in state.activeStops)
          if (o.id != hit?.orderId) o,
      ],
      pendingFundOrders: [
        for (final o in state.pendingFundOrders)
          if (o.id != fill?.orderId) o,
      ],
      cursorMs: cursor ?? state.cursorMs,
      startingCashKurus: state.startingCashKurus,
    );
  }

  while (true) {
    final e = nextEvent(s, state, after: after, untilMs: until);
    if (e == null) break;
    events.add(e);
    after = e.key;
    state = switch (e) {
      DividendDue() => state,
      FundFillDue() => next(fill: e),
      StopHit() => next(hit: e),
    };
  }
  return (
    events: events,
    state: next(cursor: coveredUntilMs(s, state, untilMs: until)),
  );
}

List<String> all(MarketSnapshot s, AccountState state, int until) =>
    [for (final e in catchUp(s, state, until).events) describe(e)];

void main() {
  test('events are ordered by time, kind, then id', () {
    final keys = [
      const EventKey(100, MarketEventKind.dividend, companyId: 'A'),
      const EventKey(100, MarketEventKind.dividend, companyId: 'B'),
      const EventKey(100, MarketEventKind.fundFill, orderId: 2),
      const EventKey(100, MarketEventKind.fundFill, orderId: 10),
      const EventKey(100, MarketEventKind.stop, orderId: 1),
      const EventKey.afterCursor(100),
      const EventKey(101, MarketEventKind.dividend, companyId: 'A'),
    ];
    for (var i = 0; i < keys.length; i++) {
      for (var j = 0; j < keys.length; j++) {
        expect(keys[i].compareTo(keys[j]).sign, (i - j).sign, reason: '$i $j');
      }
    }
  });

  group('stop-loss from ticks', () {
    String? run(List<int> prices, {int? created, int? until}) => first(
          handSnapshot(windows: [ticks(w0, prices)]),
          account(w0, stops: [stop(1, 4000, created: created ?? w0)]),
          until ?? w0 + 30 * sec,
        );

    test('fires at the price of the first tick at or below the trigger', () {
      expect(run([4100, 4050, 3950, 3900]), '1798761620000 stop 1 3950');
      expect(run([4100, 4050, 4000, 3900]), '1798761620000 stop 1 4000');
      expect(run([4100, 4050, 4001, 4001]), isNull);
    });

    test('ticks up to the order do not count', () {
      expect(run([3900, 4100, 4100, 4100], created: w0 + 5 * sec), isNull);
      // Created exactly at the second tick.
      expect(run([4100, 3900, 4100, 4100], created: w0 + 10 * sec), isNull);
      expect(run([4100, 3900, 3950, 4100], created: w0 + 10 * sec),
          '1798761620000 stop 1 3950');
    });

    test('a tick after "now" is not returned', () {
      expect(run([4100, 4100, 3950, 3950], until: w0 + 19 * sec), isNull);
      expect(run([4100, 4100, 3950, 3950], until: w0 + 20 * sec),
          '1798761620000 stop 1 3950');
    });

    test('the first tick of the next window follows the last of this one', () {
      final s = handSnapshot(windows: [
        ticks(w0, [4100, 4100]),
        ticks(w0 + 20 * sec, [3990, 3980]),
      ]);
      expect(all(s, account(w0, stops: [stop(1, 4000, created: w0)]),
              w0 + 30 * sec),
          ['1798761620000 stop 1 3990']);
    });
  });

  group('stop-loss from candles', () {
    // Hourly candles start at 10:00 of a market day, ticks at w0.
    const hourlyFrom = d0 - 31 * day + 10 * hour;
    const now = w0 + hour;

    MarketSnapshot market({
      List<Candle> hours = const [],
      List<Candle> days = const [],
      Map<int, int> tickAt = const {},
    }) =>
        handSnapshot(
          windows: [flatTicks(w0, 6, at: tickAt)],
          c1h: {'A': flatCandles(hourlyFrom, w0 + 6 * hour, hour, but: hours)},
          c1d: {'A': flatCandles(d0 - 100 * day, d0 + day, day, but: days)},
        );

    List<String> run(MarketSnapshot s, int cursor, {int? created}) => all(
        s,
        account(cursor, stops: [stop(1, 4000, created: created ?? cursor)]),
        now);

    test('an hourly candle fires at the trigger, or at an open below it', () {
      // 2026-12-29 00:00 UTC; its last tick is 00:59:50.
      const t = 1798502400000;
      const cursor = d0 - 5 * day;
      expect(run(market(hours: [candle(t, 4100, 4150, 3900, 4050)]), cursor),
          ['1798505990000 stop 1 4000']);
      expect(run(market(hours: [candle(t, 3800, 4150, 3700, 4050)]), cursor),
          ['1798505990000 stop 1 3800']);
      expect(run(market(hours: [candle(t, 4100, 4150, 4000, 4050)]), cursor),
          ['1798505990000 stop 1 4000']);
      expect(run(market(hours: [candle(t, 4100, 4150, 4001, 4050)]), cursor),
          isEmpty);
    });

    test('a daily candle is used before the hourly ones', () {
      // 2026-11-21 21:00 UTC; its last tick is 20:59:50 the next day.
      const t = 1795294800000;
      expect(
          run(market(days: [candle(t, 4100, 4150, 3900, 4050)]), d0 - 41 * day),
          ['1795381190000 stop 1 4000']);
    });

    test('in the hour of the order only the close counts', () {
      const t = d0 - 5 * day + 4 * hour;
      const created = t + 1800 * sec;
      expect(
          run(market(hours: [candle(t, 4100, 4200, 3900, 4100)]), created - sec,
              created: created),
          isEmpty);
      expect(
          run(market(hours: [candle(t, 4100, 4200, 3900, 3950)]), created - sec,
              created: created),
          ['1798336790000 stop 1 3950']);
    });

    test('a close exactly at the trigger fires in the hour of the order', () {
      const t = d0 - 5 * day + 4 * hour;
      const created = t + 1800 * sec;
      List<String> closeAt(int c) => run(
          market(hours: [candle(t, 4100, 4200, 3900, c)]), created - sec,
          created: created);
      expect(closeAt(4000), ['1798336790000 stop 1 4000']);
      expect(closeAt(4001), isEmpty);
    });

    test('in the hour and the day of the cursor only the close counts', () {
      const h = d0 - 5 * day + 4 * hour;
      const d = d0 - 41 * day;
      List<String> hourly(int c) => run(
          market(hours: [candle(h, 4100, 4200, 3900, c)]), h + 10 * sec,
          created: h - day);
      List<String> daily(int c) => run(
          market(days: [candle(d, 4100, 4200, 3900, c)]), d + 5 * hour,
          created: d - day);
      expect(hourly(4100), isEmpty);
      expect(hourly(3950), ['1798336790000 stop 1 3950']);
      expect(daily(4100), isEmpty);
      expect(daily(3950), ['1795294790000 stop 1 3950']);
    });

    test('the bucket rule at its edges', () {
      const h = d0 - 5 * day + 4 * hour;
      final s = market(hours: [candle(h, 4100, 4200, 3900, 4100)]);
      // The cursor is the last tick before the hour: the hour is whole.
      expect(run(s, h - 10 * sec), ['1798336790000 stop 1 4000']);
      // Its first tick is already behind the cursor.
      expect(run(s, h), isEmpty);
      // The hour is over.
      expect(run(s, h + 3590 * sec), isEmpty);
    });

    test('the day in which hourly candles start is read from the daily one', () {
      const partial = d0 - 31 * day;
      expect(
          run(market(days: [candle(partial, 4100, 4200, 3900, 4100)]),
              partial - 10 * sec),
          ['1796158790000 stop 1 4000']);
      // Once is enough: the hours of that day are not read as well.
      expect(
          run(
              market(
                hours: [candle(partial + 12 * hour, 4100, 4200, 3900, 4100)],
                days: [candle(partial, 4100, 4200, 3900, 4100)],
              ),
              partial - 10 * sec),
          ['1796158790000 stop 1 4000']);
      // A cursor inside that day continues with the finer hours.
      expect(
          run(
              market(
                hours: [candle(partial + 12 * hour, 4100, 4200, 3900, 4100)],
                days: [candle(partial, 4100, 4200, 3900, 4100)],
              ),
              partial + 11 * hour),
          ['1796119190000 stop 1 4000']);
    });

    // In these the day starts at 1796072400000 and its hours at +10 h; the
    // candle of +12 h ends at 1796119190000.
    const dipHour = 1796115600000;

    test('hours that start later in the day of the cursor are still read', () {
      final s = market(hours: [candle(dipHour, 4100, 4200, 3900, 4100)]);
      // +3 h, +9 h, the last tick before +10 h, +10 h and +11 h.
      for (final cursor in [
        1796083200000,
        1796104800000,
        1796108390000,
        1796108400000,
        1796112000000,
      ]) {
        final r = catchUp(
            s,
            account(cursor, stops: [stop(1, 4000, created: cursor - hour)]),
            now);
        expect(r.events.map(describe), ['1796119190000 stop 1 4000'],
            reason: '$cursor');
        expect(r.state.cursorMs, 1798765200000);
      }
    });

    test('hours that start later in the day of the order are still read', () {
      final s = market(hours: [candle(dipHour, 4100, 4200, 3900, 4100)]);
      for (final created in [1796083205000, 1796104805000]) {
        expect(run(s, 1796072390000, created: created),
            ['1796119190000 stop 1 4000'],
            reason: '$created');
      }
    });

    test('such an hour comes before the close of the day', () {
      final s = market(
        hours: [candle(dipHour, 4100, 4200, 3900, 4100)],
        days: [candle(1796072400000, 4200, 4200, 3900, 3950)],
      );
      expect(run(s, 1796083200000), ['1796119190000 stop 1 4000']);
    });

    group('an hour is missing after the cursor of the same day', () {
      // The day starts at 1798318800000, the cursor is at +11 h.
      const start = 1798318800000;
      const cursor = 1798358400000;
      MarketSnapshot holed(Set<int> without, {int close = 4100}) =>
          handSnapshot(
            windows: [flatTicks(w0, 6)],
            c1h: {
              'A': flatCandles(start, w0, hour,
                  // +16 h
                  but: [candle(1798376400000, 4100, 4200, 3900, 4100)],
                  without: without),
            },
            c1d: {
              'A': [candle(start, 4200, 4200, 3900, close)],
            },
          );

      test('the hours behind it are read', () {
        // +14 h and +15 h.
        final s = holed({1798369200000, 1798372800000}, close: 3950);
        expect(run(s, cursor), ['1798379990000 stop 1 4000']);
      });

      test('a target inside it waits before it', () {
        final s = holed({1798369200000, 1798372800000});
        final state = account(cursor, stops: [stop(1, 4000, created: cursor)]);
        expect(coveredUntilMs(s, state, untilMs: 1798376380000), 1798369190000);
        expect(coveredUntilMs(s, state, untilMs: 1798376390000), 1798376390000);
      });

      test('with nothing finer behind it the close of the day counts', () {
        // From +16 h to the end of the day.
        final rest = {for (var h = 16; h < 24; h++) start + h * hour};
        expect(run(holed(rest), cursor), isEmpty);
        expect(run(holed(rest, close: 3950), cursor),
            ['1798405190000 stop 1 3950']);
      });
    });

    test('nothing is lost or doubled where the sources meet', () {
      const cursor = d0 - 41 * day;
      // Last day before the hours, first hour, last hour before the ticks and
      // first tick.
      const firstHour = d0 - 30 * day;
      expect(
          run(market(days: [candle(firstHour - day, 4100, 4200, 3900, 4100)]),
              cursor),
          ['1796158790000 stop 1 4000']);
      expect(
          run(market(hours: [candle(firstHour, 4100, 4200, 3900, 4100)]),
              cursor),
          ['1796162390000 stop 1 4000']);
      expect(
          run(market(hours: [candle(w0 - hour, 4100, 4200, 3900, 4100)]),
              cursor),
          ['1798761590000 stop 1 4000']);
      expect(run(market(tickAt: {w0: 3990}), cursor),
          ['1798761600000 stop 1 3990']);
      // Hourly candles that ticks also cover are not read.
      expect(run(market(hours: [candle(w0, 4100, 4200, 3900, 4100)]), cursor),
          isEmpty);
    });
  });

  group('the price of a stop-loss from a candle', () {
    // 2026-12-29 00:00 UTC; its last tick is 00:59:50.
    const h = 1798502400000;
    // 2026-11-21 21:00 UTC; its last tick is 20:59:50 the next day.
    const d = 1795294800000;

    List<String> hourly(int o, int hi, int l, int c, {int cursor = h - 10000}) =>
        all(
            handSnapshot(c1h: {
              'A': [candle(h, o, hi, l, c)],
            }),
            account(cursor, stops: [stop(1, 9000, created: cursor)]),
            1798505990000);
    List<String> daily(int o, int hi, int l, int c, {int cursor = d - 10000}) =>
        all(
            handSnapshot(c1d: {
              'A': [candle(d, o, hi, l, c)],
            }),
            account(cursor, stops: [stop(1, 9000, created: cursor)]),
            1795381190000);

    test('a whole hour: the lowest of open, trigger and close', () {
      expect(hourly(9500, 9600, 8000, 8200), ['1798505990000 stop 1 8200']);
      expect(hourly(9500, 9600, 8900, 9300), ['1798505990000 stop 1 9000']);
      expect(hourly(8800, 9200, 8700, 9100), ['1798505990000 stop 1 8800']);
      expect(hourly(8800, 8900, 8400, 8500), ['1798505990000 stop 1 8500']);
      expect(hourly(9500, 9600, 9001, 9100), isEmpty);
      // The ledger voids an order at a price of 0, as it does for a tick.
      expect(hourly(9500, 9600, 0, 0), ['1798505990000 stop 1 0']);
    });

    test('a whole day: the lowest of open, trigger and close', () {
      expect(daily(9500, 9600, 8000, 8200), ['1795381190000 stop 1 8200']);
      expect(daily(9500, 9600, 8900, 9300), ['1795381190000 stop 1 9000']);
      expect(daily(8800, 9200, 8700, 9100), ['1795381190000 stop 1 8800']);
      expect(daily(8800, 8900, 8400, 8500), ['1795381190000 stop 1 8500']);
      expect(daily(9500, 9600, 9001, 9100), isEmpty);
    });

    test('a candle entered in the middle: the close, even above the open', () {
      const inHour = h + 1800 * sec;
      const inDay = d + 5 * hour;
      expect(hourly(9500, 9600, 8000, 8200, cursor: inHour),
          ['1798505990000 stop 1 8200']);
      expect(hourly(8400, 8900, 8300, 8500, cursor: inHour),
          ['1798505990000 stop 1 8500']);
      expect(hourly(8800, 9200, 8700, 9100, cursor: inHour), isEmpty);
      expect(daily(9500, 9600, 8000, 8200, cursor: inDay),
          ['1795381190000 stop 1 8200']);
      expect(daily(8400, 8900, 8300, 8500, cursor: inDay),
          ['1795381190000 stop 1 8500']);
      expect(daily(8800, 9200, 8700, 9100, cursor: inDay), isEmpty);
    });

    test('one visit and two visits sell at the same price', () {
      final s = handSnapshot(c1h: {
        'A': [
          candle(h - hour, 9500, 9600, 9400, 9500),
          candle(h, 9500, 9600, 8000, 8200),
        ],
      });
      const cursor = h - hour - 10 * sec;
      const end = h + 3590 * sec;
      final state = account(cursor, stops: [stop(1, 9000, created: cursor)]);
      expect(all(s, state, end), ['1798505990000 stop 1 8200']);
      for (final middle in [h - 1800 * sec, h - 10 * sec, h + 1800 * sec]) {
        final first = catchUp(s, state, middle);
        expect(first.events, isEmpty);
        expect(all(s, first.state, end), ['1798505990000 stop 1 8200'],
            reason: '$middle');
      }
    });

    test('ticks of the same hour still give the price of the first hit', () {
      final s = handSnapshot(
        windows: [
          ticks(h, [
            for (var i = 0; i < 360; i++) i < 100 ? 9500 : i < 200 ? 8900 : 8200,
          ]),
        ],
        c1h: {
          'A': [candle(h, 9500, 9500, 8200, 8200)],
        },
      );
      const cursor = h - 10 * sec;
      expect(
          all(s, account(cursor, stops: [stop(1, 9000, created: cursor)]),
              h + 3590 * sec),
          ['1798503400000 stop 1 8900']);
    });
  });

  group('dividends', () {
    const ex = d0 + 9 * hour; // 06:00 UTC
    final s = handSnapshot(dividends: [dividend(ex, 85)]);

    test('due for a held stock only', () {
      expect(first(s, account(d0), ex), '1798783200000 dividend A 85');
      expect(first(s, account(d0, held: ['B']), ex), isNull);
      expect(first(s, account(d0, held: []), ex), isNull);
    });

    test('not after now, and not at the cursor (bought on the ex tick)', () {
      expect(first(s, account(d0), ex - 1), isNull);
      expect(first(s, account(ex), ex + day), isNull);
      expect(first(s, account(ex - 10 * sec), ex + day), '1798783200000 dividend A 85');
    });

    test('a zero amount is still an event', () {
      expect(
          first(handSnapshot(dividends: [dividend(ex, 0)]), account(d0), ex),
          '1798783200000 dividend A 0');
    });

    test('a stop at 05:00 comes before a dividend at 06:00 and ends it', () {
      final market = handSnapshot(
        windows: [
          flatTicks(d0, 12, at: {d0 + 8 * hour: 3950}),
        ],
        dividends: [dividend(ex, 85)],
      );
      final state = account(d0, stops: [stop(1, 4000, created: d0)]);
      expect(first(market, state, ex), '1798779600000 stop 1 3950');
      expect(all(market, state, ex), ['1798779600000 stop 1 3950']);
    });

    test('at the same time the dividend comes first', () {
      final market = handSnapshot(
        windows: [
          flatTicks(d0, 12, at: {ex: 3950}),
        ],
        dividends: [dividend(ex, 85)],
      );
      expect(
          all(market, account(d0, stops: [stop(1, 4000, created: d0)]), ex),
          ['1798783200000 dividend A 85', '1798783200000 stop 1 3950']);
    });
  });

  group('fund orders', () {
    final s = handSnapshot(navs: {
      'F': [(d0 - day, 10000), (d0, 10250), (d0 + day, 10260)],
    });

    test('an order one second before the NAV gets it, at the NAV the next', () {
      expect(
          first(s, account(d0 - hour, funds: [fundOrder(7, created: d0 - sec)]),
              d0 + 2 * day),
          '1798750800000 fund 7 10250');
      expect(
          first(s, account(d0, funds: [fundOrder(7, created: d0)]),
              d0 + 2 * day),
          '1798837200000 fund 7 10260');
    });

    test('a NAV after now is not used', () {
      final state = account(d0, funds: [fundOrder(7, created: d0)]);
      expect(first(s, state, d0 + day - 1), isNull);
      expect(first(s, state, d0 + day), '1798837200000 fund 7 10260');
    });

    test('an unknown fund waits', () {
      expect(
          first(
              s,
              account(d0, funds: [fundOrder(7, fund: 'X', created: d0)]),
              d0 + 2 * day),
          isNull);
    });

    test('a NAV that came too late is skipped, the order is not stuck', () {
      // The NAV of d0 was missing when the cursor passed it.
      expect(
          first(
              s,
              account(d0 + hour, funds: [fundOrder(7, created: d0 - sec)]),
              d0 + 2 * day),
          '1798837200000 fund 7 10260');
    });
  });

  test('T-30: everything at the same instant comes once, in key order', () {
    final s = handSnapshot(
      dividends: [
        dividend(d0, 50, company: 'B'),
        dividend(d0, 85),
      ],
      navs: {
        'F': [(d0, 10250)],
      },
    );
    final state = account(d0 - hour,
        held: ['A', 'B'], funds: [fundOrder(3, created: d0 - hour)]);
    var after = EventKey.afterCursor(state.cursorMs);
    final seen = <String>[];
    while (true) {
      final e = nextEvent(s, state, after: after, untilMs: d0 + hour);
      if (e == null) break;
      seen.add(describe(e));
      after = e.key;
    }
    expect(seen, [
      '1798750800000 dividend A 85',
      '1798750800000 dividend B 50',
      '1798750800000 fund 3 10250',
    ]);
  });

  test('two stops at the same tick come in order of id', () {
    final s = handSnapshot(windows: [
      const TickWindow(startMs: w0, stepMs: 10000, prices: {
        'A': [4100, 3950],
        'B': [4100, 3900],
      }),
    ]);
    final state = account(w0, held: ['A', 'B'], stops: [
      stop(5, 4000, created: w0),
      stop(2, 4000, company: 'B', created: w0),
    ]);
    expect(all(s, state, w0 + 10 * sec),
        ['1798761610000 stop 2 3900', '1798761610000 stop 5 3950']);
  });

  group('missing prices', () {
    final state = account(d0 - 5 * day - 10 * sec,
        stops: [stop(1, 4000, created: d0 - 6 * day)]);

    int covered(MarketSnapshot s, {AccountState? of, int until = w0 + hour}) =>
        coveredUntilMs(s, of ?? state, untilMs: until);

    MarketSnapshot hourly({Set<int> without = const {}, int? from}) =>
        handSnapshot(
          windows: [flatTicks(w0, 6)],
          c1h: {
            'A': flatCandles(from ?? d0 - 5 * day, w0, hour, without: without),
          },
        );

    test('no gap: everything is covered', () {
      expect(covered(hourly()), 1798765200000);
      expect(covered(hourly(), until: w0 + 10 * sec), 1798761610000);
    });

    test('between the cursor and the oldest candle: the cursor stays', () {
      expect(covered(hourly(from: d0 - 4 * day)), 1798318790000);
    });

    test('in the middle: the last tick before the gap', () {
      const hole = d0 - 2 * day + 7 * hour;
      final s = hourly(without: {hole});
      expect(covered(s), 1798603190000);
      // From a cursor behind the gap it does not matter.
      expect(
          covered(s,
              of: account(hole + hour, stops: [stop(1, 4000, created: hole)])),
          1798765200000);
    });

    test('between two tick windows', () {
      final s = handSnapshot(windows: [
        flatTicks(w0, 6),
        flatTicks(w0 + 12 * hour, 6),
      ]);
      final inWindow = account(w0, stops: [stop(1, 4000, created: w0)]);
      expect(covered(s, of: inWindow, until: w0 + 13 * hour),
          1798783190000);
    });

    test('a company without any price', () {
      final s = hourly();
      final other = account(w0,
          stops: [stop(1, 4000, company: 'ZZZ', created: w0)]);
      expect(covered(s, of: other), 1798761600000);
    });

    test('a target at or behind the cursor stays at the cursor', () {
      final behind = account(1798761620000,
          stops: [stop(1, 4000, created: 1798761600000)]);
      expect(covered(hourly(), of: behind, until: 1798761610000),
          1798761620000);
      expect(covered(hourly(), of: behind, until: 1798761620000),
          1798761620000);
      expect(
          nextEvent(hourly(), behind,
              after: const EventKey.afterCursor(1798761620000),
              untilMs: 1798761610000),
          isNull);
    });

    test('without an active stop a gap does not matter', () {
      expect(covered(handSnapshot(), of: account(w0 - 90 * day)),
          1798765200000);
    });

    test('events behind the gap wait, those before it do not', () {
      const hole = d0 - 2 * day + 7 * hour;
      final s = handSnapshot(
        windows: [flatTicks(w0, 6)],
        c1h: {
          'A': flatCandles(d0 - 5 * day, w0, hour, without: {hole}),
        },
        dividends: [
          dividend(hole - hour, 11),
          dividend(hole + hour, 22),
        ],
      );
      final r = catchUp(s, state, w0 + hour);
      expect(r.events.map(describe), ['1798599600000 dividend A 11']);
      expect(r.state.cursorMs, 1798603190000);
    });

    test('a stop that fired before the gap no longer holds the cursor', () {
      const hole = d0 - 2 * day + 7 * hour;
      final s = handSnapshot(
        windows: [flatTicks(w0, 6)],
        c1h: {
          'A': flatCandles(d0 - 5 * day, w0, hour,
              but: [candle(hole - 2 * hour, 4100, 4100, 3900, 4100)],
              without: {hole}),
        },
        dividends: [dividend(hole + hour, 22, company: 'B')],
      );
      final r = catchUp(
          s,
          account(state.cursorMs,
              held: ['A', 'B'], stops: state.activeStops),
          w0 + hour);
      expect(r.events.map(describe), [
        '1798599590000 stop 1 4000',
        '1798606800000 dividend B 22',
      ]);
      expect(r.state.cursorMs, 1798765200000);
    });

    test('a candle that ends after the target is not used', () {
      // The low may lie after the target: wait for the whole hour.
      const t = d0 - 5 * day + 4 * hour;
      final s = handSnapshot(c1h: {
        'A': flatCandles(d0 - 5 * day, w0, hour,
            but: [candle(t, 4100, 4100, 3900, 4100)]),
      });
      final r = catchUp(s, state, t + 3589 * sec);
      expect(r.events, isEmpty);
      expect(r.state.cursorMs, 1798333190000);
      expect(catchUp(s, r.state, t + 3590 * sec).events.map(describe),
          ['1798336790000 stop 1 4000']);
    });

    test('a gap filled by the daily candle is no gap', () {
      const start = d0 - 2 * day;
      final s = handSnapshot(
        windows: [flatTicks(w0, 6)],
        c1h: {
          'A': flatCandles(d0 - 5 * day, w0, hour, without: {start + 7 * hour}),
        },
        c1d: {
          'A': [candle(start, 4100, 4200, 3900, 4100)],
        },
      );
      expect(all(s, state, w0 + hour), ['1798664390000 stop 1 4000']);
    });

    test('a tick window that runs into such a day does not hide its low', () {
      // 18:00-24:00 UTC contains the day start; 00:00-06:00 is missing.
      final s = handSnapshot(
        windows: [
          flatTicks(d0 - 3 * hour, 6),
          flatTicks(d0 + 9 * hour, 24),
        ],
        c1d: {
          'A': [candle(d0, 4200, 4200, 3900, 4100)],
        },
      );
      for (final cursor in [d0 - 2 * hour, d0 - 10 * sec]) {
        expect(
            all(s, account(cursor, stops: [stop(1, 4000, created: cursor)]),
                d0 + 25 * hour),
            ['1798837190000 stop 1 4000']);
      }
    });

    test('a gap of one stock does not cut the daily candle of another', () {
      // B needs the whole day; stopping it at the gap of A would hide the low.
      const start = d0 - 2 * day;
      final s = handSnapshot(
        windows: [
          TickWindow(startMs: w0, stepMs: 10000, prices: {
            'A': List.filled(2160, 4200),
            'B': List.filled(2160, 4200),
          }),
        ],
        c1h: {
          'A': flatCandles(d0 - 5 * day, w0, hour, without: {start + 7 * hour}),
          'B': flatCandles(d0 - 5 * day, w0, hour, without: {start + 9 * hour}),
        },
        c1d: {
          'B': [candle(start, 4100, 4200, 3900, 4100)],
        },
        dividends: [dividend(start + hour, 11)],
      );
      final both = account(state.cursorMs, held: [
        'A',
        'B'
      ], stops: [
        stop(1, 4000, created: d0 - 6 * day),
        stop(2, 4000, company: 'B', created: d0 - 6 * day),
      ]);
      final r = catchUp(s, both, w0 + hour);
      expect(r.events, isEmpty);
      expect(r.state.cursorMs, 1798577990000);
    });
  });

  test('catchUpTarget is the last published tick up to now', () {
    final s = handSnapshot(windows: [
      ticks(w0, [1, 2, 3]),
      ticks(w0 + 60 * sec, [4, 5]),
    ]);
    expect(catchUpTarget(handSnapshot(), w0), isNull);
    expect(catchUpTarget(s, w0 - 1), isNull);
    expect(catchUpTarget(s, w0), 1798761600000);
    expect(catchUpTarget(s, w0 + 19999), 1798761610000);
    expect(catchUpTarget(s, w0 + 45 * sec), 1798761620000);
    expect(catchUpTarget(s, w0 + 60 * sec), 1798761660000);
    expect(catchUpTarget(s, w0 + 9 * day), 1798761670000);
  });

  group('random markets', () {
    // Eight market days of 10-second prices; the last two and a bit are
    // published as ticks, hours start in the middle of the third day.
    const start = d0 - 6 * day;
    const end = w0 + 30 * hour;
    const tickFrom = w0 - 18 * hour;
    const hourlyFrom = start + 2 * day + 10 * hour;

    ({MarketSnapshot s, Map<String, List<int>> path}) build(Random r) {
      final path = <String, List<int>>{};
      final c1h = <String, List<Candle>>{};
      final c1d = <String, List<Candle>>{};
      for (final id in ['A', 'B', 'C']) {
        var p = 400000;
        final series = path[id] = [
          for (var t = start; t < end; t += 10 * sec)
            p = max(1000, p + r.nextInt(401) - 200),
        ];
        List<Candle> group(int from, int size) => [
              for (var t = from; t < end; t += size)
                () {
                  final part = series.sublist((t - start) ~/ 10000,
                      (min(t + size, end) - start) ~/ 10000);
                  return candle(t, part.first, part.reduce(max),
                      part.reduce(min), part.last);
                }(),
            ];
        c1d[id] = group(start, day);
        c1h[id] = group(hourlyFrom, hour);
      }
      // Holes: C lacks an hour that its daily candle covers, and B an hour
      // that nothing covers.
      c1h['C']!.removeWhere((c) => c.tMs == start + 3 * day + 5 * hour);
      c1h['B']!.removeWhere((c) => c.tMs == start + 4 * day + 8 * hour);
      c1d['B']!.removeWhere((c) => c.tMs == start + 4 * day);
      return (
        path: path,
        s: handSnapshot(
          windows: [
            for (var t = tickFrom; t < end; t += 6 * hour)
              TickWindow(startMs: t, stepMs: 10000, prices: {
                for (final e in path.entries)
                  e.key: e.value.sublist((t - start) ~/ 10000,
                      (t + 6 * hour - start) ~/ 10000),
              }),
          ],
          c1h: c1h,
          c1d: c1d,
          dividends: [
            for (var i = 0; i < 12; i++)
              dividend(start + r.nextInt(180) * hour, 1 + r.nextInt(90),
                  company: 'ABC'[r.nextInt(3)]),
          ],
          navs: {
            'F': [
              for (var t = start; t < end; t += day) (t, 10000 + r.nextInt(500)),
            ],
          },
        ),
      );
    }

    int tick(Random r, int from, int to) =>
        from + r.nextInt((to - from) ~/ 10000) * 10000;

    test('no future, no lost stop, and two visits equal one', () {
      final r = Random(20261223);
      var stops = 0;
      var candleStops = 0;
      var held = 0;
      var firstDay = 0;
      for (var m = 0; m < 6; m++) {
        final (:s, :path) = build(r);
        for (var k = 0; k < 150; k++) {
          final cursor = tick(r, start, end - hour);
          final now = tick(r, cursor + 10000, end);
          final middle = tick(r, cursor, now);
          int created() => max(start, cursor - r.nextInt(2 * day)) +
              (r.nextBool() ? 0 : r.nextInt(10000));
          final state = account(cursor, held: ['A', 'B', 'C'], stops: [
            for (final (i, id) in ['A', 'B', 'C'].indexed)
              if (r.nextInt(4) > 0)
                stop(i + 1,
                    path[id]![(cursor - start) ~/ 10000] - r.nextInt(30000),
                    company: id, created: min(cursor + 9999, created())),
          ], funds: [
            fundOrder(1, created: cursor),
          ]);

          final once = catchUp(s, state, now);
          final one = catchUp(s, state, middle);
          final two = catchUp(s, one.state, now);
          final why = 'market $m, case $k, $cursor $middle $now';
          expect([...one.events, ...two.events].map(describe),
              once.events.map(describe),
              reason: why);
          expect(two.state.cursorMs, once.state.cursorMs, reason: why);
          expect(once.state.cursorMs, inInclusiveRange(cursor, now));
          if (once.state.cursorMs < now) held++;

          for (final e in one.events) {
            expect(e.timeMs, lessThanOrEqualTo(middle), reason: why);
          }
          var last = EventKey.afterCursor(cursor);
          for (final e in once.events) {
            expect(e.key.compareTo(last), greaterThan(0), reason: why);
            expect(e.timeMs, lessThanOrEqualTo(once.state.cursorMs),
                reason: why);
            last = e.key;
          }

          for (final o in state.activeStops) {
            final series = path[o.instrumentId]!;
            final base = max(cursor, o.createdMs);
            final hit = once.events
                .whereType<StopHit>()
                .where((e) => e.orderId == o.id)
                .firstOrNull;
            bool crossed(int from, int to) {
              for (var t = from; t <= to; t += 10000) {
                if (series[(t - start) ~/ 10000] <= o.triggerPriceKurus) {
                  return true;
                }
              }
              return false;
            }

            final next = (base ~/ 10000 + 1) * 10000;
            final hours = {
              for (final c in s.candles1h.byCompany[o.instrumentId]!) c.tMs,
            };
            final nextDay = d0 - ((d0 - next) / day).ceil() * day + day;
            // On the first day a price is known only from a tick or a whole
            // hour; an hour entered in the middle, or without a candle, may
            // hide a low. Later days hide nothing.
            bool visible(int t) =>
                t >= tickFrom ||
                t >= nextDay ||
                (t - t % hour >= next && hours.contains(t - t % hour));
            int? dip;
            for (var t = next; t <= once.state.cursorMs; t += 10000) {
              if (visible(t) &&
                  series[(t - start) ~/ 10000] <= o.triggerPriceKurus) {
                dip = t;
                break;
              }
            }
            if (dip != null) {
              expect(hit, isNotNull, reason: '$why stop ${o.id} lost at $dip');
              // At the latest at the end of its hour, or its day.
              expect(
                  hit!.timeMs,
                  lessThan(dip < nextDay
                      ? dip - dip % hour + hour
                      : dip + day),
                  reason: '$why stop ${o.id}');
              if (dip < nextDay && dip < tickFrom) firstDay++;
            }
            if (hit == null) continue;
            stops++;
            expect(hit.timeMs, greaterThan(base), reason: why);
            expect(hit.priceKurus, lessThanOrEqualTo(o.triggerPriceKurus));
            expect(crossed(next, hit.timeMs), isTrue, reason: why);
            if (hit.timeMs >= tickFrom) {
              expect(hit.priceKurus, series[(hit.timeMs - start) ~/ 10000]);
            } else {
              // Never better than the last price of the candle.
              expect(hit.priceKurus,
                  lessThanOrEqualTo(series[(hit.timeMs - start) ~/ 10000]),
                  reason: why);
              candleStops++;
            }
          }
        }
      }
      // The cases really cover what they are meant to.
      expect(stops, greaterThan(200));
      expect(candleStops, greaterThan(50));
      expect(held, greaterThan(50));
      expect(firstDay, greaterThan(20));
    });
  });

  test('400 days away with 20 active stops is fast', () {
    final ids = [for (var i = 0; i < 20; i++) 'C${i.toString().padLeft(2, '0')}'];
    const from = d0 - 400 * day;
    final s = handSnapshot(
      windows: [
        for (var t = w0 - 2 * day; t < w0 + 18 * hour; t += 6 * hour)
          TickWindow(startMs: t, stepMs: 10000, prices: {
            for (final id in ids) id: List.filled(2160, 4200),
          }),
      ],
      c1h: {
        for (final id in ids)
          id: flatCandles(w0 - 31 * day, w0 + 18 * hour, hour),
      },
      c1d: {
        for (final (i, id) in ids.indexed)
          // Every other stock falls below its stop, 20 to 200 days ago.
          id: flatCandles(from, d0 + day, day, but: [
            if (i.isEven)
              candle(d0 - (40 + 10 * i) * day, 4100, 4200, 3900, 4100),
          ]),
      },
      dividends: [
        for (var d = 14; d < 400; d += 28)
          for (final id in ids) dividend(from + d * day + 9 * hour, 85, company: id),
      ],
    );
    final state = account(from, held: ids, stops: [
      for (final (i, id) in ids.indexed)
        stop(i + 1, 4000, company: id, created: from),
    ]);
    catchUp(s, state, w0 + 12 * hour); // warm-up
    final watch = Stopwatch()..start();
    final r = catchUp(s, state, w0 + 12 * hour);
    watch.stop();
    // ignore: avoid_print
    print('catch-up: ${r.events.length} events in ${watch.elapsedMilliseconds} ms');
    expect(r.events.whereType<StopHit>(), hasLength(10));
    expect(r.state.cursorMs, w0 + 12 * hour);
    // A generous limit: it only catches repeated full scans.
    expect(watch.elapsedMilliseconds, lessThan(2000));
  });
}
