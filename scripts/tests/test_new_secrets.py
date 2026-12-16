import base64
import json
import re
import shutil
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import new_secrets
from market_engine import signing

REAL_ROOT = Path(__file__).resolve().parents[2]
NAMES = ["MARKET_SEED", "STATE_KEY", "SIGNING_KEY"]


class FakeRunner:
    def __init__(self, auth_ok=True, fail_on=None):
        self.calls = []  # (argv, input)
        self.auth_ok = auth_ok
        self.fail_on = fail_on

    def __call__(self, argv, input=None):
        self.calls.append((list(argv), input))
        if argv[:3] == ["gh", "auth", "status"]:
            return 0 if self.auth_ok else 1
        if self.fail_on and argv[:3] == ["gh", "secret", "set"] and argv[3] == self.fail_on:
            return 1
        return 0

    def sets(self):
        return {a[3]: i for a, i in self.calls if a[:3] == ["gh", "secret", "set"]}


def make_root(tmp_path, key=None):
    (tmp_path / "config").mkdir()
    shutil.copy(REAL_ROOT / "config" / "game.json", tmp_path / "config" / "game.json")
    if key:
        p = tmp_path / "config" / "game.json"
        p.write_text(p.read_text().replace(
            "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=", key), encoding="utf-8")
    for rel in (new_secrets.sync_config.DART_REL, new_secrets.sync_config.STRINGS_REL,
                new_secrets.sync_config.PLIST_REL):
        dst = tmp_path / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(REAL_ROOT / rel, dst)
    return tmp_path


def run(tmp_path, runner, *args):
    return new_secrets.main(list(args), runner=runner, root=tmp_path)


def pubkey(root):
    return json.loads((root / "config" / "game.json").read_text())["data_public_key"]


def test_success_sets_three_via_stdin_then_writes_config(tmp_path, capsys):
    root = make_root(tmp_path)
    r = FakeRunner()
    assert run(root, r) == 0
    sets = r.sets()
    assert list(sets) == NAMES
    seed, state, sign = (sets[n] for n in NAMES)
    assert len(bytes.fromhex(seed)) == 32
    assert len(base64.b64decode(state, validate=True)) == 32
    pub = signing.public_key_text(signing.key_from_text(sign))
    assert pubkey(root) == pub
    signing.parse_public_key(pub)
    for argv, _ in r.calls:
        assert "--env" in argv or argv[:3] == ["gh", "auth", "status"]
        assert not any(v in " ".join(argv) for v in sets.values())
    assert ["--env", "github-pages"] == r.calls[1][0][4:6]
    assert "erenbag/stock-market-game" in r.calls[1][0]
    out = capsys.readouterr().out
    for v in sets.values():
        assert v in out
    assert "bir daha" in out
    assert pub in (root / new_secrets.sync_config.DART_REL).read_text()


def test_values_never_in_child_env(tmp_path, monkeypatch):
    captured = {}

    def fake_run(argv, **kw):
        captured["env"] = kw.get("env")
        captured["input"] = kw.get("input")

        class P:
            returncode = 0
        return P()

    monkeypatch.setattr(new_secrets.subprocess, "run", fake_run)
    new_secrets.default_runner(["gh", "x"], input="secretvalue")
    assert captured["env"] is None
    assert captured["input"] == "secretvalue"


def test_partial_failure_exit_3_config_untouched(tmp_path, capsys):
    root = make_root(tmp_path)
    before = (root / "config" / "game.json").read_bytes()
    r = FakeRunner(fail_on="STATE_KEY")
    assert run(root, r) == 3
    assert (root / "config" / "game.json").read_bytes() == before
    captured = capsys.readouterr()
    assert "MARKET_SEED" in captured.err
    for v in r.sets().values():
        assert v not in captured.out + captured.err
    assert "SIGNING_KEY" not in r.sets()


def test_unauthenticated_exit_2(tmp_path):
    root = make_root(tmp_path)
    r = FakeRunner(auth_ok=False)
    assert run(root, r) == 2
    assert r.sets() == {}


def test_existing_real_key_needs_force(tmp_path):
    key = signing.public_key_text(signing.key_from_text(base64.b64encode(bytes(range(32))).decode()))
    root = make_root(tmp_path, key=key)
    r = FakeRunner()
    assert run(root, r) == 2
    assert r.sets() == {}
    assert pubkey(root) == key
    assert run(root, FakeRunner(), "--force") == 0
    assert pubkey(root) != key


def test_dry_run_writes_and_calls_nothing(tmp_path, capsys):
    root = make_root(tmp_path)
    before = (root / "config" / "game.json").read_bytes()
    r = FakeRunner()
    assert run(root, r, "--dry-run") == 0
    assert r.calls == []
    assert (root / "config" / "game.json").read_bytes() == before
    out = capsys.readouterr().out
    pub = re.search(r"[A-Za-z0-9+/]{43}=", out)
    assert pub
    signing.parse_public_key(pub.group(0))
    assert not re.search(r"[0-9a-f]{64}", out)


def test_repo_option(tmp_path):
    root = make_root(tmp_path)
    r = FakeRunner()
    assert run(root, r, "--repo", "me/other") == 0
    assert all("me/other" in a for a, _ in r.calls if a[:3] == ["gh", "secret", "set"])


@pytest.mark.parametrize("n", range(3))
def test_values_differ_between_runs(tmp_path, n):
    a, b = new_secrets.generate(), new_secrets.generate()
    assert a != b
