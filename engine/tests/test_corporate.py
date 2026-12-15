import math
from dataclasses import replace
from datetime import UTC, datetime

from market_engine.corporate import (
    EarningsReport,
    earnings_time,
    make_dividend,
    make_earnings,
)
from market_engine.model import CompanyState, initial_state
from market_engine.rng import Rng
from market_engine.universe import build_universe

U = build_universe()
RNG = Rng(b"test-seed-0123456789")
DAY = 86_400_000


def _co(cid):
    return U.company(cid)


def _weekday_hour(ms):
    d = datetime.fromtimestamp(ms / 1000, tz=UTC)
    return d.weekday(), d.hour


def test_earnings_time_weekday():
    assert _weekday_hour(earnings_time(_co("BLKS"), 0)) == (0, 6)
    assert _weekday_hour(earnings_time(_co("AKMH"), 0)) == (0, 6)
    assert _weekday_hour(earnings_time(_co("LYLK"), 0)) == (5, 6)
    assert earnings_time(_co("BLKS"), 3) - earnings_time(_co("BLKS"), 2) == 7 * DAY


def test_earnings_deterministic():
    c = _co("AKMH")
    s = initial_state(c)
    assert make_earnings(c, s, RNG, 3) == make_earnings(c, s, Rng(b"test-seed-0123456789"), 3)


def test_eps_consistent():
    c = _co("AKMH")
    r, _ = make_earnings(c, initial_state(c), RNG, 2)
    assert abs(r.eps_kurus * c.shares_outstanding - r.net_income_kurus) <= c.shares_outstanding
    assert r.book_value_per_share_kurus == round(0.6 * c.initial_price_kurus)


def test_surprise_moves_value_permanently():
    c = _co("AKMH")
    s = initial_state(c)
    for w in range(8):
        r, change = make_earnings(c, s, RNG, w)
        assert math.isclose(change, 0.25 * r.surprise)
        assert (change > 0) == (r.surprise > 0)


def test_dividend_only_every_fourth_week_and_payers():
    def report(c, w):
        return EarningsReport(c.id, earnings_time(c, w), w, 1, 1, 1, 0.0)

    b, a = _co("BLKS"), _co("AKMH")
    assert b.dividend_yield == 0.0
    for w in range(8):
        assert make_dividend(b, initial_state(b), report(b, w)) is None
    got = [w for w in range(9) if make_dividend(a, initial_state(a), report(a, w))]
    assert got == [0, 4, 8]


def test_dividend_amount():
    c = replace(_co("AKMH"), dividend_yield=0.065)
    s = CompanyState(math.log(100.0), math.log(100.0), 0.0)
    r = EarningsReport(c.id, earnings_time(c, 0), 0, 1, 1, 1, 0.0)
    assert make_dividend(c, s, r).amount_per_share_kurus == 50


def test_ex_two_days_after_announce():
    c = _co("AKMH")
    r = EarningsReport(c.id, earnings_time(c, 4), 4, 1, 1, 1, 0.0)
    d = make_dividend(c, initial_state(c), r)
    assert d.announce_ms == r.time_ms
    assert d.ex_ms == d.announce_ms + 2 * DAY
