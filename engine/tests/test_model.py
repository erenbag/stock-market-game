import math
import random
import statistics

import pytest

from market_engine.model import (
    CompanyState,
    apply_dividend,
    apply_fundamental,
    apply_jump,
    apply_rumor,
    initial_state,
    params_for,
    params_v2,
    price_kurus,
    step,
    step_v2,
)
from market_engine.universe import Company

COMPANY = Company("TEST", "Test", "tech", 10_000, 1_000_000, 2, 0.0, 0)


def _run(state, params, days, dt, z=0.0, impact=0.0):
    for _ in range(round(days / dt)):
        state = step(state, params, dt, z, z, impact)
    return state


def test_zero_noise_converges_to_value():
    p = params_for(COMPANY)
    v = math.log(100.0)
    s = CompanyState(log_value=v, log_price=v + math.log(1.1), rumor=0.0)
    s = _run(s, p, 10.0, 0.1)
    assert abs(math.exp(s.log_price) / math.exp(s.log_value) - 1) < 0.005


def test_floor_holds():
    p = params_for(COMPANY)
    s = step(initial_state(COMPANY), p, 1.0, -1000.0, -1000.0)
    assert s.log_value == p.log_floor
    assert s.log_price >= p.log_floor


def test_rumor_decays_by_half():
    p = params_for(COMPANY)
    s = initial_state(COMPANY)
    s = apply_rumor(s, 0.1)
    s = step(s, p, p.rumor_halflife_days, 0.0, 0.0)
    assert math.isclose(s.rumor, 0.05, rel_tol=1e-9)


def test_fundamental_is_permanent_rumor_is_not():
    p = params_for(COMPANY)
    base = initial_state(COMPANY)
    f = _run(apply_fundamental(base, p, math.log(1.1)), p, 20.0, 0.1)
    r = _run(apply_rumor(base, math.log(1.1)), p, 20.0, 0.1)
    b = _run(base, p, 20.0, 0.1)
    assert math.exp(f.log_price - b.log_price) > 1.09
    assert math.exp(r.log_price - b.log_price) < 1.01


def test_dt_invariance():
    p = params_for(COMPANY)
    start = initial_state(COMPANY)
    rng = random.Random(1)

    def spread(dt_days):
        n = round(1 / dt_days)
        changes = []
        for _ in range(2000):
            s = start
            for _ in range(n):
                s = step(s, p, dt_days, rng.gauss(0, 1), rng.gauss(0, 1))
            changes.append(s.log_price - start.log_price)
        return statistics.pstdev(changes)

    fine = spread(60 / 86400)
    coarse = spread(1 / 24)
    assert abs(fine / coarse - 1) < 0.05


def test_dividend_lowers_price_by_amount():
    p = params_for(COMPANY)
    s = initial_state(COMPANY)
    assert price_kurus(s) == 10_000
    s = apply_dividend(s, p, 2.0)
    assert price_kurus(s) == 9_800
    assert math.isclose(s.log_value, math.log(98.0), rel_tol=1e-12)


def test_dividend_larger_than_price_clamps_to_floor():
    p = params_for(COMPANY)
    s = apply_dividend(initial_state(COMPANY), p, 500.0)
    assert s.log_price == p.log_floor
    assert s.log_value == p.log_floor


def test_impact_shifts_target():
    p = params_for(COMPANY)
    s = initial_state(COMPANY)
    s = _run(s, p, 20.0, 0.1, impact=math.log(1.05))
    assert math.isclose(math.exp(s.log_price - s.log_value), 1.05, rel_tol=1e-3)


def test_price_kurus_rounding():
    s = CompanyState(0.0, math.log(1.2345), 0.0)
    assert price_kurus(s) == 123
    s = CompanyState(0.0, math.log(1.2355), 0.0)
    assert price_kurus(s) == 124


# --- new news model (v2): hand-computed literals ---


def _params_v2(vol_class=2):
    company = Company("TEST", "Test", "tech", 10_000, 1_000_000, vol_class, 0.0, 0)
    return params_v2(company, value_vol=0.36, noise_std=0.005)


def _state(value_tl, price_tl, rumor=0.0):
    return CompanyState(math.log(value_tl), math.log(price_tl), rumor)


def _tl(state):
    return math.exp(state.log_value), math.exp(state.log_price)


