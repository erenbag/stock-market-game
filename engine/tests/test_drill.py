"""Restore drill: an old state must regenerate the live tick windows byte for byte."""

import argparse
import base64
import gzip
import hashlib
import json
import shutil
from datetime import datetime, timedelta

import pytest
from test_fetch import ENV, KEY, LAUNCH_ISO, SEED, run

from market_engine import news_v2
from market_engine.cli import _key, main
from market_engine.state import (
    key_from_text,
    load_state,
    save_state,
    state_from_bytes,
    state_to_bytes,
)

DRILL_ENV = {"MARKET_SEED": SEED, "STATE_KEY": KEY}  # no SIGNING_KEY: the drill never signs
LAUNCH = datetime.fromisoformat(LAUNCH_ISO)
ADVANCES = 4
NEWEST_OLD = ADVANCES - 1  # regenerates only the last live window: fast


@pytest.fixture(scope="module", autouse=True)
def _old_model():
    """These tests pin the old news model, whatever schedule the code goes live with."""
    with pytest.MonkeyPatch.context() as m:
        m.setattr(news_v2, "LIVE_SCHEDULE", ())
        yield


@pytest.fixture(scope="module")
def market(tmp_path_factory):
    """genesis + 4 advances (6 h apart); a copy of the state after every run."""
    base = tmp_path_factory.mktemp("drill")
    assert run(base, "genesis") == 0
    states = [base / "state-0.bin"]
    shutil.copy(base / "state.bin", states[0])
    for k in range(1, ADVANCES + 1):
        now = (LAUNCH + timedelta(hours=6 * k)).isoformat()
        assert run(base, "advance", "--now", now) == 0
        states.append(base / f"state-{k}.bin")
        shutil.copy(base / "state.bin", states[k])
    return base / "out", states


@pytest.fixture
def site(market, tmp_path):
    dst = tmp_path / "site"
    shutil.copytree(market[0], dst)
    return dst


def drill(state, site, env=DRILL_ENV) -> int:
    return main(["drill", "--state", str(state), "--site", str(site)], env=env)


def snapshot(*roots) -> dict[str, str]:
    out = {}
    for root in roots:
        paths = [root] if root.is_file() else sorted(p for p in root.rglob("*") if p.is_file())
        for p in paths:
            out[str(p)] = hashlib.sha256(p.read_bytes()).hexdigest()
    return out


def live_windows(site) -> list[int]:
    manifest = json.loads((site / "manifest.json").read_text(encoding="utf-8"))
    return [w["start_ms"] for w in manifest["windows"]]


def test_drill_from_the_first_state_matches_the_live_site(market, site, capsys):
    assert set(DRILL_ENV) == set(ENV) - {"SIGNING_KEY"}  # the drill never signs
    states = market[1]
    assert drill(states[0], site) == 0
    out = capsys.readouterr().out
    assert "identical" in out
    compared = int(out.split("compared=")[1].split()[0])
    assert compared == 4  # state at launch + 12 h; live windows start up to launch + 30 h


@pytest.mark.slow
@pytest.mark.parametrize("k", range(1, ADVANCES))
def test_drill_from_every_older_state_passes(market, site, k):
    assert drill(market[1][k], site) == 0


def test_drill_writes_nothing(market, site, tmp_path):
    state = tmp_path / "old.bin"
    shutil.copy(market[1][NEWEST_OLD], state)
    before = snapshot(site, state)
    listing = sorted(p.name for p in tmp_path.iterdir())
    assert drill(state, site) == 0
    assert snapshot(site, state) == before
    assert sorted(p.name for p in tmp_path.iterdir()) == listing


def test_changed_live_tick_exits_5(market, site, capsys):
    starts = live_windows(site)
    target = starts[-1]  # regenerated from every state but the newest
    path = site / "ticks" / f"{target}.json.gz"
    doc = json.loads(gzip.decompress(path.read_bytes()))
    first = doc["companies"][0]
    doc["prices"][first][5] += 1
    path.write_bytes(gzip.compress(json.dumps(doc).encode()))
    assert drill(market[1][NEWEST_OLD], site) == 5
    assert str(target) in capsys.readouterr().err


