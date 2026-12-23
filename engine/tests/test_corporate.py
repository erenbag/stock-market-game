import math
from dataclasses import replace
from datetime import UTC, datetime

from market_engine.corporate import (
    EPOCH_MONDAY_MS,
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


def _weekday_hour(ms):
    d = datetime.fromtimestamp(ms / 1000, tz=UTC)
    return d.weekday(), d.hour


def test_earnings_time_weekday():
    assert _weekday_hour(earnings_time(U.company("BLKS"), 0)) == (0, 6)
    assert _weekday_hour(earnings_time(U.company("AKMH"), 0)) == (0, 6)
    assert _weekday_hour(earnings_time(U.company("LYLK"), 0)) == (5, 6)
    assert earnings_time(U.company("BLKS"), 3) - earnings_time(U.company("BLKS"), 2) == 7 * DAY


def test_earnings_time_absolute_offset():
    c = U.company("LYLK")
    assert earnings_time(c, 3) == EPOCH_MONDAY_MS + 3 * 7 * DAY + c.earnings_weekday * DAY + 6 * 3_600_000


def test_earnings_deterministic():
    c = U.company("AKMH")
    s = initial_state(c)
    assert make_earnings(c, s, RNG, 3) == make_earnings(c, s, Rng(b"test-seed-0123456789"), 3)


# price != value, so tests tell fundamental value from market price
STATE = CompanyState(log_value=math.log(80.0), log_price=math.log(100.0), rumor=0.0)


def test_surprise_draw_is_pinned():
    c = U.company("AKMH")
    for w in (0, 1, 5, 17):
        r, _ = make_earnings(c, STATE, RNG, w)
        assert r.surprise == 0.15 * RNG.normal(f"earn|{c.id}", earnings_time(c, w))


def test_net_income_follows_fundamental_value():
    c = U.company("AKMH")
    for w in (0, 1, 5):
        r, _ = make_earnings(c, STATE, RNG, w)
        v = math.exp(STATE.log_value)
        assert r.net_income_kurus == round(v * 100 * c.shares_outstanding * 0.08 / 52 * (1 + r.surprise))
        z = RNG.normal(f"book|{c.id}", earnings_time(c, w))
        assert r.book_value_per_share_kurus == round(0.6 * v * 100 * math.exp(0.10 * z))


def test_book_value_does_not_reveal_fundamental_value():
    # bvps / 0.6 must not give back V exactly (accounting noise hides it)
    c = U.company("AKMH")
    v_kurus = math.exp(STATE.log_value) * 100
    off = 0
    for w in range(100):
        r, _ = make_earnings(c, STATE, RNG, w)
        if abs(r.book_value_per_share_kurus / 0.6 - v_kurus) > 1.0:
            off += 1
    assert off >= 90


def test_eps_consistent():
    c = U.company("AKMH")
    r, _ = make_earnings(c, STATE, RNG, 2)
    assert abs(r.eps_kurus * c.shares_outstanding - r.net_income_kurus) <= c.shares_outstanding


def test_log_change_is_quarter_of_surprise():
    c = U.company("AKMH")
    for w in range(8):
        r, change = make_earnings(c, STATE, RNG, w)
        assert math.isclose(change, 0.25 * r.surprise)


def test_dividend_only_every_fourth_week_and_payers():
    def report(c, w):
        return EarningsReport(c.id, earnings_time(c, w), w, 1, 1, 1, 0.0)

    b, a = U.company("BLKS"), U.company("AKMH")
    assert b.dividend_yield == 0.0
    for w in range(8):
        assert make_dividend(b, initial_state(b), report(b, w)) is None
    got = [w for w in range(9) if make_dividend(a, initial_state(a), report(a, w))]
    assert got == [0, 4, 8]


def test_dividend_amount():
    c = replace(U.company("AKMH"), dividend_yield=0.065)
    s = CompanyState(math.log(80.0), math.log(100.0), 0.0)  # value 80, price 100
    r = EarningsReport(c.id, earnings_time(c, 0), 0, 1, 1, 1, 0.0)
    assert make_dividend(c, s, r).amount_per_share_kurus == 50


def test_ex_two_days_after_announce():
    c = U.company("AKMH")
    r = EarningsReport(c.id, earnings_time(c, 4), 4, 1, 1, 1, 0.0)
    d = make_dividend(c, initial_state(c), r)
    assert d.announce_ms == r.time_ms
    assert d.ex_ms == d.announce_ms + 2 * DAY


def _dividend_at_price(price_tl):
    c = replace(U.company("AKMH"), dividend_yield=0.01)
    s = CompanyState(math.log(price_tl), math.log(price_tl), 0.0)
    r = EarningsReport(c.id, earnings_time(c, 0), 0, 1, 1, 1, 0.0)
    return make_dividend(c, s, r)


def test_dividend_rounding_to_zero_is_not_emitted():
    assert _dividend_at_price(2.84) is None  # 284 kurus * 0.01 / 13 = 0.22


def test_dividend_of_one_kurus_is_emitted():
    assert _dividend_at_price(7.00).amount_per_share_kurus == 1  # 0.54 kurus
