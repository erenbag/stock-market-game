"""New news model: event generation and the effects that run on after a news item.

Every event and effect is a pure function of the seed and the time. An effect is
a pure function of time too: the simulator turns the share reached at two moments
into the mean and variance of the step between them.

Strengths, the outcome of a rumor, leaks and fake moves are secret. They stay in
`NewsEvent.effect` and `Effect` and are never published or logged.
"""

from __future__ import annotations

import json
import math
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from functools import cache
from importlib import resources
from itertools import pairwise
from typing import TYPE_CHECKING

from market_engine.corporate import DAY_MS, earnings_surprise, earnings_time
from market_engine.errors import StateError, UsageError
from market_engine.news import GRID_MS, HOUR_MS, SLOTS_PER_HOUR, NewsEvent
from market_engine.rng import Rng
from market_engine.universe import Company, Universe

if TYPE_CHECKING:
    from market_engine.state import SavedState  # state imports this module

_MINUTE_MS = 60_000
_SHAPES = ("linear", "decay")
_SIGN = {"up": 1.0, "down": -1.0}


@dataclass(frozen=True)
class Effect:
    """Log price contribution spread over ``(start_ms, end_ms]``."""

    start_ms: int
    end_ms: int
    mean: float
    sd: float
    shape: str  # "linear" | "decay"
    price_only: bool = False
    halflife_ms: int | None = None  # of the "decay" shape; comes from the NewsModel

    def __post_init__(self) -> None:
        if self.shape not in _SHAPES:
            raise ValueError(f"unknown effect shape: {self.shape!r}")
        if self.end_ms < self.start_ms:
            raise ValueError("effect end is before its start")
        if self.shape == "decay" and (self.halflife_ms is None or self.halflife_ms <= 0):
            raise ValueError("a decay effect needs a positive half-life")

    def part(self, t_ms: int) -> float:
        """Share of the effect reached at ``t_ms``: 0 up to the start, 1 from the end on.

        An effect without duration is complete at its own moment.
        """
        if t_ms >= self.end_ms:
            return 1.0
        if t_ms <= self.start_ms:
            return 0.0
        elapsed = t_ms - self.start_ms
        duration = self.end_ms - self.start_ms
        if self.shape == "linear":
            return elapsed / duration
        return (1 - 0.5 ** (elapsed / self.halflife_ms)) / (
            1 - 0.5 ** (duration / self.halflife_ms)
        )


@dataclass(frozen=True)
class NewsModel:
    """Every constant of one model version.

    Never change a version (or a default below) once it is live: past events are
    computed again from these numbers. Add a new version and a new switch time.
    """

    version: int
    accuracy: float = 0.7  # share of rumors that are confirmed
    templates: str = "news_templates_v2.json"

    company_news_per_day: float = 0.5
    sector_news_per_day: float = 0.2
    # Cumulative shares of company news, in the order in which they are cut.
    kind_cuts: tuple[tuple[str, float], ...] = (
        ("major", 0.015),
        ("long_term", 0.095),
        ("fundamental", 0.50),
        ("rumor", 1.0),
    )

    # Strength ranges (log) before the class factor.
    fundamental_strength: tuple[float, float] = (0.015, 0.055)
    major_strength: tuple[float, float] = (0.10, 0.20)
    long_term_strength: tuple[float, float] = (0.02, 0.05)
    rumor_strength: tuple[float, float] = (0.03, 0.07)
    sector_strength: tuple[float, float] = (0.01, 0.03)
    class_factors: tuple[float, float, float] = (0.7, 1.0, 1.25)  # vol_class 1, 2, 3

    # Movement in the hour after an item; shares of its strength.
    after_ms: int = 60 * _MINUTE_MS
    after_halflife_ms: int = 5 * _MINUTE_MS
    after_mean: float = 0.10
    after_sd: float = 0.45

    # Slow part of long-term news.
    long_term_ms: int = 21 * DAY_MS
    long_term_mean: float = 0.40
    long_term_sd: float = 0.60

    # Rumors: part of the strength at once, the rest or the reversal with the follow-up.
    rumor_jump: float = 0.7
    confirmed_jump: float = 0.3
    rumor_after_sd: float = 0.15  # share of the jump
    resolve_min_ms: int = 10 * _MINUTE_MS
    resolve_ratio: float = 144.0  # longest delay / shortest delay

    # Moves before the news and moves without news; both have the same size and length.
    leak_probability: float = 0.25
    false_moves_per_day: float = 0.15
    move_share: float = 0.15
    move_strength: tuple[float, float] = (0.015, 0.055)
    move_min_ms: int = 30 * _MINUTE_MS
    move_max_ms: int = 120 * _MINUTE_MS

    earnings_share: float = 0.25  # strength per unit of earnings surprise

    # Base noise for volatility class 2 (see model.params_v2).
    value_vol: float = 0.36
    noise_std: float = 0.005

    def factor(self, c: Company) -> float:
        return self.class_factors[c.vol_class - 1]

    @property
    def lookback_ms(self) -> int:
        """Longest time from a first item to the end of its last effect."""
        settled = math.ceil(self.resolve_min_ms * self.resolve_ratio) + self.after_ms
        return max(self.after_ms, self.long_term_ms, self.move_max_ms, settled)

    @property
    def lookahead_ms(self) -> int:
        """Longest time from the start of a leak to its news."""
        return self.move_max_ms


