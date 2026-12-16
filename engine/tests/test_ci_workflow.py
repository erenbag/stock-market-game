"""Policy tests for the CI workflow (triggers, caching, l10n check, Windows golden job)."""

from pathlib import Path

import yaml

CI = Path(__file__).resolve().parents[2] / ".github" / "workflows" / "ci.yml"


def load() -> dict:
    return yaml.safe_load(CI.read_text(encoding="utf-8"))


def triggers(wf: dict) -> dict:
    # PyYAML (YAML 1.1) parses the bare key `on` as boolean True.
    return wf.get("on", wf.get(True)) or {}


def test_required_job_names_unchanged():
    jobs = load()["jobs"]
    assert "engine" in jobs and "app" in jobs


def test_push_only_on_main_and_pull_request_on_all_branches():
    on = triggers(load())
    assert on["push"] == {"branches": ["main"]}
    assert "pull_request" in on and not (on["pull_request"] or {}).get("branches")


def _steps(job: str) -> list[dict]:
    return load()["jobs"][job]["steps"]


def _with(job: str, action: str) -> list[dict]:
    return [s.get("with", {}) for s in _steps(job) if str(s.get("uses", "")).startswith(action + "@")]


def test_pip_cache_keyed_on_engine_pyproject():
    # Only the engine job installs packages; the app job runs a stdlib-only script,
    # so caching pip there would save an empty (missing) cache directory.
    ws = _with("engine", "actions/setup-python")
    assert ws and all(w["cache"] == "pip" for w in ws)
    assert all(w["cache-dependency-path"] == "engine/pyproject.toml" for w in ws)


def test_flutter_cache_enabled():
    ws = _with("app", "subosito/flutter-action")
    assert ws and all(w["cache"] is True for w in ws)


def test_checkouts_do_not_persist_credentials():
    checkouts = [
        s for job in load()["jobs"].values() for s in job["steps"]
        if str(s.get("uses", "")).startswith("actions/checkout@")
    ]
    assert checkouts and all(s.get("with", {}).get("persist-credentials") is False for s in checkouts)


def test_generated_l10n_checked_after_pub_get():
    runs = [s.get("run", "") for s in _steps("app")]
    pub_get = runs.index("flutter pub get")
    gen = runs.index("flutter gen-l10n")
    diff = next(i for i, r in enumerate(runs) if "git diff --exit-code" in r)
    assert pub_get < gen < diff < runs.index("flutter analyze")


def test_golden_test_runs_on_windows():
    job = load()["jobs"]["engine-windows"]
    assert job["runs-on"] == "windows-latest"
    runs = [s.get("run", "") for s in job["steps"]]
    assert any(r.startswith("pytest engine/tests/test_golden.py") for r in runs)
    assert not any("--cov" in r for r in runs)
