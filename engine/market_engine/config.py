"""Loader for the repo-level config/game.json."""

import base64
import binascii
import json
from dataclasses import dataclass, fields
from pathlib import Path

DEFAULT_PATH = Path(__file__).resolve().parents[2] / "config" / "game.json"


@dataclass(frozen=True)
class GameConfig:
    game_name: str
    currency: str
    starting_cash: int
    commission_rate: float  # fraction of the trade amount, in [0, 1)
    tick_seconds: int
    window_hours: int
    signal_accuracy: float
    concentration_warn_share: float  # portfolio share in (0, 1] that triggers a warning
    market_day_start_utc_hour: int  # 0-23; 21 == 00:00 Istanbul (UTC+3, no DST)
    data_base_url: str
    data_public_key: str  # base64 of the 32-byte Ed25519 public key
    privacy_controller: str  # the three privacy keys: not used by the engine, "" until chosen
    privacy_contact: str
    privacy_date: str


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
    types = {f.name: f.type for f in fields(GameConfig)}
    unknown = sorted(set(data) - set(types))
    if unknown:
        raise ValueError(f"unknown config key(s): {', '.join(unknown)}")
    missing = [k for k in types if k not in data]
    if missing:
        raise ValueError(f"missing config key(s): {', '.join(missing)}")
    for key, expected in types.items():
        if not _valid(data[key], expected):
            raise ValueError(f"config key {key} must be {expected.__name__}")
        if expected is float:
            data[key] = float(data[key])
    _check_values(data)
    return GameConfig(**data)


def _check_values(data: dict) -> None:
    rate = data.get("commission_rate")
    if isinstance(rate, float) and not 0 <= rate < 1:
        raise ValueError("config key commission_rate must be at least 0 and below 1")
    share = data.get("concentration_warn_share")
    if isinstance(share, float) and not 0 < share <= 1:
        raise ValueError("config key concentration_warn_share must be above 0 and at most 1")
    url = data.get("data_base_url")
    if isinstance(url, str) and not (url.startswith("https://") and url.endswith("/")):
        raise ValueError("config key data_base_url must start with https:// and end with /")
    hour = data.get("market_day_start_utc_hour")
    if isinstance(hour, int) and not isinstance(hour, bool) and not 0 <= hour <= 23:
        raise ValueError("config key market_day_start_utc_hour must be 0-23")
    key = data.get("data_public_key")
    if isinstance(key, str):
        try:
            ok = len(base64.b64decode(key, validate=True)) == 32
        except (binascii.Error, ValueError):
            ok = False
        if not ok:
            raise ValueError("config key data_public_key must be base64 of 32 bytes")
