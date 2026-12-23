"""The new news model in the simulator: switch time, running effects and split production.

Kept apart from test_simulator.py so that parallel runs (one worker per file) stay short.
"""

import math
from dataclasses import replace
from itertools import pairwise

import pytest

from market_engine.corporate import EPOCH_MONDAY_MS
from market_engine.news_v2 import NewsModel, events_of_hour
from market_engine.publish import PublicData, generate_windows
from market_engine.rng import Rng
from market_engine.simulator import Simulator, StepOutput, initial_market_state
from market_engine.universe import Universe, build_universe

SECOND = 1000
MINUTE = 60_000
HOUR = 3_600_000
DAY = 86_400_000
WINDOW = 6 * HOUR
STEP = 10 * SECOND
START = EPOCH_MONDAY_MS + 52 * 7 * DAY * 55  # a Monday, 00:00 UTC
SEED = b"plan6a-test-seed-0001"
ACC = 0.7
M2 = NewsModel(2)
M3 = NewsModel(
    3, rumor_jump=0.6, confirmed_jump=0.4, after_halflife_ms=10 * MINUTE,
    long_term_ms=10 * DAY, class_factors=(0.8, 1.0, 1.1), noise_std=0.01,
)
U = build_universe()


def _part_of(universe, sector_ids):
    return Universe(
        tuple(s for s in universe.sectors if s.id in sector_ids),
        tuple(c for c in universe.companies if c.sector_id in sector_ids),
        tuple(f for f in universe.funds if f.sector_id is None or f.sector_id in sector_ids),
    )


SMALL = _part_of(U, ("tech", "energy"))  # 8 companies, every volatility class


def _sim(schedule=(), universe=U, rng=None, impact=None):
    return Simulator(universe, rng or Rng(SEED), ACC, impact=impact, schedule=schedule)


def _whole(schedule, end, step, universe=U, start=START):
    state = initial_market_state(universe, start)
    return _sim(schedule, universe).advance(state, end, step)


def _pieces(schedule, ends, step, universe=U, start=START):
    """Every piece with a new Simulator, which knows the state and the schedule only."""
    state = initial_market_state(universe, start)
    out = StepOutput([], [], [], [], [])
    for end in ends:
        state, piece = _sim(schedule, universe).advance(state, end, step)
        for name in ("prices", "news", "earnings", "dividends", "fund_navs"):
            getattr(out, name).extend(getattr(piece, name))
    return state, out


# --- Split and whole production ----------------------------------------------------------

SWITCH = START + 2 * WINDOW


@pytest.fixture(scope="module")
def ten_seconds():
    return _whole(((M2, SWITCH),), START + 8 * WINDOW, STEP)


def test_eight_windows_equal_one_run(ten_seconds):
    ends = [START + i * WINDOW for i in range(1, 9)]
    assert _pieces(((M2, SWITCH),), ends, STEP) == ten_seconds


def test_cuts_at_the_moments_of_events_change_nothing():
    second = START + DAY + 7 * MINUTE + 30 * SECOND
    schedule = ((M2, START + 5 * MINUTE + 10 * SECOND), (M3, second))
    end = START + 2 * DAY
    whole = _whole(schedule, end, STEP, SMALL)
    moments = {"switch": {m for _, m in schedule}, "news": set(), "follow_up": set(),
               "leak_start": set(), "effect_end": set(), "waiting": set()}
    for i, (model, from_ms) in enumerate(schedule):
        until_ms = second if i == 0 else None
        for h in range(START, end + 3 * HOUR, HOUR):
            hour = events_of_hour(SMALL, Rng(SEED), h, model, from_ms, until_ms)
            for e in hour.news:
                moments["follow_up" if e.follow_up_of else "news"].add(e.time_ms)
                if e.kind == "rumor":
                    moments["waiting"].add(e.time_ms + 5 * MINUTE)
            for _, x in hour.effects:
                moments["effect_end"].add(x.end_ms)
                if x.sd == 0.0:
                    moments["leak_start"] |= {x.start_ms, x.start_ms + 15 * MINUTE}
    inside = {name: {m for m in found if START < m < end} for name, found in moments.items()}
    assert all(inside.values()), {name: len(found) for name, found in inside.items()}
    cuts = sorted(set().union(*inside.values()))
    assert _pieces(schedule, [*cuts, end], STEP, SMALL) == whole


