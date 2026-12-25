import dataclasses
import json
from pathlib import Path

import pytest

from market_engine import config as config_module
from market_engine import signing
from market_engine.config import load_config

PLACEHOLDER_KEY = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="

VALID = {
    "game_name": "borsa-oyunu",
    "currency": "TRY",
    "starting_cash": 100000,
    "commission_rate": 0.001,
    "tick_seconds": 10,
    "window_hours": 12,
    "signal_accuracy": 0.7,
    "concentration_warn_share": 0.5,
    "market_day_start_utc_hour": 21,
    "data_base_url": "https://erenbag.github.io/stock-market-game/",
    "data_public_key": PLACEHOLDER_KEY,
    "privacy_controller": "",
    "privacy_contact": "",
    "privacy_date": "",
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
    assert cfg.concentration_warn_share == 0.5
    assert cfg.market_day_start_utc_hour == 21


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


def test_load_config_reads_publishing_keys():
    cfg = load_config()
    assert cfg.data_base_url == "https://erenbag.github.io/stock-market-game/"
    assert cfg.data_public_key != PLACEHOLDER_KEY
    signing.parse_public_key(cfg.data_public_key)


def test_types_derive_from_dataclass(monkeypatch):
    @dataclasses.dataclass(frozen=True)
    class Extended:
        game_name: str
        extra_flag: int

    monkeypatch.setattr(config_module, "GameConfig", Extended)
    p = {"game_name": "x", "extra_flag": 3}
    import tempfile

    with tempfile.TemporaryDirectory() as d:
        cfg = load_config(_write(Path(d), p))
    assert cfg.extra_flag == 3
    with tempfile.TemporaryDirectory() as d, pytest.raises(ValueError, match="extra_flag"):
        load_config(_write(Path(d), {"game_name": "x", "extra_flag": "no"}))


def test_int_for_float_field_is_coerced(tmp_path):
    cfg = load_config(_write(tmp_path, {**VALID, "commission_rate": 0}))
    assert cfg.commission_rate == 0.0
    assert type(cfg.commission_rate) is float


@pytest.mark.parametrize(
    "url",
    ["http://erenbag.github.io/x/", "https://erenbag.github.io/x", "erenbag.github.io/"],
)
def test_data_base_url_must_be_https_with_trailing_slash(tmp_path, url):
    with pytest.raises(ValueError, match="data_base_url"):
        load_config(_write(tmp_path, {**VALID, "data_base_url": url}))


@pytest.mark.parametrize(
    "key",
    [
        "not base64!!",
        "AAAA",  # decodes, but not 32 bytes
        "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",  # 42 bytes
        "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",  # bad padding
        "",
    ],
)
def test_data_public_key_must_be_32_bytes_base64(tmp_path, key):
    with pytest.raises(ValueError, match="data_public_key"):
        load_config(_write(tmp_path, {**VALID, "data_public_key": key}))


@pytest.mark.parametrize("bad", [-1, 24, 100, 21.0, "21", True, None])
def test_load_config_rejects_bad_market_day_start_hour(tmp_path, bad):
    with pytest.raises(ValueError, match="market_day_start_utc_hour"):
        load_config(_write(tmp_path, {**VALID, "market_day_start_utc_hour": bad}))


@pytest.mark.parametrize("ok", [0, 21, 23])
def test_load_config_accepts_market_day_start_hour_bounds(tmp_path, ok):
    cfg = load_config(_write(tmp_path, {**VALID, "market_day_start_utc_hour": ok}))
    assert cfg.market_day_start_utc_hour == ok


@pytest.mark.parametrize(
    ("bad", "reason"),
    [
        (0, "must be above 0 and at most 1"),
        (-0.1, "must be above 0 and at most 1"),
        (1.01, "must be above 0 and at most 1"),
        (float("nan"), "must be above 0 and at most 1"),
        (True, "must be float"),
        ("0.5", "must be float"),
        (None, "must be float"),
    ],
)
def test_load_config_rejects_bad_concentration_warn_share(tmp_path, bad, reason):
    with pytest.raises(ValueError, match=f"concentration_warn_share {reason}"):
        load_config(_write(tmp_path, {**VALID, "concentration_warn_share": bad}))


@pytest.mark.parametrize("bad", [-0.001, -1, 1, 1.5, float("nan"), float("inf")])
def test_load_config_rejects_commission_rate_out_of_range(tmp_path, bad):
    with pytest.raises(ValueError, match="commission_rate must be at least 0 and below 1"):
        load_config(_write(tmp_path, {**VALID, "commission_rate": bad}))


@pytest.mark.parametrize("ok", [0, 0.001, 0.999999])
def test_load_config_accepts_commission_rate_bounds(tmp_path, ok):
    cfg = load_config(_write(tmp_path, {**VALID, "commission_rate": ok}))
    assert cfg.commission_rate == ok


@pytest.mark.parametrize("ok", [0.0001, 1])
def test_load_config_accepts_concentration_warn_share_bounds(tmp_path, ok):
    cfg = load_config(_write(tmp_path, {**VALID, "concentration_warn_share": ok}))
    assert cfg.concentration_warn_share == ok


def test_privacy_lines_are_not_checked_by_the_engine(tmp_path):
    # sync_config checks them; a mistake there must not stop the market
    values = {"privacy_controller": " ", "privacy_contact": "x", "privacy_date": "y"}
    cfg = load_config(_write(tmp_path, {**VALID, **values}))
    assert (cfg.privacy_controller, cfg.privacy_contact, cfg.privacy_date) == (" ", "x", "y")
