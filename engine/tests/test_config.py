import dataclasses
import json
from pathlib import Path

import pytest

from market_engine.config import load_config

VALID = {
    "game_name": "borsa-oyunu",
    "currency": "TRY",
    "starting_cash": 100000,
    "commission_rate": 0.001,
    "tick_seconds": 10,
    "window_hours": 12,
    "signal_accuracy": 0.7,
}


def _write(tmp_path: Path, data: dict) -> Path:
    p = tmp_path / "game.json"
    p.write_text(json.dumps(data), encoding="utf-8")
    return p


def test_load_config_reads_repo_defaults():
    cfg = load_config()
    assert cfg.game_name == "borsa-oyunu"
    assert cfg.currency == "TRY"
    assert cfg.starting_cash == 100000
    assert cfg.commission_rate == 0.001
    assert cfg.tick_seconds == 10
    assert cfg.window_hours == 12
    assert cfg.signal_accuracy == 0.7


def test_load_config_rejects_missing_key(tmp_path):
    with pytest.raises(ValueError, match="starting_cash"):
        load_config(_write(tmp_path, {"game_name": "x"}))


def test_load_config_rejects_wrong_type(tmp_path):
    with pytest.raises(ValueError, match="starting_cash"):
        load_config(_write(tmp_path, {**VALID, "starting_cash": "100000"}))


def test_load_config_rejects_bool_as_int(tmp_path):
    with pytest.raises(ValueError, match="tick_seconds"):
        load_config(_write(tmp_path, {**VALID, "tick_seconds": True}))


def test_load_config_ignores_comment_keys(tmp_path):
    cfg = load_config(_write(tmp_path, {**VALID, "_comment": "x"}))
    assert cfg.starting_cash == 100000


def test_load_config_rejects_unknown_key(tmp_path):
    with pytest.raises(ValueError, match="foo"):
        load_config(_write(tmp_path, {**VALID, "foo": 1}))


def test_config_is_frozen():
    cfg = load_config()
    with pytest.raises(dataclasses.FrozenInstanceError):
        cfg.starting_cash = 1


def test_load_config_rejects_non_object(tmp_path):
    path = tmp_path / "game.json"
    path.write_text("[1, 2]", encoding="utf-8")
    with pytest.raises(ValueError, match="object"):
        load_config(path)
