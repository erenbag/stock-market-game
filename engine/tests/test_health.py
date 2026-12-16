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
from market_engine.health import incident_action, manifest_generated_at_ms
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
        manifest_generated_at_ms(
            "https://example.invalid/", PUB, opener=refuse, sleep=lambda _s: None
        )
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



# Issue times as gh prints them; updatedAt moves with every "still failing" comment.
T10 = "2027-01-01T10:00:00Z"
T12 = "2027-01-01T12:00:00Z"
MS = {T10: int(datetime(2027, 1, 1, 10, tzinfo=UTC).timestamp() * 1000)}
MS[T12] = MS[T10] + 2 * 3_600_000


def issue(number: int, created: str = T10, updated: str = T12) -> dict:
    return {"number": number, "createdAt": created, "updatedAt": updated}


@pytest.mark.parametrize(
    ("open_issues", "healthy", "generated_at_ms", "expected"),
    [
        ([], False, None, "open"),
        ([], False, MS[T12] + 1, "open"),
        ([issue(7)], False, None, "comment"),
        ([issue(9), issue(7)], False, MS[T12] + 1, "comment"),  # never a second issue
        ([], True, MS[T12], "none"),
        ([issue(7)], True, MS[T10] + 1, "none"),  # fresh but older than the last failure
        ([issue(7)], True, MS[T12], "none"),  # not later than the last failure
        ([issue(7)], True, MS[T12] + 1, "close"),  # newer data after the incident
        ([issue(7, T10, T10)], True, MS[T10] + 1, "close"),
        ([issue(9), issue(7, T10, T10)], True, MS[T10] + 1, "none"),  # 9 failed later
        ([issue(9), issue(7)], True, MS[T12] + 1, "close"),
        ([issue(7)], True, None, "none"),  # unknown data time: never close
    ],
)
def test_incident_action_table(open_issues, healthy, generated_at_ms, expected):
    assert incident_action(open_issues, healthy, generated_at_ms) == expected


def _incident(tmp_path, issues, healthy: str, *extra: str) -> int:
    f = tmp_path / "open.json"
    f.write_text(json.dumps(issues), encoding="utf-8")
    return main(["incident", "--healthy", healthy, "--open-issues", str(f), *extra], env={})


@pytest.mark.parametrize(
    ("issues", "healthy", "extra", "line"),
    [
        ([], "false", (), "open"),
        ([issue(9), issue(7)], "false", (), "comment 7"),
        ([issue(9), issue(7)], "true", ("--generated-at-ms", str(MS[T12] + 1)), "close 7 9"),
        ([issue(9), issue(7)], "true", ("--generated-at-ms", str(MS[T12])), "none"),
        ([issue(9), issue(7)], "true", (), "none"),
        ([], "true", ("--generated-at-ms", "1"), "none"),
    ],
)
def test_incident_cli_prints_action_and_targets(tmp_path, capsys, issues, healthy, extra, line):
    assert _incident(tmp_path, issues, healthy, *extra) == 0
    assert capsys.readouterr().out.strip() == line


