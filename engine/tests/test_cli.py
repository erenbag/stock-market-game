import base64
import gzip
import hashlib
import json
import subprocess
import sys
from pathlib import Path

import pytest

from market_engine import news_v2
from market_engine.cli import main
from market_engine.state import key_from_text, load_state

SEED = "test-seed-0123456789"
KEY = "AQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQE="  # throwaway test key (32 x 0x01)
OTHER_KEY = base64.b64encode(b"\x02" * 32).decode()
SIGN_KEY = base64.b64encode(bytes(range(32))).decode()  # throwaway TEST signing key
ENV = {"MARKET_SEED": SEED, "STATE_KEY": KEY, "SIGNING_KEY": SIGN_KEY}
HOUR = 3_600_000
DAY = 86_400_000
LAUNCH = 1_798_761_600_000  # 2027-01-01T00:00Z
LAUNCH_ISO = "2027-01-01T00:00:00Z"


def genesis(base: Path, env=ENV, *extra: str) -> int:
    return main(
        [
            "genesis",
            "--out", str(base / "out"),
            "--state", str(base / "state.bin"),
            "--launch", LAUNCH_ISO,
            "--history-days", "2",
            *extra,
        ],
        env=env,
    )


def advance(base: Path, now_iso: str, env=ENV, *extra: str) -> int:
    return main(
        [
            "advance",
            "--out", str(base / "out"),
            "--state", str(base / "state.bin"),
            "--now", now_iso,
            *extra,
        ],
        env=env,
    )


def snapshot(out: Path) -> dict[str, bytes]:
    return {p.relative_to(out).as_posix(): p.read_bytes() for p in out.rglob("*") if p.is_file()}


@pytest.fixture(scope="module", autouse=True)
def _old_model():
    """These tests pin the old news model, whatever schedule the code goes live with."""
    with pytest.MonkeyPatch.context() as m:
        m.setattr(news_v2, "LIVE_SCHEDULE", ())
        yield


@pytest.fixture(scope="module")
def gen_base(tmp_path_factory):
    base = tmp_path_factory.mktemp("cli")
    assert genesis(base) == 0
    return base


def test_genesis_saves_encrypted_state_at_window_end(gen_base):
    state = load_state(gen_base / "state.bin", key_from_text(KEY)).state
    assert state.t_ms == LAUNCH + 12 * HOUR


def test_cli_genesis_then_advance(tmp_path, gen_base):
    import shutil

    shutil.copytree(gen_base, tmp_path, dirs_exist_ok=True)
    before = snapshot(tmp_path / "out")
    assert advance(tmp_path, "2027-01-01T13:00:00Z") == 0
    after = snapshot(tmp_path / "out")
    # 13 h + 12 h = 25 h -> ceil to 30 h: three new windows
    new = {f"ticks/{LAUNCH + h * HOUR}.json.gz" for h in (12, 18, 24)}
    assert new <= after.keys()
    for name in (f"ticks/{LAUNCH}.json.gz", f"ticks/{LAUNCH + 6 * HOUR}.json.gz"):
        assert after[name] == before[name]
    manifest = json.loads(after["manifest.json"])
    assert manifest["generated_at_ms"] == LAUNCH + 13 * HOUR
    assert [w["start_ms"] for w in manifest["windows"]] == [
        LAUNCH + h * HOUR for h in (0, 6, 12, 18, 24)
    ]
    state = load_state(tmp_path / "state.bin", key_from_text(KEY)).state
    assert state.t_ms == LAUNCH + 30 * HOUR
    # window boundary is continuous: last 10 s of window 2 leads into window 3
    w1 = json.loads(gzip.decompress(after[f"ticks/{LAUNCH + 6 * HOUR}.json.gz"]))
    w2 = json.loads(gzip.decompress(after[f"ticks/{LAUNCH + 12 * HOUR}.json.gz"]))
    assert w1["start_ms"] + 2160 * 10_000 == w2["start_ms"]


def test_split_advance_equals_single_advance(tmp_path, gen_base):
    import shutil

    a, b = tmp_path / "a", tmp_path / "b"
    shutil.copytree(gen_base, a)
    shutil.copytree(gen_base, b)
    assert advance(a, "2027-01-01T13:00:00Z") == 0
    assert advance(a, "2027-01-01T19:00:00Z") == 0
    assert advance(b, "2027-01-01T19:00:00Z") == 0
    assert snapshot(a / "out") == snapshot(b / "out")