def test_missing_live_tick_exits_5(market, site):
    (site / "ticks" / f"{live_windows(site)[-1]}.json.gz").unlink()
    assert drill(market[1][NEWEST_OLD], site) == 5


def test_no_common_window_exits_5(market, site, capsys):
    assert drill(market[1][ADVANCES], site) == 5  # the newest state is ahead of every window
    assert "no common tick window" in capsys.readouterr().err


def test_wrong_seed_exits_3(market, site):
    assert drill(market[1][0], site, {**DRILL_ENV, "MARKET_SEED": "test-seed-other-000"}) == 3


def test_wrong_state_key_exits_3(market, site):
    other = base64.b64encode(b"\x02" * 32).decode()
    assert drill(market[1][0], site, {**DRILL_ENV, "STATE_KEY": other}) == 3


def test_missing_state_file_exits_3(site, tmp_path):
    assert drill(tmp_path / "missing.bin", site) == 3


def test_unreadable_site_exits_3(market, tmp_path):
    (tmp_path / "empty").mkdir()
    assert drill(market[1][0], tmp_path / "empty") == 3


def test_missing_secrets_exit_2(market, site):
    assert drill(market[1][0], site, {"MARKET_SEED": SEED}) == 2
    assert drill(market[1][0], site, {"STATE_KEY": KEY}) == 2


def test_malformed_live_window_exits_3(market, site):
    (site / "manifest.json").write_text('{"windows": [{"start_ms": "0"}]}', encoding="utf-8")
    assert drill(market[1][NEWEST_OLD], site) == 3


# --- HEAD state check -----------------------------------------------------------------


def drill_head(state, head, site, env=DRILL_ENV) -> int:
    argv = ["drill", "--state", str(state), "--head-state", str(head), "--site", str(site)]
    return main(argv, env=env)


def test_old_state_regenerates_the_head_state(market, site, capsys):
    states = market[1]
    assert drill_head(states[0], states[ADVANCES], site) == 0
    assert "head state identical" in capsys.readouterr().out


def test_head_state_check_from_the_newest_old_state(market, site):
    assert drill_head(market[1][NEWEST_OLD], market[1][ADVANCES], site) == 0


def test_changed_head_state_exits_5(market, site, tmp_path, capsys):
    key = key_from_text(KEY)
    saved = load_state(market[1][ADVANCES], key)
    doc = json.loads(state_to_bytes(saved.state, saved.seed_fingerprint, ()))
    first = min(doc["companies"])
    doc["companies"][first]["log_price"] += 1e-9
    changed = state_from_bytes(json.dumps(doc).encode())
    head = tmp_path / "head.bin"
    save_state(head, changed.state, key, changed.seed_fingerprint, ())
    assert drill_head(market[1][NEWEST_OLD], head, site) == 5
    assert "head state" in capsys.readouterr().err.lower()


def test_head_older_than_old_state_exits_3(market, site):
    assert drill_head(market[1][NEWEST_OLD], market[1][1], site) == 3


def test_head_with_another_seed_exits_3(market, site, tmp_path):
    key = key_from_text(KEY)
    saved = load_state(market[1][ADVANCES], key)
    head = tmp_path / "head.bin"
    save_state(head, saved.state, key, "0" * len(saved.seed_fingerprint), ())
    assert drill_head(market[1][NEWEST_OLD], head, site) == 3


def test_missing_head_state_exits_3(market, site, tmp_path):
    assert drill_head(market[1][NEWEST_OLD], tmp_path / "nope.bin", site) == 3


def test_plain_state_warning_does_not_claim_a_write(capsys):
    args = argparse.Namespace(dev=True, no_encrypt=True)
    assert _key({}, args, writes=False) is None
    err = capsys.readouterr().err
    assert "read" in err and "written" not in err
    assert _key({}, args) is None
    assert "written" in capsys.readouterr().err