def test_two_switches_and_more_than_21_days_in_minutes():
    schedule = ((M2, START + 6 * HOUR), (M3, START + 11 * DAY + 90 * MINUTE))
    end = START + 23 * DAY
    ends = [START + 6 * HOUR, START + 5 * DAY + 13 * MINUTE, START + 11 * DAY + HOUR,
            START + 11 * DAY + 90 * MINUTE, START + 20 * DAY + 7 * HOUR, end]
    assert _pieces(schedule, ends, MINUTE, SMALL) == _whole(schedule, end, MINUTE, SMALL)


def test_a_full_or_an_empty_cache_gives_the_same_market():
    schedule = ((M2, START + DAY), (M3, START + 9 * DAY))
    sim = _sim(schedule)
    middle, _ = sim.advance(initial_market_state(U, START), START + 24 * DAY, HOUR)
    first = sim.advance(middle, START + 25 * DAY, 10 * MINUTE)
    later = sim.advance(middle, START + 60 * DAY, HOUR)
    assert sim.advance(middle, START + 25 * DAY, 10 * MINUTE) == first
    assert _sim(schedule).advance(middle, START + 25 * DAY, 10 * MINUTE) == first
    assert _sim(schedule).advance(middle, START + 60 * DAY, HOUR) == later


def test_running_effects_are_summed_in_a_fixed_order():
    # Hours in which effects are found in another order than the one of summation.
    for hours, cids in ((98, ("RBTK",)), (102, ("AKMH", "ZYTD")), (244, ("SFBT",))):
        t = START + hours * HOUR
        lists = _sim(((M2, START),))._block_of(t, t + STEP).effects
        keys = {c: [(x.start_ms, x.end_ms, x.mean, x.sd) for x in xs] for c, xs in lists.items()}
        assert all(len(keys[c]) >= 2 for c in cids)
        assert all(k == sorted(k) for k in keys.values())


# --- Switch time -------------------------------------------------------------------------


def test_prices_change_only_after_the_switch(ten_seconds):
    _, new = ten_seconds
    _, old = _whole((), SWITCH + STEP, STEP)
    assert old.prices[-2][0] == SWITCH
    n = len(old.prices)
    assert new.prices[: n - 1] == old.prices[:-1]
    assert new.prices[n - 1][0] == SWITCH + STEP
    assert new.prices[n - 1] != old.prices[-1]
    assert [e for e in new.news if e.time_ms <= SWITCH] == [
        e for e in old.news if e.time_ms <= SWITCH
    ]


def test_no_jump_at_the_first_tick_after_the_switch(ten_seconds):
    _, out = ten_seconds
    i = next(i for i, (t, _) in enumerate(out.prices) if t == SWITCH)
    before, after = out.prices[i][1], out.prices[i + 1][1]
    assert max(abs(after[c.id] / before[c.id] - 1) for c in U.companies) < 0.005


def test_state_at_the_switch_is_the_state_of_the_old_model():
    old, _ = _whole((), SWITCH, HOUR)
    new, _ = _whole(((M2, SWITCH),), SWITCH, HOUR)
    assert new == old


def test_no_old_news_after_the_switch_and_no_follow_up_of_old_rumors():
    _, out = _whole(((M2, START + 10 * DAY),), START + 20 * DAY, HOUR)
    late = [e for e in out.news if e.time_ms > START + 10 * DAY]
    rumors = {e.id for e in late if e.kind == "rumor"}
    follow_ups = [e for e in late if e.follow_up_of]
    assert len(follow_ups) > 10
    assert {e.follow_up_of for e in follow_ups} <= rumors
    expected = [
        e.id
        for h in range(START + 10 * DAY, START + 20 * DAY + HOUR, HOUR)
        for e in events_of_hour(U, Rng(SEED), h, M2, START + 10 * DAY).news
        if e.time_ms <= START + 20 * DAY
    ]
    assert sorted(e.id for e in late) == sorted(expected)


