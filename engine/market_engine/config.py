"""Loader for the repo-level config/game.json."""

import json
from dataclasses import dataclass
from pathlib import Path

DEFAULT_PATH = Path(__file__).resolve().parents[2] / "config" / "game.json"


@dataclass(frozen=True)
class GameConfig:
    game_name: str
    currency: str
    starting_cash: int
    commission_rate: float
    tick_seconds: int
    window_hours: int
    signal_accuracy: float


_TYPES: dict[str, type] = {
    "game_name": str,
    "currency": str,
    "starting_cash": int,
    "commission_rate": float,
    "tick_seconds": int,
    "window_hours": int,
    "signal_accuracy": float,
}


def _valid(value: object, expected: type) -> bool:
    if isinstance(value, bool):
        return False
    if expected is float:
        return isinstance(value, int | float)
    return isinstance(value, expected)


def load_config(path: Path | None = None) -> GameConfig:
    raw = json.loads((path or DEFAULT_PATH).read_text(encoding="utf-8"))
    if not isinstance(raw, dict):
        raise ValueError("config must be a JSON object")  # noqa: TRY004
    data = {k: v for k, v in raw.items() if not k.startswith("_")}
    unknown = sorted(set(data) - set(_TYPES))
    if unknown:
        raise ValueError(f"unknown config key(s): {', '.join(unknown)}")
    missing = [k for k in _TYPES if k not in data]
    if missing:
        raise ValueError(f"missing config key(s): {', '.join(missing)}")
    for key, expected in _TYPES.items():
        if not _valid(data[key], expected):
            raise ValueError(f"config key {key} must be {expected.__name__}")
    return GameConfig(**data)
