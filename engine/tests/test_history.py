import itertools
import time

import pytest

from market_engine.history import (
    Candle,
    aggregate,
    generate_genesis,
    market_day_start_ms,
    merge_candles,
    trim,
)
from market_engine.rng import Rng
from market_engine.simulator import Simulator, initial_market_state
from market_engine.universe import build_universe

U = build_universe()
SEED = b"test-seed-0123456789"
MIN = 60_000
HOUR = 3_600_000
DAY = 86_400_000
LAUNCH = 1_798_761_600_000  # 2027-01-01T00:00Z


def _sim():
    return Simulator(U, Rng(SEED), 0.7)


def test_aggregate_ohlc():
    prices = [(0, 100), (30_000, 120), (59_000, 90), (60_000, 95)]
    assert aggregate(prices, MIN) == [Candle(0, 100, 120, 90, 90), Candle(60_000, 95, 95, 95, 95)]


def test_ohlc_invariant():
    sim = _sim()
    state = initial_market_state(U, LAUNCH)
    _, out = sim.advance(state, LAUNCH + DAY, MIN)
    for c in U.companies:
        candles = aggregate([(t, p[c.id]) for t, p in out.prices], HOUR)
        assert len(candles) == 25  # prices stamp step ends: last one opens a new bucket
        for k in candles:
            assert k.l <= k.o <= k.h and k.l <= k.c <= k.h


def test_merge_candles_same_bucket():
    old = [Candle(0, 100, 120, 90, 110), Candle(60_000, 5, 5, 5, 5)]
    new = [Candle(60_000, 7, 9, 3, 8), Candle(120_000, 1, 1, 1, 1)]
    assert merge_candles(old, new) == [
        Candle(0, 100, 120, 90, 110),
        Candle(60_000, 5, 9, 3, 8),
        Candle(120_000, 1, 1, 1, 1),
    ]


def test_trim():
    cs = [Candle(0, 1, 1, 1, 1), Candle(10, 2, 2, 2, 2), Candle(20, 3, 3, 3, 3)]
    assert trim(cs, 10) == cs[1:]


def test_genesis_is_deterministic():
    a = generate_genesis(_sim(), LAUNCH, days=3)
    b = generate_genesis(_sim(), LAUNCH, days=3)
    assert a == b
    assert a.state.t_ms == LAUNCH


def test_genesis_rejects_bad_args():
    with pytest.raises(ValueError):
        generate_genesis(_sim(), LAUNCH + MIN, days=3)
    with pytest.raises(ValueError):
        generate_genesis(_sim(), LAUNCH, days=0)


@pytest.fixture(scope="module")
def full_genesis():
    t0 = time.perf_counter()
    g = generate_genesis(_sim(), LAUNCH)
    return g, time.perf_counter() - t0


@pytest.mark.slow
def test_genesis_shapes(full_genesis):
    g, _ = full_genesis
    assert g.state.t_ms == LAUNCH
    for c in U.companies:
        assert len(g.candles_1d[c.id]) == 366
        assert len(g.candles_1h[c.id]) == 31 * 24 + 1
        assert len(g.candles_1m[c.id]) == 1441
        assert g.candles_1m[c.id][0].t_ms == LAUNCH - DAY
    assert all(e.time_ms > LAUNCH - 30 * DAY for e in g.news)
    assert all(e.time_ms > LAUNCH - 30 * DAY for e in g.earnings)
    assert all(d.announce_ms > LAUNCH - 30 * DAY for d in g.dividends)
    assert g.news and g.earnings
    assert g.fund_navs and g.fund_navs[0].day_ms < LAUNCH - 360 * DAY


@pytest.mark.slow
def test_genesis_runtime(full_genesis):
    _, seconds = full_genesis
    assert seconds < 90


def test_genesis_seams():
    from market_engine.model import price_kurus

    g = generate_genesis(_sim(), LAUNCH, days=33)
    for c in U.companies:
        for series, step in ((g.candles_1m, MIN), (g.candles_1h, HOUR), (g.candles_1d, DAY)):
            ts = [k.t_ms for k in series[c.id]]
            assert ts == sorted(set(ts))
            assert ts[-1] == (market_day_start_ms(LAUNCH) if step == DAY else LAUNCH)
            assert series[c.id][-1].c == price_kurus(g.state.companies[c.id])
            if step != DAY:
                assert all(b - a == step for a, b in itertools.pairwise(ts))
        assert g.candles_1h[c.id][0].t_ms == LAUNCH - 31 * DAY


DAY_START = 21 * HOUR  # market day starts 21:00 UTC == 00:00 Istanbul


def test_market_day_start_ms_boundaries():
    d = 20_000 * DAY + DAY_START  # some market-day start
    assert market_day_start_ms(d) == d
    assert market_day_start_ms(d - 1) == d - DAY
    assert market_day_start_ms(d + DAY - 1) == d
    assert market_day_start_ms(d + DAY) == d + DAY
    # 20:59:59.999 UTC belongs to the previous market day, 21:00:00.000 to the new one
    t = 20_000 * DAY
    assert market_day_start_ms(t + 20 * HOUR + 59 * MIN + 59_999) == t - DAY + DAY_START
    assert market_day_start_ms(t + 21 * HOUR) == t + DAY_START
    assert market_day_start_ms(0) == -DAY + DAY_START


def test_aggregate_offset_aligns_buckets():
    prices = [(DAY_START - 1, 100), (DAY_START, 110), (DAY_START + DAY - 1, 90), (DAY_START + DAY, 95)]
    assert aggregate(prices, DAY, DAY_START) == [
        Candle(DAY_START - DAY, 100, 100, 100, 100),
        Candle(DAY_START, 110, 110, 90, 90),
        Candle(DAY_START + DAY, 95, 95, 95, 95),
    ]


def test_genesis_daily_candles_start_at_market_day():
    g = generate_genesis(_sim(), LAUNCH, days=3)
    for c in U.companies:
        daily = g.candles_1d[c.id]
        assert all(k.t_ms % DAY == DAY_START for k in daily[:-1])
        assert all(k.t_ms == market_day_start_ms(k.t_ms) for k in daily)
        # the last candle holds the launch price: launch is 00:00 UTC, in the day that began 21:00 before
        assert daily[-1].t_ms == LAUNCH - DAY + DAY_START
        assert all(k.t_ms % HOUR == 0 for k in g.candles_1h[c.id])
