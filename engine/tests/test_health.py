"""Freshness check (``check``) and incident issue decisions (``incident``)."""

import base64
import json
import os
import shutil
import subprocess
import sys
import urllib.error
from datetime import UTC, datetime, timedelta
from pathlib import Path

import pytest
from test_fetch import ENV, LAUNCH_ISO, PUB, _Quiet, _Site, run

from market_engine.cli import main
from market_engine.fetch import FetchError
from market_engine.health import incident_action, manifest_age_ms
from market_engine.signing import key_from_text, sign

GENERATED = datetime.fromisoformat(LAUNCH_ISO)  # genesis stamps generated_at at launch


def iso(delta: timedelta) -> str:
    return (GENERATED + delta).astimezone(UTC).isoformat()


def do_check(url: str, now: str, *extra: str, public: str = PUB) -> int:
    return main(
        ["check", "--base-url", url, "--public-key", public, "--dev", "--now", now, *extra],
        env={},
    )


@pytest.fixture(autouse=True)
def _no_sleep(monkeypatch):
    monkeypatch.setattr("market_engine.fetch._sleep", lambda _s: None)


@pytest.fixture(scope="module")
def served(tmp_path_factory):
    base = tmp_path_factory.mktemp("health")
    assert run(base, "genesis") == 0
    manifest = json.loads((base / "out" / "manifest.json").read_text(encoding="utf-8"))
    assert manifest["generated_at_ms"] == int(GENERATED.timestamp() * 1000)
    return base / "out"


@pytest.fixture
def site(served, tmp_path):
    dst = tmp_path / "site"
    shutil.copytree(served, dst)
    return dst


def test_fresh_manifest_exits_0(site, capsys):
    with _Site(site) as s:
        assert do_check(s.url, iso(timedelta(hours=7, minutes=59))) == 0
    assert "fresh" in capsys.readouterr().out


def test_stale_manifest_exits_4(site, capsys):
    with _Site(site) as s:
        assert do_check(s.url, iso(timedelta(hours=8, minutes=1))) == 4
    assert "stale" in capsys.readouterr().err


def test_max_age_hours_is_configurable(site):
    with _Site(site) as s:
        assert do_check(s.url, iso(timedelta(hours=3)), "--max-age-hours", "2") == 4
        assert do_check(s.url, iso(timedelta(hours=3)), "--max-age-hours", "4") == 0


def test_max_age_must_be_positive(site):
    with _Site(site) as s:
        assert do_check(s.url, iso(timedelta(0)), "--max-age-hours", "0") == 2


def test_bad_signature_exits_3(site):
    sig = (site / "manifest.sig").read_bytes()
    (site / "manifest.sig").write_bytes(sig[:10] + (b"A" if sig[10:11] != b"A" else b"B") + sig[11:])
    with _Site(site) as s:
        assert do_check(s.url, iso(timedelta(hours=1))) == 3


def test_tampered_manifest_exits_3(site):
    m = json.loads((site / "manifest.json").read_text(encoding="utf-8"))
    m["generated_at_ms"] += 3_600_000
    (site / "manifest.json").write_text(json.dumps(m), encoding="utf-8")
    with _Site(site) as s:
        assert do_check(s.url, iso(timedelta(hours=1))) == 3


def test_missing_manifest_404_exits_3(site):
    (site / "manifest.json").unlink()
    with _Site(site) as s:
        assert do_check(s.url, iso(timedelta(hours=1))) == 3


def test_unreachable_raises_fetch_error_after_retries():
    calls = []

    def refuse(req, timeout):
        calls.append(req.full_url)
        raise urllib.error.URLError("connection refused")

    with pytest.raises(FetchError):
        manifest_age_ms("https://example.invalid/", PUB, 0, opener=refuse, sleep=lambda _s: None)
    assert calls == ["https://example.invalid/manifest.json"] * 3


def test_check_downloads_only_manifest_and_signature(site):
    seen: list[str] = []

    class Recording(_Quiet):
        def do_GET(self):
            seen.append(self.path)
            super().do_GET()

    with _Site(site, Recording) as s:
        assert do_check(s.url, iso(timedelta(hours=1))) == 0
    assert sorted(seen) == ["/manifest.json", "/manifest.sig"]


def test_check_rejects_placeholder_public_key(site):
    with _Site(site) as s:
        assert do_check(s.url, iso(timedelta(hours=1)), public="A" * 43 + "=") == 2


def test_check_does_not_need_secrets(site):
    with _Site(site) as s:
        code = main(
            ["check", "--base-url", s.url, "--public-key", PUB, "--dev",
             "--now", iso(timedelta(hours=1))],
            env={k: "" for k in ENV},
        )
    assert code == 0


@pytest.mark.parametrize(
    ("open_issues", "healthy", "expected"),
    [
        ([], False, "open"),
        ([{"number": 7}], False, "comment"),
        ([{"number": 9}, {"number": 7}], False, "comment"),
        ([{"number": 7}], True, "close"),
        ([{"number": 9}, {"number": 7}], True, "close"),
        ([], True, "none"),
    ],
)
def test_incident_action_table(open_issues, healthy, expected):
    assert incident_action(open_issues, healthy) == expected