def test_a_second_switch_changes_nothing_until_two_hours_before_it():
    second = START + 3 * DAY + 20 * MINUTE
    end = second + 12 * HOUR
    one = _whole(((M2, START),), end, MINUTE, SMALL)[1]
    two = _whole(((M2, START), (M3, second)), end, MINUTE, SMALL)[1]
    n = (second - 2 * HOUR - START) // MINUTE
    assert one.prices[n - 1][0] == second - 2 * HOUR
    assert two.prices[:n] == one.prices[:n]
    assert two.prices != one.prices
    assert [e.id for e in two.news if e.time_ms <= second] == [
        e.id for e in one.news if e.time_ms <= second
    ]


@pytest.mark.parametrize("second", [START, START - HOUR])
def test_switch_times_must_ascend(second):
    with pytest.raises(ValueError, match="ascending"):
        _sim(((M2, START), (M3, second)))


def test_removing_a_company_does_not_change_the_others():
    less = replace(U, companies=tuple(c for c in U.companies if c.id != "SFBT"))
    schedule = ((M2, START),)
    _, full = _whole(schedule, START + 30 * DAY, HOUR)
    _, part = _whole(schedule, START + 30 * DAY, HOUR, less)
    assert part.prices == [
        (t, {cid: p for cid, p in prices.items() if cid != "SFBT"}) for t, prices in full.prices
    ]


# --- Chosen draws, no noise --------------------------------------------------------------


class ScriptedRng:
    """Draws by (stream, time, index). By default nothing happens and there is no noise."""

    def __init__(self, uniforms=(), normals=()):
        self.uniforms = dict(uniforms)
        self.normals = dict(normals)

    def uniform(self, stream, t_ms, k=0):
        return self.uniforms.get((stream, t_ms, k), 0.999)

    def normal(self, stream, t_ms, k=0):
        return self.normals.get(stream, 0.0)


def _item(subject, hour_ms, *, kind_u=0.3, slot=0, strength_u=0.5):
    """Draws of one news item: the first template of its kind."""
    return {
        (f"n2|{subject}", hour_ms, 0): 0.0,
        (f"n2|{subject}", hour_ms, 1): 0.0,
        (f"n2|{subject}", hour_ms, 2): strength_u,
        (f"n2|{subject}", hour_ms, 3): (slot + 0.5) / 360,
        (f"n2-kind|{subject}", hour_ms, 0): kind_u,
    }


def _play(uniforms, end, step=STEP, normals=(), schedule=((M2, START),), impact=None):
    sim = _sim(schedule, rng=ScriptedRng(uniforms, normals), impact=impact)
    return sim.advance(initial_market_state(U, START), end, step)


def _moved(state, company_id):
    """Log change of the price since START, without the drift."""
    drift = 0.06 / 365 * (state.t_ms - START) / DAY
    start = math.log(U.company(company_id).initial_price_kurus / 100)
    return state.companies[company_id].log_price - start - drift


def test_the_tick_of_major_news_contains_the_jump_and_the_one_before_does_not():
    draws = _item("DRSU", START, kind_u=0.01, slot=180)
    news_ms = START + 30 * MINUTE
    before, out = _play(draws, news_ms - STEP)
    assert out.news == []
    assert _moved(before, "DRSU") == pytest.approx(0.0, abs=1e-9)
    at, out = _play(draws, news_ms)
    assert [(e.kind, e.time_ms) for e in out.news] == [("major", news_ms)]
    assert out.prices[-1][0] == news_ms
    # class 3: 0.15 x 1.25, first template points down; 9610 x e^-0.1875 = 7967
    assert _moved(at, "DRSU") == pytest.approx(-0.1875, abs=1e-9)
    assert (out.prices[-2][1]["DRSU"], out.prices[-1][1]["DRSU"]) == (9610, 7967)


