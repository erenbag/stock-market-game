"""Market simulator: steps a MarketState on a time grid, applying events in order.

A schedule of ``(model, from_ms)`` pairs switches to the new news model. Events and
steps at or before the first switch time belong to the old model. Everything the new
model needs is computed again from the seed and the time, so the result does not
depend on how the production is split into calls or simulators.
"""

from __future__ import annotations

import heapq
import math
from dataclasses import dataclass
from itertools import count, pairwise

from market_engine.config import load_config
from market_engine.corporate import (
    DAY_MS,
    EPOCH_MONDAY_MS,
    DividendEvent,
    EarningsReport,
    earnings_time,
    make_dividend,
    make_earnings,
)
from market_engine.funds import (
    NAV_TIME_OF_DAY_MS,
    FundNav,
    next_balanced_nav_e4,
    next_money_market_nav_e4,
    sector_nav_e4,
)
from market_engine.impact import NoImpact, PriceImpact
from market_engine.model import (
    CompanyState,
    ModelParams,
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
from market_engine.news import HOUR_MS, NewsEvent, news_for_hour
from market_engine.news_v2 import Effect, Hour, NewsModel, earnings_effects, events_of_hour
from market_engine.rng import Rng
from market_engine.universe import Company, Universe, build_universe

WEEK_MS = 7 * DAY_MS
_EARNINGS_OFFSET_MS = 6 * HOUR_MS


@dataclass(frozen=True)
class MarketState:
    t_ms: int
    companies: dict[str, CompanyState]
    fund_nav_e4: dict[str, int]
    pending_dividends: tuple[DividendEvent, ...]


@dataclass(frozen=True)
class StepOutput:
    prices: list[tuple[int, dict[str, int]]]
    news: list[NewsEvent]
    earnings: list[EarningsReport]
    dividends: list[DividendEvent]
    fund_navs: list[FundNav]


def initial_market_state(universe: Universe, t_ms: int) -> MarketState:
    return MarketState(
        t_ms=t_ms,
        companies={c.id: initial_state(c) for c in universe.companies},
        fund_nav_e4={f.id: f.initial_nav_e4 for f in universe.funds},
        pending_dividends=(),
    )


@dataclass(frozen=True)
class _Era:
    """The time ``(from_ms, until_ms]`` in which first items belong to one model."""

    model: NewsModel
    from_ms: int
    until_ms: int | None  # None: no later switch
    params: dict[str, ModelParams]


@dataclass(frozen=True)
class _Block:
    """What the new model does in ``(start_ms, end_ms]``, whole hours around a step."""

    start_ms: int
    end_ms: int
    news: tuple[tuple[NewsEvent, _Era], ...]
    effects: dict[str, tuple[Effect, ...]]  # by company, in the order of summation


def _floor_hour(t_ms: int) -> int:
    return t_ms // HOUR_MS * HOUR_MS


def _report_weeks(c: Company, after_ms: int, until_ms: int) -> range:
    """Weeks whose earnings report comes out in ``(after_ms, until_ms]``."""
    off = EPOCH_MONDAY_MS + c.earnings_weekday * DAY_MS + _EARNINGS_OFFSET_MS
    return range((after_ms - off) // WEEK_MS + 1, (until_ms - off) // WEEK_MS + 1)


class Simulator:
    def __init__(
        self,
        universe: Universe,
        rng: Rng,
        signal_accuracy: float,
        impact: PriceImpact | None = None,
        schedule: tuple[tuple[NewsModel, int], ...] = (),
    ) -> None:
        switches = [from_ms for _, from_ms in schedule]
        if any(b <= a for a, b in pairwise(switches)):
            raise ValueError("switch times must be ascending")
        self.universe = universe
        self.rng = rng
        self.signal_accuracy = signal_accuracy
        self.impact: PriceImpact = impact if impact is not None else NoImpact()
        self._params: dict[str, ModelParams] = {c.id: params_for(c) for c in universe.companies}
        ends: list[int | None] = [*switches[1:], None]
        self._eras = tuple(
            _Era(
                model,
                from_ms,
                ends[i],
                {c.id: params_v2(c, model.value_vol, model.noise_std) for c in universe.companies},
            )
            for i, (model, from_ms) in enumerate(schedule)
        )
        # Pure functions of the seed and the time; kept only to save work.
        self._hours: dict[int, tuple[tuple[_Era, Hour], ...]] = {}
        self._block: _Block | None = None

    def advance(
        self, state: MarketState, until_ms: int, step_ms: int
    ) -> tuple[MarketState, StepOutput]:
        if step_ms <= 0 or until_ms % step_ms != 0:
            raise ValueError("until_ms must be a multiple of a positive step_ms")
        if until_ms <= state.t_ms:
            raise ValueError("until_ms must be after the state time")
        u = self.universe
        companies = dict(state.companies)
        fund_navs_now = dict(state.fund_nav_e4)
        pending = list(state.pending_dividends)
        out = StepOutput([], [], [], [], [])
        t_prev = state.t_ms
        t = (t_prev // step_ms + 1) * step_ms
        while t <= until_ms:
            self._apply_events(companies, pending, out, t_prev, t)
            dt_days = (t - t_prev) / DAY_MS
            era = self._era_at(t)
            if era is None:
                for c in u.companies:
                    companies[c.id] = step(
                        companies[c.id],
                        self._params[c.id],
                        dt_days,
                        self.rng.normal(f"v|{c.id}", t),
                        self.rng.normal(f"p|{c.id}", t),
                        self.impact.shock(c.id, t),
                    )
            else:
                effects = self._block_of(t_prev, t).effects
                for c in u.companies:
                    moved, price_only = self._run_effects(effects[c.id], c.id, t_prev, t)
                    companies[c.id] = step_v2(
                        companies[c.id],
                        era.params[c.id],
                        dt_days,
                        self.rng.normal(f"v|{c.id}", t),
                        self.rng.normal(f"p|{c.id}", t),
                        moved=moved,
                        price_only=price_only,
                        impact=self.impact.shock(c.id, t),
                    )
            prices = {c.id: price_kurus(companies[c.id]) for c in u.companies}
            out.prices.append((t, prices))
            self._record_navs(fund_navs_now, prices, out, t_prev, t)
            t_prev = t
            t += step_ms
        new_state = MarketState(
            t_ms=t_prev,
            companies=companies,
            fund_nav_e4=fund_navs_now,
            pending_dividends=tuple(pending),
        )
        return new_state, out

    def _era_at(self, t_ms: int) -> _Era | None:
        """Era of an event or of a step that ends at ``t_ms``; None is the old model."""
        for era in reversed(self._eras):
            if era.from_ms < t_ms:
                return era
        return None

    def _hour(self, hour_ms: int) -> tuple[tuple[_Era, Hour], ...]:
        """First items of one hour with all that follows from them, by era."""
        if hour_ms not in self._hours:
            self._hours[hour_ms] = tuple(
                (
                    era,
                    events_of_hour(
                        self.universe, self.rng, hour_ms, era.model, era.from_ms, era.until_ms
                    ),
                )
                for era in self._eras
                if era.from_ms < hour_ms + HOUR_MS
                and (era.until_ms is None or hour_ms <= era.until_ms)
            )
        return self._hours[hour_ms]

    def _block_of(self, t_prev: int, t: int) -> _Block:
        """News and running effects of the whole hours around the step ``(t_prev, t]``."""
        start = _floor_hour(t_prev)
        end = _floor_hour(t + HOUR_MS - 1)
        block = self._block
        if block is not None and (block.start_ms, block.end_ms) == (start, end):
            return block
        first = _floor_hour(
            max(
                start - max(era.model.lookback_ms for era in self._eras),
                self._eras[0].from_ms,
            )
        )
        last = end + max(era.model.lookahead_ms for era in self._eras)
        self._hours = {h: found for h, found in self._hours.items() if h >= first}
        news: list[tuple[NewsEvent, _Era]] = []
        effects: dict[str, list[Effect]] = {c.id: [] for c in self.universe.companies}

        def keep(company_id: str, x: Effect) -> None:
            if x.start_ms <= end and x.end_ms > start:
                effects[company_id].append(x)

        for h in range(first, last + 1, HOUR_MS):
            for era, hour in self._hour(h):
                news += [(e, era) for e in hour.news if start < e.time_ms <= end]
                for company_id, x in hour.effects:
                    keep(company_id, x)
        for c in self.universe.companies:
            for week in _report_weeks(c, first, end):
                era = self._era_at(earnings_time(c, week))
                if era is not None:
                    for x in earnings_effects(era.model, c, self.rng, week):
                        keep(c.id, x)
        # A fixed order of summation: float sums must not depend on how they were found.
        block = _Block(
            start,
            end,
            tuple(news),
            {
                company_id: tuple(sorted(found, key=lambda x: (x.start_ms, x.end_ms, x.mean, x.sd)))
                for company_id, found in effects.items()
            },
        )
        self._block = block
        return block

    def _run_effects(
        self, effects: tuple[Effect, ...], company_id: str, t_prev: int, t: int
    ) -> tuple[float, float]:
        """Log changes of the step ``(t_prev, t]``: of value and price, and of the price alone."""
        moved = price_only = variance = 0.0
        for x in effects:
            if x.start_ms > t or x.end_ms <= t_prev:
                continue
            share = x.part(t) - x.part(t_prev)
            if share <= 0.0:
                continue
            if x.price_only:
                price_only += x.mean * share  # fake moves have no deviation
            else:
                moved += x.mean * share
                variance += x.sd * x.sd * share
        if variance > 0.0:
            moved += math.sqrt(variance) * self.rng.normal(f"a|{company_id}", t)
        return moved, price_only

    def _apply_events(
        self,
        companies: dict[str, CompanyState],
        pending: list[DividendEvent],
        out: StepOutput,
        t_prev: int,
        t: int,
    ) -> None:
        u = self.universe
        # heap entries: (time, id, sequence number, kind, payload). Two follow-ups can share
        # time and id; the sequence number keeps the heap from comparing payloads.
        heap: list[tuple[int, str, int, str, object]] = []
        sequence = count()

        def push(time_ms: int, event_id: str, kind: str, payload: object) -> None:
            heapq.heappush(heap, (time_ms, event_id, next(sequence), kind, payload))

        old_until = min(t, self._eras[0].from_ms) if self._eras else t
        h = _floor_hour(t_prev)
        while h <= old_until:
            for e in news_for_hour(u, self.rng, h, self.signal_accuracy):
                if t_prev < e.time_ms <= old_until:
                    push(e.time_ms, e.id, "news", (e, None))
            h += HOUR_MS
        if old_until < t:
            for e, era in self._block_of(t_prev, t).news:
                if t_prev < e.time_ms <= t:
                    push(e.time_ms, e.id, "news", (e, era))
        for c in u.companies:
            for w in _report_weeks(c, t_prev, t):
                et = earnings_time(c, w)
                push(et, f"{et}-{c.id}-earn", "earn", (c, w))
        keep: list[DividendEvent] = []
        for d in pending:
            if t_prev < d.ex_ms <= t:
                push(d.ex_ms, f"{d.ex_ms}-{d.company_id}-div", "div", d)
            else:
                keep.append(d)
        pending[:] = keep

        while heap:
            _, _, _, kind, payload = heapq.heappop(heap)
            if kind == "news":
                self._apply_news(companies, out, *payload)  # type: ignore[misc]
            elif kind == "earn":
                company, week = payload  # type: ignore[misc]
                report, change = make_earnings(company, companies[company.id], self.rng, week)
                era = self._era_at(report.time_ms)
                if era is None:
                    companies[company.id] = apply_fundamental(
                        companies[company.id], self._params[company.id], change
                    )
                else:
                    model = era.model
                    companies[company.id] = apply_jump(
                        companies[company.id],
                        era.params[company.id],
                        model.earnings_share * report.surprise * model.factor(company),
                    )
                out.earnings.append(report)
                div = make_dividend(company, companies[company.id], report)
                if div is not None:
                    if t_prev < div.ex_ms <= t:
                        push(div.ex_ms, f"{div.ex_ms}-{div.company_id}-div", "div", div)
                    else:
                        pending.append(div)
            else:
                d = payload
                companies[d.company_id] = apply_dividend(  # type: ignore[attr-defined]
                    companies[d.company_id],  # type: ignore[attr-defined]
                    self._params[d.company_id],  # type: ignore[attr-defined]
                    d.amount_per_share_kurus / 100,  # type: ignore[attr-defined]
                )
                out.dividends.append(d)  # type: ignore[arg-type]

    def _apply_news(
        self,
        companies: dict[str, CompanyState],
        out: StepOutput,
        e: NewsEvent,
        era: _Era | None,
    ) -> None:
        out.news.append(e)
        if e.kind == "sector":
            targets = self.universe.members(e.sector_id or "")
        else:
            targets = (self.universe.company(e.company_id or ""),)
        for c in targets:
            if era is not None:
                # Only a sector item still lacks the class factor.
                factor = era.model.factor(c) if e.kind == "sector" else 1.0
                companies[c.id] = apply_jump(companies[c.id], era.params[c.id], e.effect * factor)
            elif e.kind == "rumor":
                companies[c.id] = apply_rumor(companies[c.id], e.effect)
            else:
                companies[c.id] = apply_fundamental(companies[c.id], self._params[c.id], e.effect)

    def _record_navs(
        self,
        navs: dict[str, int],
        prices: dict[str, int],
        out: StepOutput,
        t_prev: int,
        t: int,
    ) -> None:
        day = (t_prev - NAV_TIME_OF_DAY_MS) // DAY_MS + 1
        while day * DAY_MS + NAV_TIME_OF_DAY_MS <= t:
            nav_t = day * DAY_MS + NAV_TIME_OF_DAY_MS
            for f in self.universe.funds:
                if f.kind == "sector":
                    nav = sector_nav_e4(f, self.universe, prices)
                elif f.kind == "money_market":
                    nav = next_money_market_nav_e4(navs[f.id], self.rng, nav_t)
                else:
                    nav = next_balanced_nav_e4(navs[f.id], self.rng, nav_t)
                navs[f.id] = nav
                out.fund_navs.append(FundNav(f.id, nav_t, nav))
            day += 1


def live_simulator(seed: bytes, schedule: tuple[tuple[NewsModel, int], ...]) -> Simulator:
    """The simulator of every command; the schedule has no default so that none forgets it."""
    return Simulator(
        build_universe(), Rng(seed), load_config().signal_accuracy, schedule=schedule
    )