@pytest.mark.parametrize(
    "content",
    ["not json", '{"number": 1}', '[{"id": 1}]', '[{"number": "7"}]', "[true]",
     '[{"number": 7}]', '[{"number": 7, "createdAt": "x", "updatedAt": "y"}]',
     '[{"number": 7, "createdAt": "2027-01-01T10:00:00", "updatedAt": "2027-01-01T10:00:00"}]',
     '[{"number": 7, "createdAt": 1, "updatedAt": 2}]'],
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


@pytest.mark.parametrize("fresh", [True, False])
def test_check_writes_generated_at_to_github_output(site, tmp_path, fresh):
    out = tmp_path / "gh_output"
    out.write_text("earlier=1\n", encoding="utf-8")
    now = iso(timedelta(hours=1 if fresh else 9))
    with _Site(site) as s:
        code = do_check(s.url, now, "--github-output", str(out))
    assert code == (0 if fresh else 4)
    generated = int(GENERATED.timestamp() * 1000)
    assert out.read_text(encoding="utf-8") == f"earlier=1\ngenerated_at_ms={generated}\n"


def test_check_prints_generated_at(site, capsys):
    with _Site(site) as s:
        assert do_check(s.url, iso(timedelta(hours=1))) == 0
    assert f"generated_at_ms={int(GENERATED.timestamp() * 1000)}" in capsys.readouterr().out


# --- scripts/incident.sh with a stub `gh` ---------------------------------------------

REPO = Path(__file__).resolve().parents[2]
BASH = shutil.which("bash")
_WSL = BASH is not None and "system32" in BASH.lower()
I7 = json.dumps([issue(7)])
I97 = json.dumps([issue(9), issue(7)])
NEWER = str(MS[T12] + 1)


def _sh(text: str) -> str:
    return text.replace("\\", "/")


def _run_script(tmp_path, issues, healthy, labels, generated="", create="ok"):
    """create: ok | fail (label stays absent) | race (fails, label exists afterwards)."""
    stub = tmp_path / "bin"
    stub.mkdir()
    log = tmp_path / "gh.log"
    labels_file = tmp_path / "labels.txt"
    (tmp_path / "issues.json").write_text(issues, encoding="utf-8")
    labels_file.write_text(labels, encoding="utf-8")
    on_create = {
        "ok": "exit 0",
        "fail": "exit 1",
        "race": f'echo incident > "{_sh(str(labels_file))}"; exit 1',
    }[create]
    gh = f"""#!/usr/bin/env bash
echo "$1 $2 $3" >> "{_sh(str(log))}"
case "$1 $2" in
  "issue list") cat "{_sh(str(tmp_path / "issues.json"))}" ;;
  "label list") cat "{_sh(str(labels_file))}" ;;
  "label create") {on_create} ;;
esac
"""
    py = f'#!/usr/bin/env bash\nexec "{_sh(sys.executable)}" "$@"\n'
    for name, text in (("gh", gh), ("python", py)):
        (stub / name).write_text(text, encoding="utf-8", newline="\n")
        (stub / name).chmod(0o755)
    env = {**os.environ, "RUN_URL": "https://example.invalid/run/1", "STUB": str(stub),
           "GENERATED_AT_MS": generated}
    prepend = 'export PATH="$(cygpath -u "$STUB" 2>/dev/null || echo "$STUB"):$PATH"; '
    res = subprocess.run(
        [BASH, "-c", prepend + 'bash scripts/incident.sh "$0" "$1"',
         healthy, "something happened"],
        cwd=REPO, env=env, capture_output=True, text=True, check=False,
    )
    calls = log.read_text(encoding="utf-8").splitlines()
    return res, calls


needs_bash = pytest.mark.skipif(BASH is None or _WSL, reason="needs a POSIX bash")


@needs_bash
@pytest.mark.parametrize(
    ("issues", "healthy", "labels", "generated", "expected"),
    [
        ("[]", "false", "", "", ["label list --limit", "label create incident",
                                 "issue create --label"]),
        ("[]", "false", "bug\nincident\n", "", ["label list --limit", "issue create --label"]),
        (I7, "false", "", "", ["issue comment 7"]),
        (I97, "true", "", NEWER, ["issue close 7", "issue close 9"]),
        (I97, "true", "", str(MS[T10]), []),  # data older than the incident: keep it open
        (I97, "true", "", "", []),
        ("[]", "true", "", NEWER, []),
    ],
)
def test_incident_script_runs_the_decision_with_gh(
    tmp_path, issues, healthy, labels, generated, expected
):
    res, calls = _run_script(tmp_path, issues, healthy, labels, generated)
    assert res.returncode == 0, res.stderr
    assert calls[0] == "issue list --label"
    assert [c.strip() for c in calls[1:]] == expected


@needs_bash
def test_incident_script_tolerates_label_create_race(tmp_path):
    res, calls = _run_script(tmp_path, "[]", "false", "", create="race")
    assert res.returncode == 0, res.stderr
    assert [c.strip() for c in calls[1:]] == [
        "label list --limit", "label create incident", "label list --limit",
        "issue create --label",
    ]


@needs_bash
def test_incident_script_fails_when_label_cannot_be_created(tmp_path):
    res, calls = _run_script(tmp_path, "[]", "false", "", create="fail")
    assert res.returncode != 0
    assert "issue create --label" not in [c.strip() for c in calls]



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
