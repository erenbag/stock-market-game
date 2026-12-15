import math
import random
import statistics

from market_engine.model import (
    CompanyState,
    apply_dividend,
    apply_fundamental,
    apply_rumor,
    initial_state,
    params_for,
    price_kurus,
    step,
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
