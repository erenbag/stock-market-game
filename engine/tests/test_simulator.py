import math
import time
from dataclasses import replace

import pytest

from market_engine.corporate import EPOCH_MONDAY_MS, earnings_time
from market_engine.impact import NoImpact
from market_engine.model import price_kurus
from market_engine.news import news_for_hour
from market_engine.rng import Rng
from market_engine.simulator import Simulator, initial_market_state
from market_engine.universe import Universe, build_universe

U = build_universe()
SEED = b"test-seed-0123456789"
DAY = 86_400_000
HOUR = 3_600_000
START = EPOCH_MONDAY_MS + 52 * 7 * DAY * 55  # day-aligned, a Monday
ACC = 0.7


def _sim(seed=SEED, universe=U, impact=None):
    kwargs = {} if impact is None else {"impact": impact}
    return Simulator(universe, Rng(seed), ACC, **kwargs)


def _run(sim, days, step, universe=U, start=START):
    state = initial_market_state(universe, start)
    return sim.advance(state, start + days * DAY, step)


def _prices(out, cid):
    return [p[cid] for _, p in out.prices]


class _Const:
    def __init__(self, v):
        self.v = v

    def shock(self, company_id, t_ms):
        return self.v


def test_same_seed_same_market():
    s1, o1 = _run(_sim(), 2, 60_000)
    s2, o2 = _run(_sim(), 2, 60_000)
    assert s1 == s2 and o1 == o2


def test_different_seed_different_market():
    _, o1 = _run(_sim(), 2, 60_000)
    _, o2 = _run(_sim(b"another-seed-9876543210"), 2, 60_000)
    assert o1.prices != o2.prices


def test_adding_company_does_not_change_others():
    extra = replace(U.companies[0], id="XTRA")
    u2 = Universe(U.sectors, U.companies + (extra,), U.funds)
    _, o1 = _run(_sim(), 2, HOUR)
    _, o2 = _run(_sim(universe=u2), 2, HOUR, universe=u2)
    assert _prices(o1, "BLKS") == _prices(o2, "BLKS")
    assert "XTRA" in o2.prices[0][1]


def test_no_impact_equals_default():
    a = _run(_sim(), 2, HOUR)
    b = _run(_sim(impact=NoImpact()), 2, HOUR)
    assert a == b


def test_constant_impact_raises_prices():
    _, base = _run(_sim(), 2, HOUR)
    _, hi = _run(_sim(impact=_Const(0.05)), 2, HOUR)
    mean = lambda o: sum(_prices(o, "BLKS")) / len(o.prices)
    assert mean(hi) > mean(base)


def test_events_applied_once():
    _, out = _run(_sim(), 3, 60_000)
    expected = []
    for h in range(START, START + 3 * DAY, HOUR):
        expected += [
            e for e in news_for_hour(U, Rng(SEED), h, ACC) if START < e.time_ms <= START + 3 * DAY
        ]
    assert sorted(e.id for e in out.news) == sorted(e.id for e in expected)
    assert len({e.id for e in out.news}) == len(out.news)


def _first_akmh_dividend():
    sim = _sim()
    _, out = sim.advance(initial_market_state(U, START), START + 40 * DAY, HOUR)
    d = next(d for d in out.dividends if d.company_id == "AKMH")
    return sim, d


def test_dividend_paid_and_price_drops():
    sim, d = _first_akmh_dividend()
    pre, _ = sim.advance(initial_market_state(U, START), d.ex_ms - HOUR, HOUR)
    assert d in pre.pending_dividends
    without = replace(
        pre, pending_dividends=tuple(x for x in pre.pending_dividends if x != d)
    )
    price_before = price_kurus(pre.companies["AKMH"])
    s_with, o_with = sim.advance(pre, d.ex_ms, HOUR)
    _, o_without = sim.advance(without, d.ex_ms, HOUR)
    assert [x for x in o_with.dividends if x == d] == [d]
    assert [x for x in o_with.dividends if x.company_id == "AKMH"] == [d]
    assert d not in o_without.dividends
    assert d not in s_with.pending_dividends
    after_with = o_with.prices[-1][1]["AKMH"]
    after_without = o_without.prices[-1][1]["AKMH"]
    expected = after_without * (1 - d.amount_per_share_kurus / price_before)
    assert abs(after_with - expected) <= 1
    assert after_with < after_without


