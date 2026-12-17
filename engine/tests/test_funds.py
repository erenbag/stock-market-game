import itertools
import math
import statistics

from market_engine.funds import (
    NAV_TIME_OF_DAY_MS,
    FundNav,
    next_balanced_nav_e4,
    next_money_market_nav_e4,
    sector_nav_e4,
)
from market_engine.rng import Rng
from market_engine.universe import build_universe

U = build_universe()
RNG = Rng(b"test-seed-0123456789")
DAY = 86_400_000
HOUR = 3_600_000


def _sector_fund():
    return next(f for f in U.funds if f.kind == "sector")


def test_sector_nav_tracks_members():
    fund = _sector_fund()
    members = U.members(fund.sector_id)
    prices = {c.id: round(c.initial_price_kurus * 1.1) for c in members}
    nav = sector_nav_e4(fund, U, prices)
    assert abs(nav - round(fund.initial_nav_e4 * 1.1)) <= 5
    flat = {c.id: c.initial_price_kurus for c in members}
    assert sector_nav_e4(fund, U, flat) == fund.initial_nav_e4


def test_money_market_never_falls_and_grows_about_10pct():
    nav = 10000
    for d in range(365):
        nxt = next_money_market_nav_e4(nav, RNG, d * DAY)
        assert nxt >= nav
        nav = nxt
    assert 1.105 <= nav / 10000 <= 1.115


def _balanced_path():
    nav, path = 50000, [50000]
    for d in range(365):
        nav = next_balanced_nav_e4(nav, RNG, d * DAY)
        path.append(nav)
    return path


def test_balanced_is_deterministic_and_volatile():
    p = _balanced_path()
    assert p == _balanced_path()
    rets = [math.log(b / a) for a, b in itertools.pairwise(p)]
    assert 0.003 <= statistics.pstdev(rets) <= 0.006


def test_nav_time_is_midnight_istanbul():
    assert NAV_TIME_OF_DAY_MS == 21 * HOUR
    assert (NAV_TIME_OF_DAY_MS + 3 * HOUR) % (24 * HOUR) == 0


def test_nav_time_derives_from_market_day_start():
    from market_engine.config import load_config
    from market_engine.history import market_day_start_ms

    assert NAV_TIME_OF_DAY_MS == load_config().market_day_start_utc_hour * HOUR
    d = 20_000 * 24 * HOUR + NAV_TIME_OF_DAY_MS
    assert market_day_start_ms(d) == d


def test_fundnav_is_frozen():
    n = FundNav("KMBR", 0, 10000)
    try:
        n.nav_e4 = 1
    except AttributeError:
        return
    raise AssertionError("not frozen")
