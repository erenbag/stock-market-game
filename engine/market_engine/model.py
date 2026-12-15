"""Pure price model: fundamental value, rumor and mean-reverting price.

All functions are pure; randomness is supplied by the caller as standard
normal draws. The step uses the exact Ornstein-Uhlenbeck transition, so the
distribution does not depend on the step length.
"""

from __future__ import annotations

import math
from dataclasses import dataclass, replace

from market_engine.universe import Company

_VOL_MULTIPLIER = {1: 0.6, 2: 1.0, 3: 1.6}
_FLOOR_FRACTION = 0.02


@dataclass(frozen=True)
class CompanyState:
    log_value: float
    log_price: float
    rumor: float


@dataclass(frozen=True)
class ModelParams:
    drift_per_day: float
    value_vol: float
    reversion: float
    price_vol: float
    rumor_halflife_days: float
    log_floor: float


def params_for(company: Company) -> ModelParams:
    m = _VOL_MULTIPLIER[company.vol_class]
    reversion = math.log(2) / 2.0
    stationary_std = 0.04 * m
    return ModelParams(
        drift_per_day=0.06 / 365,
        value_vol=0.25 * m / math.sqrt(365),
        reversion=reversion,
        price_vol=stationary_std * math.sqrt(2 * reversion),
        rumor_halflife_days=1.5,
        log_floor=math.log(_FLOOR_FRACTION * company.initial_price_kurus / 100),
    )


def initial_state(company: Company) -> CompanyState:
    log_p = math.log(company.initial_price_kurus / 100)
    return CompanyState(log_value=log_p, log_price=log_p, rumor=0.0)


def step(
    state: CompanyState,
    params: ModelParams,
    dt_days: float,
    z_value: float,
    z_price: float,
    impact: float = 0.0,
) -> CompanyState:
    p = params
    log_value = max(
        p.log_floor,
        state.log_value + p.drift_per_day * dt_days + p.value_vol * math.sqrt(dt_days) * z_value,
    )
    rumor = state.rumor * 0.5 ** (dt_days / p.rumor_halflife_days)
    target = log_value + rumor + impact
    a = math.exp(-p.reversion * dt_days)
    noise = p.price_vol * math.sqrt((1 - a * a) / (2 * p.reversion)) * z_price
    log_price = max(p.log_floor, target + (state.log_price - target) * a + noise)
    return CompanyState(log_value=log_value, log_price=log_price, rumor=rumor)


def apply_fundamental(state: CompanyState, params: ModelParams, log_change: float) -> CompanyState:
    """Permanent change of fundamental value; price follows via reversion."""
    return replace(state, log_value=max(params.log_floor, state.log_value + log_change))


def apply_rumor(state: CompanyState, log_change: float) -> CompanyState:
    """Temporary price pressure that decays with the rumor half-life."""
    return replace(state, rumor=state.rumor + log_change)


def apply_dividend(state: CompanyState, params: ModelParams, amount_tl: float) -> CompanyState:
    """Ex-dividend drop: both value and price fall by the paid amount."""
    price_tl = math.exp(state.log_price)
    if amount_tl >= price_tl:
        shift = -math.inf
    else:
        shift = math.log(1 - amount_tl / price_tl)
    return replace(
        state,
        log_value=max(params.log_floor, state.log_value + shift),
        log_price=max(params.log_floor, state.log_price + shift),
    )


def price_kurus(state: CompanyState) -> int:
    return round(math.exp(state.log_price) * 100)
