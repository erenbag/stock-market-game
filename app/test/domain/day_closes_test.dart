import 'package:flutter_test/flutter_test.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/domain/day_closes.dart';

import '../support/hand_snapshot.dart';

// Market day 1 runs from 2026-12-31T21:00:00Z to 2027-01-01T21:00:00Z.
const _day1 = 1798750800000;
const _close1 = 1798837190000; // 20:59:50
const _day2 = 1798837200000; // 21:00:00
const _close2 = 1798923590000;
const _day3 = 1798923600000;
const _close3 = 1799009990000;
const _opened = 1798790400000; // 2027-01-01T08:00:00Z, day 1

Candle _candle(int tMs, int close) =>
    Candle(tMs: tMs, o: 4210, h: 99999, l: 1, c: close);

var _id = 0;

TradeRecord _stock(int timeMs, TradeSide side, int qty, int price,
        {String id = 'C1'}) =>
    TradeRecord(
        id: ++_id,
        clientOrderId: 'o$_id',
        timeMs: timeMs,
        kind: InstrumentKind.stock,
        instrumentId: id,
        side: side,
        qty: qty,
        priceKurus: price,
        grossKurus: qty * price,
        commissionKurus: 0,
        source: TradeSource.user);

TradeRecord _fund(int timeMs, TradeSide side, int units, int navE4, int gross) =>
    TradeRecord(
        id: ++_id,
        clientOrderId: 'f$_id',
        timeMs: timeMs,
        kind: InstrumentKind.fund,
        instrumentId: 'F1',
        side: side,
        qty: units,
        navE4: navE4,
        grossKurus: gross,
        commissionKurus: 0,
        source: TradeSource.user);

List<(int, int, int)> _values(List<DayClose> days) =>
    [for (final d in days) (d.closeMs, d.totalKurus, d.topStockKurus)];

