"""Market simulator: steps a MarketState on a time grid, applying events in order."""

from __future__ import annotations

import heapq
from dataclasses import dataclass

from market_engine.corporate import (
    DAY_MS,
    EPOCH_MONDAY_MS,
    DividendEvent,
    EarningsReport,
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
    apply_rumor,
    initial_state,
    params_for,
    price_kurus,
    step,
)
from market_engine.news import HOUR_MS, NewsEvent, news_for_hour
from market_engine.rng import Rng
from market_engine.universe import Universe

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


class Simulator:
    def __init__(
        self,
        universe: Universe,
        rng: Rng,
        signal_accuracy: float,
        impact: PriceImpact | None = None,
    ) -> None:
        self.universe = universe
        self.rng = rng
        self.signal_accuracy = signal_accuracy
        self.impact: PriceImpact = impact if impact is not None else NoImpact()
        self._params: dict[str, ModelParams] = {c.id: params_for(c) for c in universe.companies}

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
            for c in u.companies:
                companies[c.id] = step(
                    companies[c.id],
                    self._params[c.id],
                    dt_days,
                    self.rng.normal(f"v|{c.id}", t),
                    self.rng.normal(f"p|{c.id}", t),
                    self.impact.shock(c.id, t),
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

    def _apply_events(
        self,
        companies: dict[str, CompanyState],
        pending: list[DividendEvent],
        out: StepOutput,
        t_prev: int,
        t: int,
    ) -> None:
        u = self.universe
        # heap entries: (time, id, kind, payload); ids are unique per kind
        heap: list[tuple[int, str, str, object]] = []
        h = (t_prev // HOUR_MS) * HOUR_MS
        while h <= t:
            for e in news_for_hour(u, self.rng, h, self.signal_accuracy):
                if t_prev < e.time_ms <= t:
                    heapq.heappush(heap, (e.time_ms, e.id, "news", e))
            h += HOUR_MS
        for c in u.companies:
            off = EPOCH_MONDAY_MS + c.earnings_weekday * DAY_MS + _EARNINGS_OFFSET_MS
            for w in range((t_prev - off) // WEEK_MS + 1, (t - off) // WEEK_MS + 1):
                et = off + w * WEEK_MS
                heapq.heappush(heap, (et, f"{et}-{c.id}-earn", "earn", (c, w)))
        keep: list[DividendEvent] = []
        for d in pending:
            if t_prev < d.ex_ms <= t:
                heapq.heappush(heap, (d.ex_ms, f"{d.ex_ms}-{d.company_id}-div", "div", d))
            else:
                keep.append(d)
        pending[:] = keep

        while heap:
            _, _, kind, payload = heapq.heappop(heap)
            if kind == "news":
                self._apply_news(companies, out, payload)  # type: ignore[arg-type]
            elif kind == "earn":
                company, week = payload  # type: ignore[misc]
                report, change = make_earnings(company, companies[company.id], self.rng, week)
                companies[company.id] = apply_fundamental(
                    companies[company.id], self._params[company.id], change
                )
                out.earnings.append(report)
                div = make_dividend(company, companies[company.id], report)
                if div is not None:
                    if t_prev < div.ex_ms <= t:
                        heapq.heappush(
                            heap, (div.ex_ms, f"{div.ex_ms}-{div.company_id}-div", "div", div)
                        )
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
        self, companies: dict[str, CompanyState], out: StepOutput, e: NewsEvent
    ) -> None:
        out.news.append(e)
        if e.kind == "sector":
            targets = [c.id for c in self.universe.members(e.sector_id or "")]
        else:
            targets = [e.company_id or ""]
        for cid in targets:
            if e.kind == "rumor":
                companies[cid] = apply_rumor(companies[cid], e.effect)
            else:
                companies[cid] = apply_fundamental(companies[cid], self._params[cid], e.effect)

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