def test_until_not_after_state_rejected():
    state = initial_market_state(U, START)
    with pytest.raises(ValueError):
        _sim().advance(state, START, HOUR)
    with pytest.raises(ValueError):
        _sim().advance(state, START - HOUR, HOUR)


def test_until_off_grid_rejected():
    state = initial_market_state(U, START)
    with pytest.raises(ValueError):
        _sim().advance(state, START + 61_000, 60_000)


def test_input_state_not_mutated():
    state = initial_market_state(U, START)
    snapshot = (state.t_ms, dict(state.companies), dict(state.fund_nav_e4))
    _sim().advance(state, START + DAY, HOUR)
    assert (state.t_ms, state.companies, state.fund_nav_e4) == snapshot


def test_earnings_and_navs_emitted():
    _, out = _run(_sim(), 8, HOUR)
    assert {r.company_id for r in out.earnings} == {c.id for c in U.companies}
    for r in out.earnings:
        c = U.company(r.company_id)
        assert r.time_ms == earnings_time(c, r.week_index)
    assert len(out.fund_navs) == 8 * len(U.funds)
    assert all(n.day_ms % DAY == 21 * HOUR for n in out.fund_navs)


def _split_points():
    _, d = _first_akmh_dividend()
    earn = earnings_time(U.company("AKMH"), (START + 9 * DAY - EPOCH_MONDAY_MS) // (7 * DAY))
    return {
        "arbitrary": START + 5 * DAY + 7 * HOUR,
        "before_ex": d.ex_ms - HOUR,
        "at_ex": d.ex_ms,
        "at_earnings": earn,
    }


@pytest.mark.parametrize("name", ["arbitrary", "before_ex", "at_ex", "at_earnings"])
def test_split_advance_equals_single(name):
    sim = _sim()
    a = initial_market_state(U, START)
    mid = _split_points()[name]
    _, d = _first_akmh_dividend()
    end = max(START + 12 * DAY, d.ex_ms + 2 * DAY)
    assert START < mid < end
    full_state, full = sim.advance(a, end, HOUR)
    s1, o1 = sim.advance(a, mid, HOUR)
    s2, o2 = sim.advance(s1, end, HOUR)
    assert s2 == full_state
    assert d not in s2.pending_dividends
    assert o1.prices + o2.prices == full.prices
    assert o1.news + o2.news == full.news
    assert o1.earnings + o2.earnings == full.earnings
    assert o1.dividends + o2.dividends == full.dividends
    assert o1.fund_navs + o2.fund_navs == full.fund_navs


def test_mixed_step_deterministic_and_split_invariant():
    def run():
        sim = _sim()
        s = initial_market_state(U, START)
        s, o1 = sim.advance(s, START + 3 * DAY, HOUR)
        s, o2 = sim.advance(s, START + 3 * DAY + 2 * HOUR, 60_000)
        return s, o1, o2

    assert run() == run()
    # a 60 s split in the middle of the fine stretch changes nothing
    sim = _sim()
    s = initial_market_state(U, START)
    s, _ = sim.advance(s, START + 3 * DAY, HOUR)
    full, fo = sim.advance(s, START + 3 * DAY + 2 * HOUR, 60_000)
    m, mo = sim.advance(s, START + 3 * DAY + HOUR, 60_000)
    e, eo = sim.advance(m, START + 3 * DAY + 2 * HOUR, 60_000)
    assert e == full and mo.prices + eo.prices == fo.prices


def test_one_year_sanity():
    t0 = time.perf_counter()
    _, out = _run(_sim(), 365, HOUR)
    elapsed = time.perf_counter() - t0
    assert elapsed < 30
    for _, prices in out.prices:
        for c in U.companies:
            p = prices[c.id]
            assert math.isfinite(p)
            assert p >= round(0.02 * c.initial_price_kurus)
            assert p <= 100 * c.initial_price_kurus


@pytest.mark.slow  # ~20 s
def test_fifty_seeds_one_year_stay_in_bounds():
    # Exact OU transition: a 1-day step has the same distribution as 10 s steps.
    floors = {c.id: round(0.02 * c.initial_price_kurus) for c in U.companies}
    caps = {c.id: 100 * c.initial_price_kurus for c in U.companies}
    for i in range(50):
        sim = _sim(seed=f"stress-throwaway-seed-{i:04d}".encode())
        _, out = _run(sim, 365, DAY)
        assert len(out.prices) == 365
        for _, prices in out.prices:
            for cid, p in prices.items():
                assert math.isfinite(p)
                assert floors[cid] <= p <= caps[cid], (i, cid, p)