void main() {
  test('the time literals are the market day borders', () {
    expect(DateTime.utc(2026, 12, 31, 21).millisecondsSinceEpoch, _day1);
    expect(DateTime.utc(2027, 1, 1, 20, 59, 50).millisecondsSinceEpoch, _close1);
    expect(DateTime.utc(2027, 1, 1, 21).millisecondsSinceEpoch, _day2);
    expect(DateTime.utc(2027, 1, 2, 20, 59, 50).millisecondsSinceEpoch, _close2);
    expect(DateTime.utc(2027, 1, 2, 21).millisecondsSinceEpoch, _day3);
    expect(DateTime.utc(2027, 1, 3, 20, 59, 50).millisecondsSinceEpoch, _close3);
    expect(DateTime.utc(2027, 1, 1, 8).millisecondsSinceEpoch, _opened);
  });

  test('10 shares bought at 42.10 that close at 45.00', () {
    // 10 x 42.10 = 421.00, commission 0.42 (0.421 rounded): 421.42 leaves
    // 100 000.00, so 99 578.58 stays. At the close 10 x 45.00 = 450.00 is
    // added: 100 028.58.
    final days = dayCloses(
      snapshot: handSnapshot(c1d: {
        'C1': [_candle(_day1, 4500)],
      }),
      trades: [_stock(_opened + 10000, TradeSide.buy, 10, 4210)],
      cash: const [
        (_opened, 10000000),
        (_opened + 10000, 9957900),
        (_opened + 10000, 9957858),
      ],
      afterMs: _opened,
      cursorMs: _close1,
    );
    expect(_values(days), [(_close1, 10002858, 45000)]);
  });

  group('which days count', () {
    List<int> closes({required int after, required int cursor}) => [
          for (final d in dayCloses(
              snapshot: handSnapshot(),
              trades: const [],
              cash: const [(_opened, 10000000)],
              afterMs: after,
              cursorMs: cursor))
            d.closeMs,
        ];

    test('a day counts once the cursor is at its last tick', () {
      expect(closes(after: _opened, cursor: _close1 - 10000), isEmpty);
      expect(closes(after: _opened, cursor: _close1), [_close1]);
      expect(closes(after: _opened, cursor: _close2 - 10000), [_close1]);
      expect(closes(after: _opened, cursor: _close2), [_close1, _close2]);
    });

    test('the close at afterMs itself is not returned again', () {
      expect(closes(after: _close1 - 10000, cursor: _close2),
          [_close1, _close2]);
      expect(closes(after: _close1, cursor: _close2), [_close2]);
      expect(closes(after: _day2, cursor: _close2), [_close2]);
      expect(closes(after: _close2, cursor: _close2), isEmpty);
    });

    test('there is no close before the ledger was opened', () {
      expect(closes(after: 0, cursor: _close1), [_close1]);
      expect(
          dayCloses(
              snapshot: handSnapshot(),
              trades: const [],
              cash: const [],
              afterMs: 0,
              cursorMs: _close2),
          isEmpty);
    });

    test('a day whose close is not published yet is unknown', () {
      // The files end at 20:00 on day 2, so the daily candle of day 2 is not
      // finished, although the cursor (from newer files) is past its close.
      final days = dayCloses(
        snapshot: handSnapshot(windows: const [
          TickWindow(startMs: _day2 + 82790000, stepMs: 10000, prices: {
            'C1': [4400],
          }),
        ], c1d: {
          'C1': [_candle(_day1, 4500), _candle(_day2, 4400)],
        }),
        trades: [_stock(_opened, TradeSide.buy, 10, 4210)],
        cash: const [(_opened, 9957858)],
        afterMs: _opened,
        cursorMs: _close2,
      );
      expect(_values(days), [(_close1, 10002858, 45000)]);
    });

    test('40 days away give 40 closes', () {
      final days = dayCloses(
        snapshot: handSnapshot(c1d: {
          'C1': [
            for (var i = 0; i < 40; i++) _candle(_day1 + i * 86400000, 5000 + i),
          ],
        }),
        trades: [_stock(_opened, TradeSide.buy, 1, 4210)],
        cash: const [(_opened, 1000)],
        afterMs: _opened,
        cursorMs: 1802206790000, // the 40th close
      );
      expect(days, hasLength(40));
      expect(_values([days.first, days[1], days.last]), [
        (1798837190000, 6000, 5000),
        (1798923590000, 6001, 5001),
        (1802206790000, 6039, 5039),
      ]);
    });
  });

  group('trades', () {
    final snapshot = handSnapshot(c1d: {
      'C1': [_candle(_day1, 4500), _candle(_day2, 4600), _candle(_day3, 4700)],
      'C2': [_candle(_day1, 2000), _candle(_day2, 2000), _candle(_day3, 9000)],
    }, navs: {
      'F1': [
        (_day1, 10000),
        (_day2, 20000),
        (_day3, 30000),
      ],
    });
    List<(int, int, int)> run(List<TradeRecord> trades, List<(int, int)> cash,
            {int after = _opened}) =>
        _values(dayCloses(
            snapshot: snapshot,
            trades: trades,
            cash: cash,
            afterMs: after,
            cursorMs: _close3));

    test('a trade at the close tick belongs to that day', () {
      expect(
          run([_stock(_close1, TradeSide.buy, 1, 4500)],
              const [(_opened, 10000), (_close1, 5500)]),
          [
            (_close1, 10000, 4500),
            (_close2, 10100, 4600),
            (_close3, 10200, 4700),
          ]);
    });

    test('a fund order filled at 21:00:00 belongs to the next day', () {
      // 1 unit for 2.00 TL at the NAV of day 2; 3.00 at that of day 3.
      expect(
          run([_fund(_day2, TradeSide.buy, 1000000, 20000, 200)],
              const [(_opened, 10000), (_day2, 9800)]),
          [
            (_close1, 10000, 0),
            (_close2, 10000, 0),
            (_close3, 10100, 0),
          ]);
    });

    test('a day before the first buy is cash only', () {
      expect(
          run([_stock(_day2 + 10000, TradeSide.buy, 1, 4500)],
              const [(_opened, 10000), (_day2 + 10000, 5500)]),
          [
            (_close1, 10000, 0),
            (_close2, 10100, 4600),
            (_close3, 10200, 4700),
          ]);
    });

    test('a dividend is a cash row without a trade', () {
      // 1.00 TL at 21:00:00, the start of day 2, and 2.00 TL in the middle of
      // it: both are in the balance of day 2 and not in that of day 1.
      expect(
          run([_stock(_opened, TradeSide.buy, 1, 4210)], const [
            (_opened, 1000),
            (_day2, 1100),
            (_day2 + 43200000, 1300),
          ]),
          [
            (_close1, 5500, 4500),
            (_close2, 5900, 4600),
            (_close3, 6000, 4700),
          ]);
    });

    test('a stock bought and sold on one day needs no candle of it', () {
      expect(
          run([
            _stock(_opened, TradeSide.buy, 2, 1000, id: 'C3'),
            _stock(_opened + 10000, TradeSide.sell, 2, 1100, id: 'C3'),
          ], const [
            (_opened, 8000),
            (_opened + 10000, 10200),
          ]),
          [(_close1, 10200, 0), (_close2, 10200, 0), (_close3, 10200, 0)]);
    });

    test('sold shares are gone from later days', () {
      expect(
          run([
            _stock(_opened, TradeSide.buy, 3, 4500),
            _stock(_day2 + 10000, TradeSide.sell, 1, 4600),
            _stock(_day3 + 10000, TradeSide.sell, 2, 4700),
          ], const [
            (_opened, 1000),
            (_day2 + 10000, 5600),
            (_day3 + 10000, 15000),
          ]),
          [
            (_close1, 14500, 13500),
            (_close2, 14800, 9200),
            (_close3, 15000, 0),
          ]);
    });

    test('the largest stock is the one worth most that day, never a fund', () {
      // F1: 100 units, at 1.00, 2.00 and 3.00 TL.
      expect(
          run([
            _stock(_opened, TradeSide.buy, 1, 4210),
            _stock(_opened, TradeSide.buy, 1, 2000, id: 'C2'),
            _fund(_opened, TradeSide.buy, 100000000, 10000, 10000),
          ], const [
            (_opened, 0)
          ]),
          [
            (_close1, 16500, 4500),
            (_close2, 26600, 4600),
            (_close3, 43700, 9000),
          ]);
    });

    test('trades before afterMs are still held', () {
      expect(
          run([_stock(_opened, TradeSide.buy, 1, 4210)],
              const [(_opened, 1000)],
              after: _close2),
          [(_close3, 5700, 4700)]);
    });

    test('one visit after the days gives what a visit every day gave', () {
      final trades = [
        _stock(_opened, TradeSide.buy, 2, 4210),
        _stock(_close2, TradeSide.sell, 1, 4600),
      ];
      const cash = [(_opened, 1000), (_close2, 5600)];
      const all = [
        (_close1, 10000, 9000),
        (_close2, 10200, 4600),
        (_close3, 10300, 4700),
      ];
      expect(run(trades, cash), all);
      final daily = <(int, int, int)>[];
      for (final (after, cursor, known) in [
        (_opened, _close1, 1),
        (_close1, _close2, 2),
        (_close2, _close3, 2),
      ]) {
        daily.addAll(_values(dayCloses(
            snapshot: snapshot,
            trades: trades.sublist(0, known),
            cash: cash.sublist(0, known),
            afterMs: after,
            cursorMs: cursor)));
      }
      expect(daily, all);
    });
  });

  group('unknown prices', () {
    test('a held stock without its daily candle leaves only that day out', () {
      final days = dayCloses(
        snapshot: handSnapshot(c1d: {
          'C1': [_candle(_day1, 4500), _candle(_day3, 4700)],
        }),
        trades: [_stock(_opened, TradeSide.buy, 1, 4210)],
        cash: const [(_opened, 1000)],
        afterMs: _opened,
        cursorMs: _close3,
      );
      expect(_values(days), [(_close1, 5500, 4500), (_close3, 5700, 4700)]);
    });

    test('a stock that is no longer held needs no price', () {
      final days = dayCloses(
        snapshot: handSnapshot(c1d: {
          'C1': [_candle(_day1, 4500)],
        }),
        trades: [
          _stock(_opened, TradeSide.buy, 1, 4210),
          _stock(_day2, TradeSide.sell, 1, 4500),
        ],
        cash: const [(_opened, 1000), (_day2, 5500)],
        afterMs: _opened,
        cursorMs: _close2,
      );
      expect(_values(days), [(_close1, 5500, 4500), (_close2, 5500, 0)]);
    });

    test('a fund without a NAV so far leaves the day out', () {
      final days = dayCloses(
        snapshot: handSnapshot(navs: {
          'F1': [(_day2, 20000)],
        }),
        trades: [_fund(_opened, TradeSide.buy, 1000000, 10000, 100)],
        cash: const [(_opened, 1000)],
        afterMs: _opened,
        cursorMs: _close2,
      );
      expect(_values(days), [(_close2, 1200, 0)]);
    });
  });
}
