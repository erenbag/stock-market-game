"""History generation and OHLC candles."""

from __future__ import annotations

from collections.abc import Iterable
from dataclasses import dataclass

from market_engine.corporate import (
    DAY_MS,
    MARKET_DAY_OFFSET_MS,
    DividendEvent,
    EarningsReport,
    market_day_start_ms,  # noqa: F401  (re-exported)
)
from market_engine.funds import FundNav
from market_engine.news import HOUR_MS, NewsEvent
from market_engine.simulator import MarketState, Simulator, initial_market_state

MINUTE_MS = 60_000
_RECENT_EVENT_DAYS = 30
_HOURLY_DAYS = 31


@dataclass(frozen=True)
class Candle:
    t_ms: int
    o: int
    h: int
    l: int
    c: int


@dataclass(frozen=True)
class Genesis:
    state: MarketState
    candles_1m: dict[str, list[Candle]]
    candles_1h: dict[str, list[Candle]]
    candles_1d: dict[str, list[Candle]]
    news: list[NewsEvent]
    earnings: list[EarningsReport]
    dividends: list[DividendEvent]
    fund_navs: list[FundNav]


def aggregate(
    prices: Iterable[tuple[int, int]], interval_ms: int, offset_ms: int = 0
) -> list[Candle]:
    """Bucket (time, price) pairs (in time order) into OHLC candles.

    Buckets start at offset_ms + k * interval_ms (UTC-aligned when offset_ms is 0).
    """
    out: list[Candle] = []
    for t, p in prices:
        b = t - (t - offset_ms) % interval_ms
        if out and out[-1].t_ms == b:
            k = out[-1]
            out[-1] = Candle(b, k.o, max(k.h, p), min(k.l, p), p)
        else:
            out.append(Candle(b, p, p, p, p))
    return out


def merge_candles(old: list[Candle], new: list[Candle]) -> list[Candle]:
    """Merge two time-ordered candle lists; a shared bucket keeps old o, new c."""
    by_t = {k.t_ms: k for k in old}
    for k in new:
        o = by_t.get(k.t_ms)
        by_t[k.t_ms] = k if o is None else Candle(k.t_ms, o.o, max(o.h, k.h), min(o.l, k.l), k.c)
    return [by_t[t] for t in sorted(by_t)]


def trim(candles: list[Candle], keep_from_ms: int) -> list[Candle]:
    return [k for k in candles if k.t_ms >= keep_from_ms]


def generate_genesis(sim: Simulator, launch_ms: int, days: int = 365) -> Genesis:
    if launch_ms % HOUR_MS != 0:
        raise ValueError("launch_ms must be a multiple of one hour")
    if days < 1:
        raise ValueError("days must be at least 1")
    ids = [c.id for c in sim.universe.companies]
    start = launch_ms - days * DAY_MS
    split = launch_ms - min(days, _HOURLY_DAYS) * DAY_MS
    from_1h = launch_ms - _HOURLY_DAYS * DAY_MS
    from_1m = launch_ms - DAY_MS
    from_events = launch_ms - _RECENT_EVENT_DAYS * DAY_MS

    c1m: dict[str, list[Candle]] = {i: [] for i in ids}
    c1h: dict[str, list[Candle]] = {i: [] for i in ids}
    c1d: dict[str, list[Candle]] = {i: [] for i in ids}
    news: list[NewsEvent] = []
    earnings: list[EarningsReport] = []
    dividends: list[DividendEvent] = []
    navs: list[FundNav] = []

    state = initial_market_state(sim.universe, start)
    for phase_end, step_ms in ((split, HOUR_MS), (launch_ms, MINUTE_MS)):
        t = state.t_ms
        while t < phase_end:
            t_next = min(t + DAY_MS, phase_end)
            state, out = sim.advance(state, t_next, step_ms)
            for i in ids:
                series = [(pt, p[i]) for pt, p in out.prices]
                c1d[i] = merge_candles(c1d[i], aggregate(series, DAY_MS, MARKET_DAY_OFFSET_MS))
                c1h[i] = merge_candles(c1h[i], trim(aggregate(series, HOUR_MS), from_1h))
                if step_ms == MINUTE_MS:
                    c1m[i] = merge_candles(c1m[i], trim(aggregate(series, MINUTE_MS), from_1m))
            news += [e for e in out.news if e.time_ms > from_events]
            earnings += [e for e in out.earnings if e.time_ms > from_events]
            dividends += [d for d in out.dividends if d.announce_ms > from_events]
            navs += out.fund_navs
            t = t_next
    # The bucket starting at launch holds only the launch price; the live run merges into it.
    return Genesis(state, c1m, c1h, c1d, news, earnings, dividends, navs)
