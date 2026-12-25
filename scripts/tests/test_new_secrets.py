import base64
import json
import re
import shutil
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import new_secrets
from market_engine import signing

REAL_ROOT = Path(__file__).resolve().parents[2]
PLACEHOLDER = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="
NAMES = ["MARKET_SEED", "STATE_KEY", "SIGNING_KEY"]


class FakeRunner:
    def __init__(self, auth_ok=True, fail_on=None, env_ok=True):
        self.calls = []  # (argv, input)
        self.auth_ok = auth_ok
        self.env_ok = env_ok
        self.fail_on = fail_on

    def __call__(self, argv, input=None):
        self.calls.append((list(argv), input))
        if argv == ["gh", "api", "user"]:
            return 0 if self.auth_ok else 1
        if argv[:2] == ["gh", "api"] and "environments/github-pages" in argv[2]:
            return 0 if self.env_ok else 1
        if self.fail_on and argv[:3] == ["gh", "secret", "set"] and argv[3] == self.fail_on:
            return 1
        return 0

    def sets(self):
        return {a[3]: i for a, i in self.calls if a[:3] == ["gh", "secret", "set"]}


def make_root(tmp_path, key=None):
    (tmp_path / "config").mkdir()
    shutil.copy(REAL_ROOT / "config" / "game.json", tmp_path / "config" / "game.json")
    shutil.copy(REAL_ROOT / "config" / "levels.json", tmp_path / "config" / "levels.json")
    p = tmp_path / "config" / "game.json"
    p.write_text(
        re.sub(
            r'("data_public_key"\s*:\s*")[^"]*(")',
            lambda m: m.group(1) + (key or PLACEHOLDER) + m.group(2),
            p.read_text(encoding="utf-8"),
        ),
        encoding="utf-8",
    )
    for rel in (new_secrets.sync_config.DART_REL, new_secrets.sync_config.STRINGS_REL,
                new_secrets.sync_config.PLIST_REL, new_secrets.sync_config.PAGE_REL):
        dst = tmp_path / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(REAL_ROOT / rel, dst)
    return tmp_path


def assert_no_secret_on_disk(root, value):
    for f in root.rglob("*"):
        if f.is_file():
            assert value not in f.read_text(encoding="utf-8", errors="ignore")


def real_key():
    return signing.public_key_text(
        signing.key_from_text(base64.b64encode(bytes(range(32))).decode())
    )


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
        assert not any(v in " ".join(argv) for v in sets.values())
    set_call = next(a for a, _ in r.calls if a[:3] == ["gh", "secret", "set"])
    assert ["--env", "github-pages"] == set_call[4:6]
    assert "erenbag/stock-market-game" in set_call
    assert pubkey(root) == signing.public_key_text(signing.key_from_text(sign))
    out = capsys.readouterr().out
    for v in sets.values():
        assert v in out
    assert "bir daha" in out
    assert pub in (root / new_secrets.sync_config.DART_REL).read_text()
    for v in sets.values():
        assert out.count(v) == 1
        assert_no_secret_on_disk(root, v)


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


def test_real_key_plain_run_refused(tmp_path):
    root = make_root(tmp_path, key=real_key())
    r = FakeRunner()
    assert run(root, r) == 2
    assert r.sets() == {}
    assert pubkey(root) == real_key()


def test_real_key_force_without_reset_market_refused(tmp_path, capsys):
    root = make_root(tmp_path, key=real_key())
    r = FakeRunner()
    assert run(root, r, "--force") == 2
    assert r.sets() == {}
    err = capsys.readouterr().err
    assert "--signing-only" in err
    assert "piyasa" in err


def test_real_key_force_and_reset_market_runs_all(tmp_path):
    root = make_root(tmp_path, key=real_key())
    r = FakeRunner()
    assert run(root, r, "--force", "--reset-market") == 0
    assert list(r.sets()) == NAMES
    assert pubkey(root) != real_key()


def test_signing_only_over_real_key(tmp_path, capsys):
    root = make_root(tmp_path, key=real_key())
    r = FakeRunner()
    assert run(root, r, "--signing-only") == 0
    sets = r.sets()
    assert list(sets) == ["SIGNING_KEY"]
    assert pubkey(root) == signing.public_key_text(signing.key_from_text(sets["SIGNING_KEY"]))
    out = capsys.readouterr().out
    assert sets["SIGNING_KEY"] in out
    assert "MARKET_SEED" not in out
    assert "STATE_KEY" not in out


