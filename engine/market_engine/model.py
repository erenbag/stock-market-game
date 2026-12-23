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
    # Frozen while a live model uses it: params_v2 takes drift, reversion and floor from here.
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


def params_v2(company: Company, value_vol: float, noise_std: float) -> ModelParams:
    """Parameters of the new news model.

    ``value_vol`` is the yearly value volatility and ``noise_std`` the stationary
    deviation of the price noise, both for volatility class 2.
    """
    base = params_for(company)
    m = _VOL_MULTIPLIER[company.vol_class]
    return replace(
        base,
        value_vol=value_vol * m / math.sqrt(365),
        price_vol=noise_std * m * math.sqrt(2 * base.reversion),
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


def step_v2(
    state: CompanyState,
    params: ModelParams,
    dt_days: float,
    z_value: float,
    z_price: float,
    moved: float = 0.0,
    price_only: float = 0.0,
    impact: float = 0.0,
) -> CompanyState:
    """One step in which value changes reach the price at once and in full.

    ``moved`` is the log change that running effects add to the value in this
    step. ``price_only`` is added to the price alone. Only the gap between price
    and value (noise, fake moves, impact) reverts with the 2 day half-life.
    """
    p = params
    a = math.exp(-p.reversion * dt_days)
    noise = p.price_vol * math.sqrt((1 - a * a) / (2 * p.reversion)) * z_price
    gap = (state.log_price - state.log_value - state.rumor - impact) * a + noise + price_only
    value_noise = p.value_vol * math.sqrt(dt_days) * z_value
    log_value = max(
        p.log_floor, state.log_value + p.drift_per_day * dt_days + value_noise + moved
    )
    rumor = state.rumor * 0.5 ** (dt_days / p.rumor_halflife_days)
    log_price = max(p.log_floor, log_value + rumor + impact + gap)
    return CompanyState(log_value=log_value, log_price=log_price, rumor=rumor)


def apply_jump(state: CompanyState, params: ModelParams, log_change: float) -> CompanyState:
    """Immediate change of value and price by the same log amount; each keeps the floor."""
    return replace(
        state,
        log_value=max(params.log_floor, state.log_value + log_change),
        log_price=max(params.log_floor, state.log_price + log_change),
    )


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
