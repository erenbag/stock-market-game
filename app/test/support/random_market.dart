import 'dart:math';

import 'package:stockgame/data/market_snapshot.dart';
import 'package:stockgame/data/schema.dart';
import 'package:stockgame/domain/account.dart';
import 'package:stockgame/domain/market_playback.dart';

import 'hand_snapshot.dart';
import 'trading_desk.dart';

const _hour = 3600000;
const _day = 86400000;

/// A [randomMarket] starts with the market day of [noon] and ends before
/// [marketEndMs]. No visit follows one after [lastVisitMs].
const marketStartMs = _start;
const marketEndMs = _end;
const lastVisitMs = _end - _day ~/ 4;

const _start = nav1 - _day;
const _end = _start + 5 * _day;
const _stocks = ['A', 'B', 'C'];
const _funds = ['F1', 'F2'];

/// Five market days of random prices. Days 1, 2 and 5 have ticks; the days
/// between them are known from hourly and daily candles only.
MarketSnapshot randomMarket(Random r) {
  final path = {
    for (final id in _stocks)
      id: () {
        var p = 4000;
        return [
          for (var t = _start; t < _end; t += 10000)
            p = max(500, p + r.nextInt(11) - 5),
        ];
      }(),
  };
  List<int> part(String id, int from, int to) =>
      path[id]!.sublist((from - _start) ~/ 10000, (to - _start) ~/ 10000);
  Map<String, List<Candle>> candles(int from, int size) => {
        for (final id in _stocks)
          id: [
            for (var t = from; t < _end; t += size)
              () {
                final p = part(id, t, t + size);
                return Candle(
                    tMs: t,
                    o: p.first,
                    h: p.reduce(max),
                    l: p.reduce(min),
                    c: p.last);
              }(),
          ],
      };
  return handSnapshot(
    windows: [
      for (final d in [0, 1, 4])
        ticksFrom(_start + d * _day, {
          for (final id in _stocks)
            id: part(id, _start + d * _day, _start + (d + 1) * _day),
        }),
    ],
    c1h: candles(_start + _day, _hour),
    c1d: candles(_start, _day),
    dividends: [
      for (var h = 3; h < 5 * 24; h += 4)
        dividend(_start + h * _hour, r.nextInt(60),
            company: _stocks[r.nextInt(3)]),
    ],
    navs: {
      for (final id in _funds)
        id: [
          for (var t = _start; t < _end; t += _day) (t, 9000 + r.nextInt(3000)),
        ],
    },
  );
}

/// The time of the next visit after [now]: mostly within the hour, sometimes a
/// day later.
int nextRandomTime(Random r, int now) {
  now += r.nextInt(40) == 0 ? r.nextInt(_day) : r.nextInt(_hour);
  // Most jumps into the days without ticks go on to the next ticks.
  final inHole = now >= _start + 2 * _day && now < _start + 4 * _day;
  if (inHole && r.nextInt(8) > 0) {
    now = _start + 4 * _day + r.nextInt(_hour);
  }
  return now;
}

/// An order or cancellation at [now] that suits [account], and now and then one
/// that has to be refused. [id] is its client order id; without one every call
/// is a new order.
Future<OrderResult> Function(TradingDesk) randomOrder(
    Random r, MarketSnapshot market, AccountState account, int now,
    {String? id}) {
  final stock = _stocks[r.nextInt(3)];
  final fund = _funds[r.nextInt(2)];
  final held = account.position(stock)?.qty ?? 0;
  final units = account.availableUnits(fund);
  final cash = account.availableKurus;
  // One more than possible now and then.
  int some(int most, {int part = 1}) => r.nextInt(8) == 0
      ? most + 1
      : 1 + r.nextInt((most ~/ part).clamp(1, 1 << 32));
  final qty = some(cash ~/ 3000, part: 6);
  final sale = some(held);
  final amount = some(cash, part: 3);
  final sold = some(units);
  final trigger =
      (MarketPlayback(market).priceAt(stock, now) ?? 4000) +
          5 -
          r.nextInt(150);
  final stopId = account.activeStops.isEmpty
      ? 1
      : account.activeStops[r.nextInt(account.activeStops.length)].id;
  final fundOrder = account.pendingFundOrders.isEmpty
      ? 1
      : account.pendingFundOrders.last.id;
  final act = <Future<OrderResult> Function(TradingDesk)>[
    (d) => d.buy(qty, company: stock, at: now, id: id),
    (d) => d.buy(qty, company: stock, at: now, id: id),
    (d) => d.sell(sale, company: stock, at: now, id: id),
    (d) => d.sell(max(1, held), company: stock, at: now, id: id),
    (d) => d.stop(sale, trigger, company: stock, at: now, id: id),
    (d) => d.stop(max(1, held), trigger, company: stock, at: now, id: id),
    (d) => d.buyFund(amount, fund: fund, at: now, id: id),
    (d) => d.sellFund(sold, fund: fund, at: now, id: id),
    if (r.nextInt(3) == 0) (d) => d.cancelStop(stopId, at: now),
    if (r.nextInt(3) == 0) (d) => d.cancelFund(fundOrder, at: now),
  ];
  return act[r.nextInt(act.length)];
}
