"""Shared helpers for the workflow policy tests (test_workflows.py, test_ci_workflow.py)."""

import re
from pathlib import Path

import yaml

WORKFLOWS_DIR = Path(__file__).resolve().parents[2] / ".github" / "workflows"
FILES = sorted(WORKFLOWS_DIR.glob("*.yml"))
PUBLISH = WORKFLOWS_DIR / "publish.yml"
GENESIS = WORKFLOWS_DIR / "genesis.yml"
HEALTH = WORKFLOWS_DIR / "health.yml"
DRILL = WORKFLOWS_DIR / "restore-drill.yml"
CI = WORKFLOWS_DIR / "ci.yml"
REPO = WORKFLOWS_DIR.parents[1]
INCIDENT_SH = REPO / "scripts" / "incident.sh"
SHA_RE = re.compile(r"^[^@\s]+@[0-9a-f]{40}$")


def load(path: Path) -> dict:
    return yaml.safe_load(path.read_text(encoding="utf-8"))


def triggers(wf: dict) -> dict:
    # PyYAML (YAML 1.1) parses the bare key `on` as boolean True.
    on = wf.get("on", wf.get(True))
    if isinstance(on, str):
        return {on: None}
    if isinstance(on, list):
        return {k: None for k in on}
    return on or {}


def steps(wf: dict) -> list[dict]:
    return [s for job in wf["jobs"].values() for s in job["steps"]]


def uses_lines(path: Path) -> list[str]:
    return [ln for ln in path.read_text(encoding="utf-8").splitlines() if "uses:" in ln]


def step_index(wf: dict, pred) -> int:
    for i, s in enumerate(steps(wf)):
        if pred(s):
            return i
    raise AssertionError("step not found")


def is_deploy(s: dict) -> bool:
    return str(s.get("uses", "")).startswith("actions/deploy-pages@")


def is_state_commit(s: dict) -> bool:
    return "state-repo" in s.get("run", "") and "git" in s.get("run", "") and "push" in s["run"]
