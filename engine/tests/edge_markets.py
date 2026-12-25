"""Simulated markets and trade statistics for test_news_edge.py.

The markets are made in processes of their own: together they take minutes, and
`--dist loadfile` can only spread whole files. Pure functions, no fixtures.
"""

import math
import multiprocessing
import os
from array import array
from concurrent.futures import ProcessPoolExecutor
from dataclasses import dataclass

from market_engine.corporate import EPOCH_MONDAY_MS
from market_engine.news_v2 import NewsModel, load_templates
from market_engine.rng import Rng
from market_engine.simulator import Simulator, initial_market_state
from market_engine.universe import build_universe

MINUTE_MS = 60_000
HOUR = 60  # all times and durations below are minutes from the start
DAY = 24 * HOUR
DAYS = 46
END = DAYS * DAY
START_MS = EPOCH_MONDAY_MS + 52 * 7 * 86_400_000 * 55  # a Monday, 00:00 UTC
MODEL = NewsModel(2)
U = build_universe()
IDS = tuple(c.id for c in U.companies)
CLASS_OF = {c.id: c.vol_class for c in U.companies}
MEMBERS = {k: tuple(i for i in IDS if CLASS_OF[i] == k) for k in (1, 2, 3)}


@dataclass(frozen=True)
class Item:
    """One published item for one company, with the direction a player can read from it."""

    company: str
    kind: str  # a news kind or "earnings"
    before: int  # last minute before the item
    first: int  # first minute whose price contains it
    sign: int  # +1 good, -1 bad; 0: no direction of its own (follow-ups)


@dataclass(frozen=True)
class Market:
    prices: dict[str, array]  # company -> price in kurus at minute 0..END
    items: tuple[Item, ...]

    def change(self, company: str, a: int, b: int) -> float:
        """Log change of the price between two minutes."""
        p = self.prices[company]
        return math.log(p[b] / p[a])

    def excess(self, company: str, a: int, b: int) -> float:
        """Return of buying at ``a`` and selling at ``b``, above the mean of the risk class."""
        members = MEMBERS[CLASS_OF[company]]
        mean = sum(self.prices[i][b] / self.prices[i][a] for i in members) / len(members)
        return self.prices[company][b] / self.prices[company][a] - mean


def simulate(seed: bytes) -> Market:
    sim = Simulator(U, Rng(seed), MODEL.accuracy, schedule=((MODEL, START_MS),))
    state = initial_market_state(U, START_MS)
    prices = {c.id: array("i", [c.initial_price_kurus]) for c in U.companies}
    direction = {t.id: t.direction for t in load_templates(MODEL.templates)}
    items: list[Item] = []

    def add(company: str, kind: str, time_ms: int, sign: int) -> None:
        first = -((START_MS - time_ms) // MINUTE_MS)  # rounded up
        items.append(Item(company, kind, first - 1, first, sign))

    for day in range(1, DAYS + 1):
        state, out = sim.advance(state, START_MS + day * DAY * MINUTE_MS, MINUTE_MS)
        for _, row in out.prices:
            for company, price in row.items():
                prices[company].append(price)
        for e in out.news:
            targets = [e.company_id] if e.company_id else [
                c.id for c in U.members(e.sector_id)
            ]
            sign = {"up": 1, "down": -1, None: 0}[direction[e.template_id]]
            for company in targets:
                add(company, e.kind, e.time_ms, sign)
        # The surprise is hidden, but its sign is fair to use: the published net income,
        # compared with the price just before the report, gives almost always the same sign.
        for r in out.earnings:
            add(r.company_id, "earnings", r.time_ms, 1 if r.surprise > 0 else -1)
    return Market(prices, tuple(items))


def simulate_all(seeds: list[bytes]) -> list[Market]:
    # "spawn" everywhere: a pytest-xdist worker has threads and must not be forked.
    context = multiprocessing.get_context("spawn")
    workers = min(len(seeds), os.cpu_count() or 1)
    with ProcessPoolExecutor(workers, mp_context=context) as pool:
        return list(pool.map(simulate, seeds))
