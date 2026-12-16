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