MODELS: dict[int, NewsModel] = {2: NewsModel(2)}
# (version, from_ms), ascending; from_ms is the start of a 6-hour window. A new row must lie at
# least 48 hours after the merge: docs/runbook.md, RUNBOOK_SWITCH.
LIVE_SCHEDULE: tuple[tuple[int, int], ...] = ((2, 1_798_416_000_000),)  # 2026-12-28T00:00Z
RUNBOOK_SWITCH = "Model geçişi ve geri dönüş"
_WINDOW_MS = 6 * HOUR_MS  # publish.WINDOW_MS; publish imports this module

Schedule = tuple[tuple[NewsModel, int], ...]


def _live_schedule() -> Schedule:
    """LIVE_SCHEDULE with its models; refuses rows the commands cannot follow."""
    for version, from_ms in LIVE_SCHEDULE:
        if version not in MODELS:
            raise StateError(f"LIVE_SCHEDULE names the unknown news model {version}")
        if from_ms % _WINDOW_MS != 0:
            raise UsageError(
                f"LIVE_SCHEDULE: the switch time {from_ms} of news model {version} is not the "
                "start of a 6-hour window (00/06/12/18 UTC)"
            )
    if any(b[0] <= a[0] or b[1] <= a[1] for a, b in pairwise(LIVE_SCHEDULE)):
        raise UsageError("LIVE_SCHEDULE: versions and switch times must be ascending")
    return tuple((MODELS[version], from_ms) for version, from_ms in LIVE_SCHEDULE)


def utc_text(t_ms: int) -> str:
    t = datetime(1970, 1, 1, tzinfo=UTC) + timedelta(milliseconds=t_ms)
    return t.strftime("%Y-%m-%dT%H:%M:%SZ")


def schedule_for(saved: SavedState) -> Schedule:
    """The switches that continue ``saved``: the recorded ones, then those still to come.

    A recorded switch wins over LIVE_SCHEDULE. A state later than a switch it has no record
    of was produced by the wrong model: continuing it would change published prices.
    """
    newest = saved.news_models[-1][0] if saved.news_models else 0
    coming = tuple(row for row in _live_schedule() if row[0].version > newest)
    for model, from_ms in coming:
        if from_ms < saved.state.t_ms:
            raise StateError(
                f"the state is at {utc_text(saved.state.t_ms)}, after the switch to news model "
                f"{model.version} at {utc_text(from_ms)}, but has no record of it: an old commit was "
                "run again or the switch time is too early. Nothing was written; see "
                f'docs/runbook.md, "{RUNBOOK_SWITCH}"'
            )
    return tuple((MODELS[version], from_ms) for version, from_ms in saved.news_models) + coming


def genesis_schedule(start_ms: int) -> Schedule:
    """A new market uses the newest scheduled model from the start of its history.

    Not from time 0: rumors before the start would be answered in a market that never
    published them. Without a schedule the new models are dormant.
    """
    return tuple((model, start_ms) for model, _ in _live_schedule()[-1:])


def passed_switches(schedule: Schedule, t_ms: int) -> tuple[tuple[int, int], ...]:
    """What a state at ``t_ms`` records; a switch at its own moment is not passed yet."""
    return tuple((model.version, from_ms) for model, from_ms in schedule if from_ms < t_ms)


@dataclass(frozen=True)
class Template:
    id: str
    kind: str
    direction: str | None  # "up" | "down"; None: a follow-up takes the sign of its rumor
    text_tr: str


@cache
def load_templates(name: str) -> tuple[Template, ...]:
    raw = (resources.files("market_engine") / name).read_text(encoding="utf-8")
    return tuple(Template(**t) for t in json.loads(raw))