@pytest.mark.parametrize(("step", "days", "moved"), [
    (10 * MINUTE, 1, 0.0385 + 0.014 / 21),
    (10 * MINUTE, 7, 0.0385 + 0.014 / 3),
    (DAY, 22, 0.0385 + 0.014),
])
def test_long_term_news_runs_on_for_21_days(step, days, moved):
    # GLMS is class 2 and pays no dividend: jump 0.035, 0.1 x 0.035 in the hour after, 0.4 x 0.035 in 21 days
    end = START + days * DAY + (HOUR if step < DAY else 0)
    state, _ = _play(_item("GLMS", START + HOUR, kind_u=0.05), end, step)
    assert _moved(state, "GLMS") == pytest.approx(moved, abs=1e-9)


@pytest.mark.parametrize(("minutes", "moved"), [
    (60, 0.0), (120, 0.002625), (180, 0.035), (240, 0.0385),
])
def test_a_leak_starts_two_hours_before_the_news(minutes, moved):
    news_hour = START + 3 * HOUR
    draws = _item("NBZM", news_hour) | {
        ("n2-leak|NBZM", news_hour, 0): 0.0,
        ("n2-leak|NBZM", news_hour, 1): 1.0,  # 120 minutes
        ("n2-leak|NBZM", news_hour, 2): 0.5,  # 0.15 x 0.035 = 0.00525
    }
    state, _ = _play(draws, START + minutes * MINUTE)
    assert _moved(state, "NBZM") == pytest.approx(moved, abs=1e-9)


def test_a_fake_move_is_in_the_price_only():
    draws = {
        ("n2-false|DRSU", START, 0): 0.0,
        ("n2-false|DRSU", START, 1): 0.5,  # 0.15 x 0.035 x 1.25 = 0.0065625
        ("n2-false|DRSU", START, 2): 0.4,  # up
        ("n2-false|DRSU", START, 3): 0.003,  # 00:00:10
        ("n2-false|DRSU", START, 4): 0.0,  # 30 minutes
    }
    state, out = _play(draws, START + 30 * MINUTE + STEP)
    company = state.companies["DRSU"]
    assert company.log_price - company.log_value == pytest.approx(0.0065625, abs=5e-5)
    assert company.log_value - math.log(96.10) == pytest.approx(0.06 / 365 / 48, abs=1e-7)
    assert out.news == []


def test_sector_news_moves_each_member_once_by_its_own_factor():
    draws = _item("energy", START)  # 0.02 up; the hour's first slot is START itself
    assert _play(draws, START + HOUR)[1].news == []  # at the switch: the old model's moment
    draws = _item("energy", START, slot=1)
    state, out = _play(draws, START + STEP)
    assert [(e.kind, e.sector_id) for e in out.news] == [("sector", "energy")]
    assert [_moved(state, cid) for cid in ("GNSK", "RZGL", "DRSU", "AKMH", "NBZM")] == (
        pytest.approx([0.02, 0.02, 0.025, 0.014, 0.0], abs=1e-9)
    )
    state, _ = _play(draws, START + STEP + HOUR)
    assert [_moved(state, cid) for cid in ("GNSK", "DRSU", "AKMH")] == (
        pytest.approx([0.022, 0.0275, 0.0154], abs=1e-9)
    )


def test_rumor_and_follow_up_reach_the_price_at_once():
    # truth 0.999: denied; delay 10 min x 144^0.5 = 2 hours
    draws = _item("DRSU", START, kind_u=0.9, slot=180) | {("n2-resolve|DRSU", START, 1): 0.5}
    rumor_ms = START + 30 * MINUTE
    state, _ = _play(draws, rumor_ms)
    assert _moved(state, "DRSU") == pytest.approx(0.04375, abs=1e-9)
    assert state.companies["DRSU"].rumor == 0.0
    state, _ = _play(draws, rumor_ms + 2 * HOUR - STEP)
    assert _moved(state, "DRSU") == pytest.approx(0.04375, abs=1e-9)
    state, out = _play(draws, rumor_ms + 2 * HOUR)
    assert _moved(state, "DRSU") == pytest.approx(0.0, abs=1e-9)
    assert [e.kind for e in out.news] == ["rumor", "rumor_denied"]