def _incident(tmp_path, issues, healthy: str) -> int:
    f = tmp_path / "open.json"
    f.write_text(json.dumps(issues), encoding="utf-8")
    return main(["incident", "--healthy", healthy, "--open-issues", str(f)], env={})


@pytest.mark.parametrize(
    ("issues", "healthy", "line"),
    [
        ([], "false", "open"),
        ([{"number": 9}, {"number": 7}], "false", "comment 7"),
        ([{"number": 9}, {"number": 7}], "true", "close 7 9"),
        ([], "true", "none"),
    ],
)
def test_incident_cli_prints_action_and_targets(tmp_path, capsys, issues, healthy, line):
    assert _incident(tmp_path, issues, healthy) == 0
    assert capsys.readouterr().out.strip() == line


@pytest.mark.parametrize(
    "content", ["not json", '{"number": 1}', '[{"id": 1}]', '[{"number": "7"}]', "[true]"]
)
def test_incident_cli_rejects_malformed_issue_list(tmp_path, content):
    f = tmp_path / "open.json"
    f.write_text(content, encoding="utf-8")
    assert main(["incident", "--healthy", "false", "--open-issues", str(f)], env={}) == 2


def test_incident_cli_missing_file_exits_2(tmp_path):
    missing = str(tmp_path / "nope.json")
    assert main(["incident", "--healthy", "true", "--open-issues", missing], env={}) == 2


def test_incident_cli_healthy_must_be_true_or_false(tmp_path):
    assert _incident(tmp_path, [], "yes") == 2


# --- scripts/incident.sh with a stub `gh` ---------------------------------------------

REPO = Path(__file__).resolve().parents[2]
BASH = shutil.which("bash")
_WSL = BASH is not None and "system32" in BASH.lower()


def _sh(text: str) -> str:
    return text.replace("\\", "/")


@pytest.mark.skipif(BASH is None or _WSL, reason="needs a POSIX bash (Git Bash or Linux)")
@pytest.mark.parametrize(
    ("issues", "healthy", "labels", "expected"),
    [
        ("[]", "false", "", ["label list --limit", "label create incident", "issue create --label"]),
        ("[]", "false", "incident\n", ["label list --limit", "issue create --label"]),
        ('[{"number":7}]', "false", "", ["issue comment 7"]),
        ('[{"number":9},{"number":7}]', "true", "", ["issue close 7", "issue close 9"]),
        ("[]", "true", "", []),
    ],
)
def test_incident_script_runs_the_decision_with_gh(tmp_path, issues, healthy, labels, expected):
    stub = tmp_path / "bin"
    stub.mkdir()
    log = tmp_path / "gh.log"
    (tmp_path / "issues.json").write_text(issues, encoding="utf-8")
    (tmp_path / "labels.txt").write_text(labels, encoding="utf-8")
    gh = f"""#!/usr/bin/env bash
echo "$1 $2 $3" >> "{_sh(str(log))}"
case "$1 $2" in
  "issue list") cat "{_sh(str(tmp_path / "issues.json"))}" ;;
  "label list") cat "{_sh(str(tmp_path / "labels.txt"))}" ;;
esac
"""
    py = f'#!/usr/bin/env bash\nexec "{_sh(sys.executable)}" "$@"\n'
    for name, text in (("gh", gh), ("python", py)):
        (stub / name).write_text(text, encoding="utf-8", newline="\n")
        (stub / name).chmod(0o755)
    env = {**os.environ, "RUN_URL": "https://example.invalid/run/1", "STUB": str(stub)}
    prepend = 'export PATH="$(cygpath -u "$STUB" 2>/dev/null || echo "$STUB"):$PATH"; '
    res = subprocess.run(
        [BASH, "-c", prepend + 'bash scripts/incident.sh "$0" "$1"',
         healthy, "something happened"],
        cwd=REPO, env=env, capture_output=True, text=True, check=False,
    )
    assert res.returncode == 0, res.stderr
    calls = log.read_text(encoding="utf-8").splitlines()
    assert calls[0] == "issue list --label"
    assert [c.strip() for c in calls[1:]] == expected


def _resign(site, manifest_bytes: bytes) -> None:
    (site / "manifest.json").write_bytes(manifest_bytes)
    sig = sign(manifest_bytes, key_from_text(ENV["SIGNING_KEY"]))
    (site / "manifest.sig").write_bytes(base64.b64encode(sig))


@pytest.mark.parametrize(
    "manifest", [b"not json", b'{"schema_version": 1}', b'{"generated_at_ms": "1"}',
                 b'{"generated_at_ms": true}']
)
def test_signed_but_malformed_manifest_exits_3(site, manifest):
    _resign(site, manifest)
    with _Site(site) as s:
        assert do_check(s.url, iso(timedelta(hours=1))) == 3


def test_unreadable_signature_exits_3(site):
    (site / "manifest.sig").write_bytes(b"%%% not base64 %%%")
    with _Site(site) as s:
        assert do_check(s.url, iso(timedelta(hours=1))) == 3