def test_cli_advance_twice_same_now_is_idempotent(tmp_path, gen_base):
    import shutil

    shutil.copytree(gen_base, tmp_path, dirs_exist_ok=True)
    assert advance(tmp_path, "2027-01-01T13:00:00Z") == 0
    first = snapshot(tmp_path / "out")
    assert advance(tmp_path, "2027-01-01T13:00:00Z") == 0
    assert snapshot(tmp_path / "out") == first


def test_manifest_drops_old_windows(tmp_path, gen_base):
    import shutil

    shutil.copytree(gen_base, tmp_path, dirs_exist_ok=True)
    assert advance(tmp_path, "2027-01-03T07:00:00Z") == 0
    manifest = json.loads((tmp_path / "out" / "manifest.json").read_text("utf-8"))
    now = LAUNCH + 2 * DAY + 7 * HOUR
    starts = [w["start_ms"] for w in manifest["windows"]]
    assert all(w["end_ms"] > now - 2 * DAY for w in manifest["windows"])
    assert starts[0] == LAUNCH + 6 * HOUR  # [0,6h) ended exactly 2 days + 1 h ago
    on_disk = sorted(int(p.name.split(".")[0]) for p in (tmp_path / "out" / "ticks").iterdir())
    assert on_disk == starts


def test_cli_missing_seed_exits_2(tmp_path, capsys):
    assert genesis(tmp_path, {"STATE_KEY": KEY, "SIGNING_KEY": SIGN_KEY}) == 2
    assert "MARKET_SEED" in capsys.readouterr().err
    empty_seed_env = {"MARKET_SEED": "", "STATE_KEY": KEY, "SIGNING_KEY": SIGN_KEY}
    assert genesis(tmp_path, empty_seed_env) == 2


def test_cli_missing_key_exits_2(tmp_path, capsys):
    assert genesis(tmp_path, {"MARKET_SEED": SEED}) == 2
    err = capsys.readouterr().err
    assert "STATE_KEY" in err


def test_cli_short_seed_or_bad_key_exits_2(tmp_path, capsys):
    short_seed_env = {"MARKET_SEED": "short", "STATE_KEY": KEY, "SIGNING_KEY": SIGN_KEY}
    assert genesis(tmp_path, short_seed_env) == 2
    assert "MARKET_SEED" in capsys.readouterr().err
    assert genesis(tmp_path, {"MARKET_SEED": SEED, "STATE_KEY": "not-base64!"}) == 2
    err = capsys.readouterr().err
    assert "STATE_KEY" in err and "not-base64" not in err


def test_cli_wrong_key_exits_3(tmp_path, gen_base, capsys):
    import shutil

    shutil.copytree(gen_base, tmp_path, dirs_exist_ok=True)
    env = {"MARKET_SEED": SEED, "STATE_KEY": OTHER_KEY, "SIGNING_KEY": SIGN_KEY}
    assert advance(tmp_path, "2027-01-01T13:00:00Z", env) == 3
    assert "state" in capsys.readouterr().err.lower()


def test_cli_corrupted_state_exits_3(tmp_path, gen_base):
    import shutil

    shutil.copytree(gen_base, tmp_path, dirs_exist_ok=True)
    (tmp_path / "state.bin").write_bytes(b"garbage")
    assert advance(tmp_path, "2027-01-01T13:00:00Z") == 3


def test_cli_missing_state_exits_3(tmp_path):
    assert advance(tmp_path, "2027-01-01T13:00:00Z") == 3


def test_no_encrypt_requires_dev(tmp_path):
    assert genesis(tmp_path, {"MARKET_SEED": SEED}, "--no-encrypt") == 2


def test_dev_no_encrypt_skips_key(tmp_path, capsys):
    assert genesis(tmp_path, {"MARKET_SEED": SEED}, "--dev", "--no-encrypt") == 0
    assert "warning" in capsys.readouterr().err.lower()
    assert load_state(tmp_path / "state.bin", None).state.t_ms == LAUNCH + 12 * HOUR


def test_launch_must_be_aligned(tmp_path):
    assert main(
        [
            "genesis", "--out", str(tmp_path / "o"), "--state", str(tmp_path / "s"),
            "--launch", "2027-01-01T03:00:00Z", "--history-days", "2",
        ],
        env=ENV,
    ) == 2


