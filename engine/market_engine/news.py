"""News templates and deterministic per-hour event generation."""

import json
import math
from dataclasses import dataclass
from functools import lru_cache
from importlib import resources

from market_engine.rng import Rng
from market_engine.universe import Universe

HOUR_MS = 3_600_000
GRID_MS = 10_000
SLOTS_PER_HOUR = HOUR_MS // GRID_MS  # 360
COMPANY_RATE_PER_DAY = 0.5
SECTOR_RATE_PER_DAY = 0.2
FUNDAMENTAL_SHARE = 0.4


@dataclass(frozen=True)
class Template:
    id: str
    kind: str  # "fundamental" | "rumor" | "sector"
    direction: str  # "up" | "down"
    strength: tuple[float, float]
    text_tr: str


@dataclass(frozen=True)
class NewsEvent:
    id: str
    time_ms: int
    kind: str
    template_id: str
    company_id: str | None
    sector_id: str | None
    params: dict[str, str]
    effect: float  # signed log change; internal, never published
    follow_up_of: str | None = None  # id of the rumor that this item settles


@lru_cache(maxsize=1)
def load_templates() -> tuple[Template, ...]:
    raw = (resources.files("market_engine") / "news_templates.json").read_text(encoding="utf-8")
    return tuple(
        Template(
            id=t["id"],
            kind=t["kind"],
            direction=t["direction"],
            strength=(float(t["strength"][0]), float(t["strength"][1])),
            text_tr=t["text_tr"],
        )
        for t in json.loads(raw)
    )


@lru_cache(maxsize=1)
def _by_kind() -> dict[str, tuple[Template, ...]]:
    templates = load_templates()
    return {
        kind: tuple(t for t in templates if t.kind == kind)
        for kind in ("fundamental", "rumor", "sector")
    }


def _sign(direction: str) -> float:
    return 1.0 if direction == "up" else -1.0


def news_for_hour(
    universe: Universe, rng: Rng, hour_start_ms: int, signal_accuracy: float
) -> list[NewsEvent]:
    h = hour_start_ms
    by_kind = _by_kind()
    events: list[NewsEvent] = []

    def pick(kind: str, stream: str) -> tuple[Template, float, int]:
        pool = by_kind[kind]
        tpl = pool[min(int(rng.uniform(stream, h, 1) * len(pool)), len(pool) - 1)]
        lo, hi = tpl.strength
        strength = lo + rng.uniform(stream, h, 2) * (hi - lo)
        slot = min(math.floor(rng.uniform(stream, h, 3) * SLOTS_PER_HOUR), SLOTS_PER_HOUR - 1)
        return tpl, strength, h + slot * GRID_MS

    for company in universe.companies:
        stream = f"news|{company.id}"
        if rng.uniform(stream, h) >= COMPANY_RATE_PER_DAY / 24:
            continue
        kind = (
            "fundamental"
            if rng.uniform(f"news-kind|{company.id}", h) < FUNDAMENTAL_SHARE
            else "rumor"
        )
        tpl, strength, t = pick(kind, stream)
        sign = _sign(tpl.direction)
        if kind == "rumor" and rng.uniform(f"truth|{company.id}", h) >= signal_accuracy:
            sign = -sign
        events.append(
            NewsEvent(
                id=f"{t}-{company.id}-{tpl.id}",
                time_ms=t,
                kind=kind,
                template_id=tpl.id,
                company_id=company.id,
                sector_id=None,
                params={"company": company.id},
                effect=sign * strength,
            )
        )

    for sector in universe.sectors:
        stream = f"sector-news|{sector.id}"
        if rng.uniform(stream, h) >= SECTOR_RATE_PER_DAY / 24:
            continue
        tpl, strength, t = pick("sector", stream)
        events.append(
            NewsEvent(
                id=f"{t}-{sector.id}-{tpl.id}",
                time_ms=t,
                kind="sector",
                template_id=tpl.id,
                company_id=None,
                sector_id=sector.id,
                params={"sector": sector.id},
                effect=_sign(tpl.direction) * strength,
            )
        )

    events.sort(key=lambda e: (e.time_ms, e.id))
    return events
