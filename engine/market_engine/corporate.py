"""Weekly earnings reports and dividend events (pure functions)."""

from __future__ import annotations

import math
from dataclasses import dataclass

from market_engine.config import load_config
from market_engine.model import CompanyState, price_kurus
from market_engine.rng import Rng
from market_engine.universe import Company

HOUR_MS = 3_600_000
DAY_MS = 24 * HOUR_MS
# Market day starts at this offset into the UTC day (config; 21:00 UTC == 00:00 Istanbul).
MARKET_DAY_OFFSET_MS = load_config().market_day_start_utc_hour * HOUR_MS


def market_day_start_ms(t_ms: int) -> int:
    """Start of the market day containing t_ms."""
    return t_ms - (t_ms - MARKET_DAY_OFFSET_MS) % DAY_MS
EPOCH_MONDAY_MS = 345_600_000  # 1970-01-05 00:00 UTC, a Monday


@dataclass(frozen=True)
class EarningsReport:
    company_id: str
    time_ms: int
    week_index: int
    net_income_kurus: int
    eps_kurus: int
    book_value_per_share_kurus: int
    surprise: float  # internal, never published


@dataclass(frozen=True)
class DividendEvent:
    company_id: str
    announce_ms: int
    ex_ms: int
    amount_per_share_kurus: int


def earnings_time(company: Company, week_index: int) -> int:
    return (
        EPOCH_MONDAY_MS
        + week_index * 7 * DAY_MS
        + company.earnings_weekday * DAY_MS
        + 6 * HOUR_MS
    )


def earnings_surprise(company: Company, rng: Rng, week_index: int) -> float:
    """Hidden surprise of one report; it does not depend on the price path."""
    # 0.15 and the formula are frozen while a live model uses them.
    return 0.15 * rng.normal(f"earn|{company.id}", earnings_time(company, week_index))


def make_earnings(
    company: Company, state: CompanyState, rng: Rng, week_index: int
) -> tuple[EarningsReport, float]:
    t = earnings_time(company, week_index)
    surprise = earnings_surprise(company, rng, week_index)
    value_tl = math.exp(state.log_value)
    shares = company.shares_outstanding
    net_income = round(value_tl * 100 * shares * 0.08 / 52 * (1 + surprise))
    # accounting noise: book value must not reveal the hidden fundamental value exactly
    book_noise = math.exp(0.10 * rng.normal(f"book|{company.id}", t))
    report = EarningsReport(
        company_id=company.id,
        time_ms=t,
        week_index=week_index,
        net_income_kurus=net_income,
        eps_kurus=round(net_income / shares),
        book_value_per_share_kurus=round(0.6 * value_tl * 100 * book_noise),
        surprise=surprise,
    )
    return report, 0.25 * surprise


def make_dividend(
    company: Company, state: CompanyState, report: EarningsReport
) -> DividendEvent | None:
    if company.dividend_yield <= 0 or report.week_index % 4 != 0:
        return None
    amount = round(price_kurus(state) * company.dividend_yield / 13)
    if amount == 0:
        return None
    return DividendEvent(
        company_id=company.id,
        announce_ms=report.time_ms,
        ex_ms=report.time_ms + 2 * DAY_MS,
        amount_per_share_kurus=amount,
    )