def test_genesis_refuses_existing_state(gen_base, tmp_path):
    import shutil

    shutil.copytree(gen_base, tmp_path, dirs_exist_ok=True)
    assert genesis(tmp_path) == 2


def test_bad_iso_time_exits_2(tmp_path):
    assert advance(tmp_path, "yesterday") == 2
    assert advance(tmp_path, "2027-01-01T13:00:00") == 2  # no timezone


def test_module_entry_point_missing_seed(tmp_path):
    env = {"PATH": "", "SYSTEMROOT": __import__("os").environ.get("SYSTEMROOT", "")}
    r = subprocess.run(
        [sys.executable, "-m", "market_engine", "advance", "--out", str(tmp_path / "out"),
         "--state", str(tmp_path / "s"), "--now", "2027-01-01T00:00:00Z"],
        env=env, capture_output=True, text=True, check=False,
    )
    assert r.returncode == 2
    assert "MARKET_SEED" in r.stderr


def test_state_inside_out_exits_2(tmp_path, capsys):
    out = tmp_path / "out"
    for cmd, time_arg in (("genesis", "--launch"), ("advance", "--now")):
        rc = main(
            [cmd, "--out", str(out), "--state", str(out / "sub" / "state.json"),
             time_arg, LAUNCH_ISO, "--dev", "--no-encrypt"],
            env={"MARKET_SEED": SEED},
        )
        assert rc == 2
        assert "--state" in capsys.readouterr().err
    assert not out.exists()


def test_forced_genesis_clears_foreign_windows(tmp_path, gen_base):
    import shutil

    shutil.copytree(gen_base, tmp_path, dirs_exist_ok=True)
    rc = main(
        [
            "genesis", "--out", str(tmp_path / "out"), "--state", str(tmp_path / "state.bin"),
            "--launch", "2027-01-02T00:00:00Z", "--history-days", "2", "--force",
        ],
        env=ENV,
    )
    assert rc == 0
    launch2 = LAUNCH + DAY
    manifest = json.loads((tmp_path / "out" / "manifest.json").read_text("utf-8"))
    assert [w["start_ms"] for w in manifest["windows"]] == [launch2, launch2 + 6 * HOUR]
    on_disk = sorted(p.name for p in (tmp_path / "out" / "ticks").iterdir())
    assert on_disk == [f"{launch2}.json.gz", f"{launch2 + 6 * HOUR}.json.gz"]


def test_report_lists_only_published_files(tmp_path, gen_base, capsys):
    import shutil

    shutil.copytree(gen_base, tmp_path, dirs_exist_ok=True)
    (tmp_path / "out" / "notes.tmp").write_text("x")
    (tmp_path / "out" / "ticks" / "README.txt").write_text("x")
    capsys.readouterr()
    assert advance(tmp_path, "2027-01-01T01:00:00Z") == 0
    listed = [line.split("\t")[0] for line in capsys.readouterr().out.splitlines()[:-1]]
    assert listed == sorted(
        [
            "manifest.json", "manifest.sig", "universe.json", "news.json", "corporate.json",
            "funds.json",
            "candles/1m.json.gz", "candles/1h.json.gz", "candles/1d.json.gz",
            *(f"ticks/{LAUNCH + h * HOUR}.json.gz" for h in (0, 6, 12)),
        ]
    )


def test_advance_refuses_output_behind_state(tmp_path, gen_base, capsys):
    # state was saved but the new output was lost (e.g. the deploy failed)
    import shutil

    shutil.copytree(gen_base, tmp_path, dirs_exist_ok=True)
    old_out = tmp_path / "old_out"
    shutil.copytree(tmp_path / "out", old_out)
    assert advance(tmp_path, "2027-01-01T13:00:00Z") == 0
    shutil.rmtree(tmp_path / "out")
    old_out.rename(tmp_path / "out")
    before = snapshot(tmp_path / "out")
    state_before = (tmp_path / "state.bin").read_bytes()
    capsys.readouterr()
    assert advance(tmp_path, "2027-01-01T19:00:00Z") == 3
    err = capsys.readouterr().err
    assert "behind" in err and "--out" in err
    assert snapshot(tmp_path / "out") == before
    assert (tmp_path / "state.bin").read_bytes() == state_before


