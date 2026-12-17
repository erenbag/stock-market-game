"""Daily fund NAVs: sector funds track their members, others are independent."""

import math
from dataclasses import dataclass

from market_engine.corporate import MARKET_DAY_OFFSET_MS
from market_engine.rng import Rng
from market_engine.universe import Fund, Universe

# Fund NAVs are stamped at the market day start (config; 21:00 UTC == 00:00 Istanbul).
NAV_TIME_OF_DAY_MS = MARKET_DAY_OFFSET_MS

_MM_DAILY_DRIFT = 0.10 / 365
_MM_NOISE = 0.00002
_BAL_DRIFT = 0.08 / 365
_BAL_VOL = 0.08 / math.sqrt(365)


@dataclass(frozen=True)
class FundNav:
    fund_id: str
    day_ms: int
    nav_e4: int


def sector_nav_e4(fund: Fund, universe: Universe, prices_kurus: dict[str, int]) -> int:
    members = universe.members(fund.sector_id)
    ratios = [prices_kurus[c.id] / c.initial_price_kurus for c in members]
    return round(fund.initial_nav_e4 * sum(ratios) / len(ratios))


def next_money_market_nav_e4(prev: int, rng: Rng, t_ms: int) -> int:
    z = rng.normal("nav|money_market", t_ms)
    return round(prev * (1 + _MM_DAILY_DRIFT + _MM_NOISE * abs(z)))


def next_balanced_nav_e4(prev: int, rng: Rng, t_ms: int) -> int:
    z = rng.normal("nav|balanced", t_ms)
    return round(prev * math.exp(_BAL_DRIFT + _BAL_VOL * z))