def _published(state, out):
    data = PublicData()
    data.add_events(out.news, out.earnings, out.dividends, out.fund_navs)
    return data.news


def test_two_follow_ups_with_the_same_moment_and_id():
    # Rumors at 00:10 and 01:10 settle at 02:10, after 2 h and after 1 h.
    second = START + HOUR
    one_hour = math.log(6.0) / math.log(144.0) + 1e-9
    draws = (
        _item("DRSU", START, kind_u=0.9, slot=60)
        | _item("DRSU", second, kind_u=0.9, slot=60, strength_u=0.0)
        | {("n2-resolve|DRSU", START, 0): 0.0, ("n2-resolve|DRSU", START, 1): 0.5}
        | {("n2-resolve|DRSU", second, 0): 0.0, ("n2-resolve|DRSU", second, 1): one_hour}
    )
    end = START + 2 * HOUR + 10 * MINUTE
    state, out = _play(draws, end)
    assert [e.kind for e in out.news] == ["rumor", "rumor"] + ["rumor_confirmed"] * 2
    assert out.news[2].id == out.news[3].id
    assert out.news[2].follow_up_of != out.news[3].follow_up_of
    # both confirmations count: 0.05 x 1.25 + 0.03 x 1.25
    assert _moved(state, "DRSU") == pytest.approx(0.1, abs=1e-9)
    assert [r["kind"] for r in _published(state, out)] == ["rumor", "rumor", "rumor_confirmed"]


def test_a_follow_up_is_not_published_before_its_window():
    draws = _item("DRSU", START, kind_u=0.9, slot=180) | {("n2-resolve|DRSU", START, 1): 0.9}
    sim = _sim(((M2, START),), rng=ScriptedRng(draws))
    data = PublicData()
    state, _ = generate_windows(sim, initial_market_state(U, START), START + WINDOW, MINUTE, data)
    rumor_ms = START + 30 * MINUTE
    (rumor,) = data.news
    assert rumor == {
        "id": f"{rumor_ms}-DRSU-rumor_takeover", "time_ms": rumor_ms, "kind": "rumor",
        "template_id": "rumor_takeover", "company_id": "DRSU", "sector_id": None,
        "params": {"company": "DRSU"},
    }
    generate_windows(sim, state, START + 4 * WINDOW, MINUTE, data)
    # 10 min x 144^0.9 = 14.6 hours
    assert data.news[0] == rumor
    assert [n["kind"] for n in data.news] == ["rumor", "rumor_denied"]
    assert 14.5 < (data.news[1]["time_ms"] - rumor_ms) / HOUR < 14.7
    assert data.news[1]["follow_up_of"] == rumor["id"]


# BLKS (class 3) reports on Monday, 06:00 UTC.
REPORT = START + 6 * HOUR
SURPRISE = {"earn|BLKS": 0.10 / 0.15}


def test_earnings_jump_after_the_switch():
    before, _ = _play({}, REPORT - STEP, normals=SURPRISE)
    at, out = _play({}, REPORT, normals=SURPRISE)
    assert {r.company_id: r.surprise for r in out.earnings}["BLKS"] == pytest.approx(0.10)
    ratio = math.exp(at.companies["BLKS"].log_price - before.companies["BLKS"].log_price)
    assert ratio == pytest.approx(1.031743, abs=1e-6)  # e^(0.25 x 0.10 x 1.25) = e^0.03125
    after, _ = _play({}, REPORT + HOUR, normals=SURPRISE)
    assert _moved(after, "BLKS") == pytest.approx(0.034375, abs=1e-9)


def test_earnings_at_the_switch_belong_to_the_old_model():
    schedule = ((M2, REPORT),)
    at, _ = _play({}, REPORT, normals=SURPRISE, schedule=schedule)
    old, _ = _play({}, REPORT, normals=SURPRISE, schedule=())
    assert at == old
    company = at.companies["BLKS"]
    assert company.log_value - company.log_price == pytest.approx(0.025, abs=1e-4)
    # no movement of the new model in the hour after: the value only drifts
    after, _ = _play({}, REPORT + HOUR, normals=SURPRISE, schedule=schedule)
    assert after.companies["BLKS"].log_value - company.log_value == pytest.approx(
        0.06 / 365 / 24, abs=1e-9
    )