def test_signing_only_with_reset_market_is_usage_error(tmp_path):
    root = make_root(tmp_path)
    r = FakeRunner()
    assert run(root, r, "--signing-only", "--reset-market") == 2
    assert r.calls == []


def test_dry_run_writes_and_calls_nothing(tmp_path, capsys):
    root = make_root(tmp_path)
    before = (root / "config" / "game.json").read_bytes()
    r = FakeRunner()
    assert run(root, r, "--dry-run") == 0
    assert r.calls == []
    assert (root / "config" / "game.json").read_bytes() == before
    out = capsys.readouterr().out
    found = re.findall(r"[A-Za-z0-9+/]{43}=", out)
    assert len(found) == 1
    signing.parse_public_key(found[0])
    assert not re.search(r"[0-9a-f]{64}", out)


def test_dry_run_allowed_over_real_key(tmp_path):
    root = make_root(tmp_path, key=real_key())
    r = FakeRunner()
    assert run(root, r, "--dry-run") == 0
    assert r.calls == []
    assert pubkey(root) == real_key()


def test_missing_environment_exit_2(tmp_path, capsys):
    root = make_root(tmp_path)
    r = FakeRunner(env_ok=False)
    assert run(root, r) == 2
    assert r.sets() == {}
    assert "ortam yok" in capsys.readouterr().err


def test_config_write_failure_still_prints_values(tmp_path, capsys, monkeypatch):
    root = make_root(tmp_path)

    def boom(*a, **k):
        raise OSError("disk")

    monkeypatch.setattr(new_secrets, "_write_public_key", boom)
    r = FakeRunner()
    assert run(root, r) == 3
    captured = capsys.readouterr()
    for v in r.sets().values():
        assert captured.out.count(v) == 1
        assert v not in captured.err
    assert "secret" in captured.err.lower()
    assert "sync_config.py" in captured.err


def test_sync_failure_still_prints_values(tmp_path, capsys, monkeypatch):
    root = make_root(tmp_path)
    monkeypatch.setattr(new_secrets.sync_config, "main", lambda *a, **k: 1)
    r = FakeRunner()
    assert run(root, r) == 3
    captured = capsys.readouterr()
    for v in r.sets().values():
        assert captured.out.count(v) == 1
        assert v not in captured.err
    assert "sync_config.py" in captured.err
    assert pubkey(root) != PLACEHOLDER


def test_repo_option(tmp_path):
    root = make_root(tmp_path)
    r = FakeRunner()
    assert run(root, r, "--repo", "me/other") == 0
    assert all("me/other" in a for a, _ in r.calls if a[:3] == ["gh", "secret", "set"])


def test_values_differ_between_runs():
    assert new_secrets.generate() != new_secrets.generate()


def test_full_footer_has_no_pages_step_and_mentions_pr_genesis(tmp_path, capsys):
    root = make_root(tmp_path)
    assert run(root, FakeRunner()) == 0
    out = capsys.readouterr().out
    tail = out.split("Sonraki adimlar")[1]
    assert "Pages kaynagini" not in tail
    assert "PR" in tail
    assert "genesis" in tail
    assert "--public-key" not in tail


def test_normal_footer_points_to_go_live_section(tmp_path, capsys):
    root = make_root(tmp_path)
    assert run(root, FakeRunner()) == 0
    tail = capsys.readouterr().out.split("Sonraki adimlar")[1]
    assert "docs/runbook.md bolum 14" in tail


def test_signing_only_footer_warns_about_outage(tmp_path, capsys):
    root = make_root(tmp_path, key=real_key())
    assert run(root, FakeRunner(), "--signing-only") == 0
    tail = capsys.readouterr().out.split("Sonraki adimlar")[1]
    assert "publish" in tail
    assert "fetch --public-key" in tail
    assert "runbook" in tail
    assert "genesis" not in tail


def test_missing_environment_hint_is_main_only(tmp_path, capsys):
    root = make_root(tmp_path)
    assert run(root, FakeRunner(env_ok=False)) == 2
    err = capsys.readouterr().err
    assert "main-only" in err
    assert "olustur" not in err