def test_advance_accepts_output_ahead_of_state(tmp_path, gen_base):
    # output was published but the state was not saved: regenerate deterministically
    import shutil

    a, b = tmp_path / "a", tmp_path / "b"
    shutil.copytree(gen_base, a)
    shutil.copytree(gen_base, b)
    old_state = (a / "state.bin").read_bytes()
    assert advance(a, "2027-01-01T13:00:00Z") == 0
    (a / "state.bin").write_bytes(old_state)
    assert advance(a, "2027-01-01T19:00:00Z") == 0
    assert advance(b, "2027-01-01T19:00:00Z") == 0
    assert snapshot(a / "out") == snapshot(b / "out")
    assert load_state(a / "state.bin", key_from_text(KEY)).state.t_ms == LAUNCH + 36 * HOUR


def test_advance_with_other_seed_exits_3(tmp_path, gen_base, capsys):
    import shutil

    shutil.copytree(gen_base, tmp_path, dirs_exist_ok=True)
    before = snapshot(tmp_path / "out")
    other = "another-throwaway-seed-42"
    capsys.readouterr()
    env = {"MARKET_SEED": other, "STATE_KEY": KEY, "SIGNING_KEY": SIGN_KEY}
    assert advance(tmp_path, "2027-01-01T13:00:00Z", env) == 3
    err = capsys.readouterr().err
    assert "MARKET_SEED" in err
    assert other not in err and SEED not in err
    assert snapshot(tmp_path / "out") == before


def test_seed_trailing_newline_is_the_same_seed(tmp_path, gen_base):
    import shutil

    a, b = tmp_path / "a", tmp_path / "b"
    shutil.copytree(gen_base, a)
    shutil.copytree(gen_base, b)
    env = {"MARKET_SEED": SEED + "\n", "STATE_KEY": KEY, "SIGNING_KEY": SIGN_KEY}
    assert advance(a, "2027-01-01T13:00:00Z", env) == 0
    assert advance(b, "2027-01-01T13:00:00Z") == 0
    assert snapshot(a / "out") == snapshot(b / "out")


# --- a state written before version 3 ---------------------------------------------------

# Written by the code of commit 44bcd5f (state version 2) with SEED, SIGN_KEY and the arguments of
# genesis() below plus --dev --no-encrypt; then advanced by it to 13:00. The hash of the manifest
# covers every published file.
DATA = Path(__file__).parent / "data"
OLD_CODE_GENESIS = "6a98fc047d5c035cd86393cbb43d0cb03a2a0005014f7cfd782331e3da2f4c16"
OLD_CODE_ADVANCE = "7c9a290cf44fe5ceb5055eeef9e6a8b4e662d6a3fdb3c0d23415f5a5fdf1fd47"
PLAIN = ("--dev", "--no-encrypt")


def test_a_state_of_the_old_code_continues_with_the_same_bytes(tmp_path, gen_base):
    import shutil

    def manifest_hash():
        return hashlib.sha256((tmp_path / "out" / "manifest.json").read_bytes()).hexdigest()

    shutil.copytree(gen_base / "out", tmp_path / "out")
    assert manifest_hash() == OLD_CODE_GENESIS
    shutil.copy(DATA / "state_v2.json", tmp_path / "state.bin")
    assert json.loads((tmp_path / "state.bin").read_bytes())["version"] == 2
    assert advance(tmp_path, "2027-01-01T13:00:00Z", ENV, *PLAIN) == 0
    assert manifest_hash() == OLD_CODE_ADVANCE

    written = json.loads((tmp_path / "state.bin").read_bytes())
    old = json.loads((DATA / "state_v2_advanced.json").read_bytes())
    assert (written.pop("version"), written.pop("news_models")) == (3, [])
    assert old.pop("version") == 2
    companies, old_companies = written.pop("companies"), old.pop("companies")
    assert written == old
    assert companies.keys() == old_companies.keys()
    for cid, c in companies.items():  # the last bit may depend on the platform
        assert c == pytest.approx(old_companies[cid], abs=1e-9)

    def drill(old_state, *extra):
        argv = ["drill", "--state", str(old_state), "--site", str(tmp_path / "out"), *extra, *PLAIN]
        return main(argv, env={"MARKET_SEED": SEED})

    # The backup before this version against the first state written by it.
    assert drill(DATA / "state_v2.json", "--head-state", str(tmp_path / "state.bin")) == 0
    first = tmp_path / "first.json"
    shutil.copy(tmp_path / "state.bin", first)
    assert advance(tmp_path, "2027-01-01T19:00:00Z", ENV, *PLAIN) == 0
    assert drill(first, "--head-state", str(tmp_path / "state.bin")) == 0