def test_earnings_use_the_share_of_their_model():
    model = NewsModel(3, earnings_share=0.5)
    state, _ = _play({}, REPORT, normals=SURPRISE, schedule=((M2, START), (model, REPORT - HOUR)))
    assert _moved(state, "BLKS") == pytest.approx(0.0625, abs=1e-9)


def test_running_effects_share_one_draw():
    # deviations 0.45 x 0.035 (one hour) and 0.6 x 0.035 (21 days), draw +2
    draws = _item("GLMS", START, kind_u=0.05, slot=1)
    at, _ = _play(draws, START + STEP, normals={"a|GLMS": 2.0})
    assert _moved(at, "GLMS") == pytest.approx(0.035, abs=1e-9)
    day, _ = _play(draws, START + DAY, DAY, normals={"a|GLMS": 2.0})
    # part of the 21 days: 86390 s / 1814400 s = 0.0476135
    # 0.035 + 0.0035 + 0.014 x 0.0476135 + 2 x sqrt(0.01575^2 + 0.021^2 x 0.0476135)
    assert _moved(day, "GLMS") == pytest.approx(0.0719727, abs=1e-6)


def _day_after_the_second_switch(model, normals):
    """DRSU (class 3, multiplier 1.6) before and after one day of the second model."""
    schedule = ((M2, START), (model, START + DAY))
    before, _ = _play({}, START + DAY, DAY, schedule=schedule)
    sim = _sim(schedule, rng=ScriptedRng({}, normals))
    after, _ = sim.advance(before, START + 2 * DAY, DAY)
    return before.companies["DRSU"], after.companies["DRSU"]


def test_the_second_model_brings_its_own_price_noise():
    before, after = _day_after_the_second_switch(M3, {"p|DRSU": 1.0})
    assert before.log_price == pytest.approx(before.log_value, abs=1e-12)
    # 0.01 x 1.6 x sqrt(1 - 0.5); one day is half of the half-life
    assert after.log_price - after.log_value == pytest.approx(0.0113137, abs=1e-7)


def test_the_second_model_brings_its_own_value_noise():
    before, after = _day_after_the_second_switch(NewsModel(3, value_vol=0.73), {"v|DRSU": 1.0})
    # 0.06 / 365 + 0.73 x 1.6 / sqrt(365)
    assert after.log_value - before.log_value == pytest.approx(0.0613003, abs=1e-7)


class _Const:
    def shock(self, company_id, t_ms):
        return 0.05


def test_price_impact_is_a_target_of_the_price_and_not_a_value_change():
    state, _ = _play({}, START + DAY, DAY, impact=_Const())
    company = state.companies["DRSU"]
    # half-life 2 days: 0.05 x (1 - 0.5^0.5) after one day
    assert company.log_price - company.log_value == pytest.approx(0.0146447, abs=1e-7)
    assert company.log_value - math.log(96.10) == pytest.approx(0.06 / 365, abs=1e-9)


# --- Step length -------------------------------------------------------------------------


def _daily_variance(step):
    """Mean squared daily log return: 20 companies, 90 days."""
    _, out = _whole(((M2, START),), START + 90 * DAY, step)
    days = [p for t, p in out.prices if t % DAY == 0]
    squares = [
        math.log(b[c.id] / a[c.id]) ** 2
        for a, b in pairwise(days)
        for c in U.companies
    ]
    return sum(squares) / len(squares)


# Does not catch an error in the variance of the running effects that depends on the step;
# test_running_effects_share_one_draw and the golden test do.
@pytest.mark.slow  # ~5 s
def test_step_length_does_not_change_the_variance():
    assert 0.85 < _daily_variance(HOUR) / _daily_variance(10 * MINUTE) < 1.15