@pytest.mark.parametrize(
    ("vol_class", "value_vol", "price_vol"),
    [(1, 0.01130596, 0.00249766), (2, 0.01884326, 0.00416277), (3, 0.03014922, 0.00666044)],
)
def test_params_v2_scale_with_the_volatility_class(vol_class, value_vol, price_vol):
    p = _params_v2(vol_class)
    assert p.value_vol == pytest.approx(value_vol, abs=1e-8)
    assert p.price_vol == pytest.approx(price_vol, abs=1e-8)
    assert p.drift_per_day == pytest.approx(0.0001643836, abs=1e-10)
    assert p.rumor_halflife_days == 1.5
    assert math.exp(p.log_floor) == pytest.approx(2.0, abs=1e-9)


@pytest.mark.parametrize(
    ("days", "z_value", "z_price", "extra", "value_tl", "price_tl"),
    [
        (1.0, 0.0, 0.0, {}, 100.016440, 100.722631),
        (2.0, 0.0, 0.0, {}, 100.032882, 100.531802),
        (2.0, 1.0, 0.0, {}, 102.734434, 103.246828),
        (2.0, 0.0, 1.0, {}, 100.032882, 100.968062),
        (2.0, 0.0, 0.0, {"moved": 0.05}, 105.161678, 105.686178),
        # A fake move reaches the price in full but never the value.
        (2.0, 0.0, 0.0, {"price_only": 0.05}, 100.032882, 105.686178),
        # Half of a constant impact of ln(1.05) is reached after one half-life.
        (2.0, 0.0, 0.0, {"impact": 0.04879016416943205}, 100.032882, 103.014443),
    ],
)
def test_step_v2(days, z_value, z_price, extra, value_tl, price_tl):
    s = step_v2(_state(100.0, 101.0), _params_v2(), days, z_value, z_price, **extra)
    assert _tl(s) == pytest.approx((value_tl, price_tl), abs=1e-6)
    assert s.rumor == 0.0


def test_step_v2_decays_the_leftover_rumor():
    s = step_v2(_state(100.0, 101.0, rumor=0.10), _params_v2(), 1.5, 0.0, 0.0)
    assert s.rumor == pytest.approx(0.05, abs=1e-12)
    assert math.exp(s.log_price) == pytest.approx(99.670815, abs=1e-6)


def test_step_v2_price_only_move_fades_with_the_noise():
    p = _params_v2()
    s = step_v2(_state(100.0, 101.0), p, 2.0, 0.0, 0.0, price_only=0.05)
    s = step_v2(s, p, 2.0, 0.0, 0.0)
    assert _tl(s) == pytest.approx((100.065775, 102.854493), abs=1e-6)


def test_step_v2_split_step_matches_one_step():
    p = _params_v2()
    start = _state(100.0, 101.0, rumor=0.10)
    whole = step_v2(start, p, 2.0, 0.0, 0.0, moved=0.05, impact=0.02)
    half = step_v2(start, p, 0.3, 0.0, 0.0, moved=0.02, impact=0.02)
    split = step_v2(half, p, 1.7, 0.0, 0.0, moved=0.03, impact=0.02)
    assert split.log_value == pytest.approx(whole.log_value, abs=1e-9)
    assert split.log_price == pytest.approx(whole.log_price, abs=1e-9)
    assert split.rumor == pytest.approx(whole.rumor, abs=1e-9)


def test_step_v2_keeps_the_floor():
    p = _params_v2()
    # Value stops at the floor; the price keeps its remaining gap above it.
    value_hit = step_v2(_state(100.0, 101.0), p, 2.0, -1000.0, 0.0)
    assert value_hit.log_value == p.log_floor
    assert math.exp(value_hit.log_price) == pytest.approx(2.009975, abs=1e-6)
    moved_hit = step_v2(_state(100.0, 101.0), p, 2.0, 0.0, 0.0, moved=-10.0)
    assert moved_hit == value_hit
    # Only the price stops at the floor; the value is untouched.
    price_hit = step_v2(_state(100.0, 101.0), p, 2.0, 0.0, -100_000.0)
    assert price_hit.log_price == p.log_floor
    assert math.exp(price_hit.log_value) == pytest.approx(100.032882, abs=1e-6)


def test_apply_jump_moves_value_and_price_together():
    s = apply_jump(_state(100.0, 101.0, rumor=0.03), _params_v2(), -0.12)
    assert _tl(s) == pytest.approx((88.692044, 89.578964), abs=1e-6)
    assert s.rumor == 0.03


def test_apply_jump_keeps_the_floor():
    p = _params_v2()
    s = apply_jump(_state(100.0, 101.0), p, -10.0)
    assert (s.log_value, s.log_price) == (p.log_floor, p.log_floor)
    # Each of the two is clamped on its own.
    s = apply_jump(_state(3.0, 2.5), p, -0.3)
    assert math.exp(s.log_value) == pytest.approx(2.222455, abs=1e-6)
    assert s.log_price == p.log_floor