# --- signing (Task 2) -----------------------------------------------------------------


def test_cli_missing_signing_key_exits_2_without_leaking(tmp_path, capsys):
    env = {"MARKET_SEED": SEED, "STATE_KEY": KEY}
    assert genesis(tmp_path, env) == 2
    err = capsys.readouterr().err
    assert "SIGNING_KEY" in err and KEY not in err and SEED not in err


def test_cli_bad_signing_key_exits_2_without_leaking(tmp_path, capsys):
    env = {"MARKET_SEED": SEED, "STATE_KEY": KEY, "SIGNING_KEY": "not-base64!"}
    assert genesis(tmp_path, env) == 2
    err = capsys.readouterr().err
    assert "SIGNING_KEY" in err and "not-base64" not in err


def test_cli_dev_without_signing_key_writes_unsigned_with_warning(tmp_path, capsys):
    env = {"MARKET_SEED": SEED, "STATE_KEY": KEY}
    assert genesis(tmp_path, env, "--dev") == 0
    err = capsys.readouterr().err
    assert "unsigned" in err.lower() and KEY not in err and SEED not in err
    assert not (tmp_path / "out" / "manifest.sig").exists()
    assert "files" in json.loads((tmp_path / "out" / "manifest.json").read_text("utf-8"))


def test_cli_genesis_and_advance_sign_and_verify_passes(tmp_path, capsys):
    from market_engine.signing import key_from_text as sk
    from market_engine.signing import public_key_text

    pub = public_key_text(sk(SIGN_KEY))
    assert genesis(tmp_path) == 0
    assert main(["verify", "--out", str(tmp_path / "out"), "--public-key", pub]) == 0
    assert advance(tmp_path, "2027-01-01T13:00:00Z") == 0
    assert main(["verify", "--out", str(tmp_path / "out"), "--public-key", pub]) == 0
    capsys.readouterr()
    other = public_key_text(sk(base64.b64encode(b"\x07" * 32).decode()))
    assert main(["verify", "--out", str(tmp_path / "out"), "--public-key", other]) == 3
    assert "error" in capsys.readouterr().err


def test_cli_verify_detects_tampering(tmp_path):
    from market_engine.signing import key_from_text as sk
    from market_engine.signing import public_key_text

    pub = public_key_text(sk(SIGN_KEY))
    assert genesis(tmp_path) == 0
    (tmp_path / "out" / "news.json").write_bytes(b"[]")
    assert main(["verify", "--out", str(tmp_path / "out"), "--public-key", pub]) == 3


def test_cli_verify_defaults_to_configured_public_key(tmp_path):
    # the configured (real) key is used by default; the test output is signed with
    # another key, so verification fails as an integrity error
    assert genesis(tmp_path) == 0
    assert main(["verify", "--out", str(tmp_path / "out")]) == 3


def test_cli_verify_garbage_public_key_exits_2(tmp_path):
    assert genesis(tmp_path) == 0
    assert main(["verify", "--out", str(tmp_path / "out"), "--public-key", "garbage!"]) == 2


def test_cli_signing_is_deterministic(tmp_path):
    a, b = tmp_path / "a", tmp_path / "b"
    a.mkdir(), b.mkdir()
    assert genesis(a) == 0 and genesis(b) == 0
    assert (a / "out" / "manifest.sig").read_bytes() == (b / "out" / "manifest.sig").read_bytes()


def test_cli_verify_placeholder_public_key_exits_2(tmp_path, monkeypatch):
    import dataclasses

    from market_engine import cli
    from market_engine.config import load_config

    placeholder = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="
    monkeypatch.setattr(
        cli, "load_config", lambda: dataclasses.replace(load_config(), data_public_key=placeholder)
    )
    assert genesis(tmp_path) == 0
    assert main(["verify", "--out", str(tmp_path / "out")]) == 2