@cache
def _pool(name: str, kind: str) -> tuple[Template, ...]:
    return tuple(t for t in load_templates(name) if t.kind == kind)


@dataclass(frozen=True)
class Hour:
    news: tuple[NewsEvent, ...]  # first items and their follow-ups (any later time)
    effects: tuple[tuple[str, Effect], ...]  # (company id, effect)


def _between(bounds: tuple[float, float], u: float) -> float:
    low, high = bounds
    return low + u * (high - low)


def _choose(pool: tuple[Template, ...], u: float) -> Template:
    return pool[min(int(u * len(pool)), len(pool) - 1)]


def _slot_ms(hour_ms: int, u: float) -> int:
    return hour_ms + min(int(u * SLOTS_PER_HOUR), SLOTS_PER_HOUR - 1) * GRID_MS


def _on_grid(duration_ms: float) -> int:
    return int(duration_ms // GRID_MS) * GRID_MS


def _kind(model: NewsModel, u: float) -> str:
    return next(kind for kind, cut in model.kind_cuts if u < cut)


def _move_duration(model: NewsModel, u: float) -> int:
    return _on_grid(_between((model.move_min_ms, model.move_max_ms), u))


def _move_size(model: NewsModel, c: Company, u: float) -> float:
    """Size of a leak or a fake move; drawn apart from the strength of any news."""
    return model.move_share * _between(model.move_strength, u) * model.factor(c)


def _after(model: NewsModel, t_ms: int, mean: float, sd: float) -> Effect:
    return Effect(
        t_ms, t_ms + model.after_ms, mean, sd, "decay", halflife_ms=model.after_halflife_ms
    )


def _after_news(model: NewsModel, t_ms: int, amount: float) -> Effect:
    return _after(model, t_ms, model.after_mean * amount, model.after_sd * abs(amount))


def _company_event(
    c: Company, t_ms: int, tpl: Template, effect: float, follow_up_of: str | None = None
) -> NewsEvent:
    # Follow-ups of two rumors can very rarely share an id; the simulator handles it.
    return NewsEvent(
        id=f"{t_ms}-{c.id}-{tpl.id}",
        time_ms=t_ms,
        kind=tpl.kind,
        template_id=tpl.id,
        company_id=c.id,
        sector_id=None,
        params={"company": c.id},
        effect=effect,
        follow_up_of=follow_up_of,
    )


def _follow_up(model: NewsModel, rng: Rng, hour_ms: int, c: Company, rumor: NewsEvent,
               amount: float) -> NewsEvent:
    stream = f"n{model.version}-resolve|{c.id}"
    confirmed = rng.uniform(stream, hour_ms, 0) < model.accuracy
    delay = _on_grid(model.resolve_min_ms * model.resolve_ratio ** rng.uniform(stream, hour_ms, 1))
    pool = _pool(model.templates, "rumor_confirmed" if confirmed else "rumor_denied")
    tpl = _choose(pool, rng.uniform(stream, hour_ms, 2))
    # A denial takes back exactly what the rumor added.
    jump = model.confirmed_jump * amount if confirmed else -rumor.effect
    return _company_event(c, rumor.time_ms + delay, tpl, jump, follow_up_of=rumor.id)


def _leak(model: NewsModel, rng: Rng, hour_ms: int, c: Company, t_ms: int, sign: float,
          from_ms: int) -> Effect | None:
    """Part of the news that reaches the price before it; None when nothing leaks."""
    stream = f"n{model.version}-leak|{c.id}"
    if rng.uniform(stream, hour_ms, 0) >= model.leak_probability:
        return None
    start = t_ms - _move_duration(model, rng.uniform(stream, hour_ms, 1))
    if start <= from_ms:
        return None
    size = _move_size(model, c, rng.uniform(stream, hour_ms, 2))
    return Effect(start, t_ms, sign * size, 0.0, "linear")


def _fake_move(model: NewsModel, rng: Rng, hour_ms: int, c: Company) -> Effect | None:
    """A move that looks like a leak but has no news; it fades with the price noise."""
    stream = f"n{model.version}-false|{c.id}"
    if rng.uniform(stream, hour_ms, 0) >= model.false_moves_per_day / 24:
        return None
    size = _move_size(model, c, rng.uniform(stream, hour_ms, 1))
    sign = 1.0 if rng.uniform(stream, hour_ms, 2) < 0.5 else -1.0
    start = _slot_ms(hour_ms, rng.uniform(stream, hour_ms, 3))
    end = start + _move_duration(model, rng.uniform(stream, hour_ms, 4))
    return Effect(start, end, sign * size, 0.0, "linear", price_only=True)


def events_of_hour(
    u: Universe,
    rng: Rng,
    hour_ms: int,
    model: NewsModel,
    from_ms: int,
    until_ms: int | None = None,
) -> Hour:
    """News and effects whose first item or fake move starts in the hour at ``hour_ms``.

    Only first items and fake moves in ``(from_ms, until_ms]`` belong to this model;
    a follow-up belongs to its rumor and may come later than ``until_ms``. A leak that
    would not start after ``from_ms`` does not happen: the item then has its whole
    effect at once.
    """
    news: list[NewsEvent] = []
    effects: list[tuple[str, Effect]] = []

    def belongs(t_ms: int) -> bool:
        return from_ms < t_ms and (until_ms is None or t_ms <= until_ms)

    def first_item(
        subject: str, kind: str, strength: tuple[float, float]
    ) -> tuple[Template, float, int]:
        """Template, signed strength without a class factor, and moment."""
        stream = f"n{model.version}|{subject}"
        tpl = _choose(_pool(model.templates, kind), rng.uniform(stream, hour_ms, 1))
        size = _between(strength, rng.uniform(stream, hour_ms, 2))
        t_ms = _slot_ms(hour_ms, rng.uniform(stream, hour_ms, 3))
        return tpl, _SIGN[tpl.direction] * size, t_ms

    strengths = {
        "fundamental": model.fundamental_strength,
        "major": model.major_strength,
        "long_term": model.long_term_strength,
        "rumor": model.rumor_strength,
    }

    def company_news(c: Company) -> None:
        if rng.uniform(f"n{model.version}|{c.id}", hour_ms, 0) >= model.company_news_per_day / 24:
            return
        kind = _kind(model, rng.uniform(f"n{model.version}-kind|{c.id}", hour_ms, 0))
        tpl, signed, t_ms = first_item(c.id, kind, strengths[kind])
        if not belongs(t_ms):
            return
        amount = signed * model.factor(c)
        if kind == "rumor":
            rumor = _company_event(c, t_ms, tpl, model.rumor_jump * amount)
            for event in (rumor, _follow_up(model, rng, hour_ms, c, rumor, amount)):
                news.append(event)
                sd = model.rumor_after_sd * abs(event.effect)
                effects.append((c.id, _after(model, event.time_ms, 0.0, sd)))
            return
        jump = amount
        leak = _leak(model, rng, hour_ms, c, t_ms, _SIGN[tpl.direction], from_ms)
        if leak is not None:
            effects.append((c.id, leak))
            jump -= leak.mean
        news.append(_company_event(c, t_ms, tpl, jump))
        effects.append((c.id, _after_news(model, t_ms, amount)))
        if kind == "long_term":
            mean, sd = model.long_term_mean * amount, model.long_term_sd * abs(amount)
            effects.append((c.id, Effect(t_ms, t_ms + model.long_term_ms, mean, sd, "linear")))

    for c in u.companies:
        company_news(c)
        fake = _fake_move(model, rng, hour_ms, c)
        if fake is not None and belongs(fake.start_ms):
            effects.append((c.id, fake))

    for sector in u.sectors:
        stream = f"n{model.version}|{sector.id}"
        if rng.uniform(stream, hour_ms, 0) >= model.sector_news_per_day / 24:
            continue
        tpl, signed, t_ms = first_item(sector.id, "sector", model.sector_strength)
        if not belongs(t_ms):
            continue
        news.append(
            NewsEvent(
                id=f"{t_ms}-{sector.id}-{tpl.id}",
                time_ms=t_ms,
                kind="sector",
                template_id=tpl.id,
                company_id=None,
                sector_id=sector.id,
                params={"sector": sector.id},
                effect=signed,  # each member multiplies it by its own class factor
            )
        )
        for c in u.members(sector.id):
            effects.append((c.id, _after_news(model, t_ms, signed * model.factor(c))))

    news.sort(key=lambda e: (e.time_ms, e.id))
    return Hour(news=tuple(news), effects=tuple(effects))


def earnings_effects(model: NewsModel, c: Company, rng: Rng, week_index: int) -> list[Effect]:
    """Movement after an earnings report; the jump itself belongs to the simulator."""
    amount = model.earnings_share * earnings_surprise(c, rng, week_index) * model.factor(c)
    return [_after_news(model, earnings_time(c, week_index), amount)]
