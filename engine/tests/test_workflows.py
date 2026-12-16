"""Policy tests for the GitHub Actions workflows (pinning, secrets, ordering)."""

import re
from pathlib import Path

import pytest
import yaml

WORKFLOWS_DIR = Path(__file__).resolve().parents[2] / ".github" / "workflows"
FILES = sorted(WORKFLOWS_DIR.glob("*.yml"))
PUBLISH = WORKFLOWS_DIR / "publish.yml"
GENESIS = WORKFLOWS_DIR / "genesis.yml"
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


def test_workflow_files_exist():
    assert PUBLISH.exists() and GENESIS.exists()


@pytest.mark.parametrize("path", FILES, ids=lambda p: p.name)
def test_every_uses_pinned_to_sha_with_version_comment(path):
    lines = uses_lines(path)
    for ln in lines:
        body, _, comment = ln.partition("#")
        ref = body.split("uses:", 1)[1].strip()
        assert SHA_RE.match(ref), f"{path.name}: not SHA-pinned: {ln}"
        assert re.match(r"\s*v?\d+\.\d+", comment), f"{path.name}: no version comment: {ln}"


@pytest.mark.parametrize("path", FILES, ids=lambda p: p.name)
def test_top_level_permissions_present(path):
    assert "permissions" in load(path)


@pytest.mark.parametrize("path", FILES, ids=lambda p: p.name)
def test_no_secrets_on_pull_request(path):
    if "pull_request" in triggers(load(path)):
        assert "secrets." not in path.read_text(encoding="utf-8")


@pytest.mark.parametrize("path", [PUBLISH, GENESIS], ids=lambda p: p.name)
def test_secrets_and_inputs_never_in_run(path):
    for s in steps(load(path)):
        run = s.get("run", "")
        assert "${{ secrets." not in run and "${{secrets." not in run
        assert "${{ inputs." not in run and "${{inputs." not in run
        assert "github.event.inputs" not in run


@pytest.mark.parametrize("path", [PUBLISH, GENESIS], ids=lambda p: p.name)
def test_secrets_only_in_step_env(path):
    for s in steps(load(path)):
        dumped = yaml.safe_dump({k: v for k, v in s.items() if k != "env"})
        assert "secrets." not in dumped


@pytest.mark.parametrize("path", [PUBLISH, GENESIS], ids=lambda p: p.name)
def test_deploy_before_state_commit(path):
    wf = load(path)
    assert step_index(wf, is_deploy) < step_index(wf, is_state_commit)
    commit = steps(wf)[step_index(wf, is_state_commit)]
    assert commit.get("if") == "success()"


@pytest.mark.parametrize("path", [PUBLISH, GENESIS], ids=lambda p: p.name)
def test_concurrency_group_publish_without_cancel(path):
    c = load(path)["concurrency"]
    assert c["group"] == "publish"
    assert c["cancel-in-progress"] is False


@pytest.mark.parametrize("path", [PUBLISH, GENESIS], ids=lambda p: p.name)
def test_job_runs_only_on_main_with_least_permissions(path):
    wf = load(path)
    for job in wf["jobs"].values():
        assert "refs/heads/main" in job["if"]
        assert job["permissions"] == {"contents": "write", "pages": "write", "id-token": "write"}
        assert job["environment"]["name"] == "github-pages"


def test_publish_triggers_and_cron():
    t = triggers(load(PUBLISH))
    assert set(t) == {"schedule", "workflow_dispatch"}
    assert t["schedule"] == [{"cron": "17 */6 * * *"}]


def test_genesis_is_dispatch_only_with_inputs():
    t = triggers(load(GENESIS))
    assert set(t) == {"workflow_dispatch"}
    inputs = t["workflow_dispatch"]["inputs"]
    assert set(inputs) == {"launch", "history_days", "confirm", "force"}
    assert inputs["launch"]["required"] is True
    assert inputs["confirm"]["required"] is True
    assert inputs["force"]["type"] == "boolean" and inputs["force"]["default"] is False
    assert str(inputs["history_days"]["default"]) == "365"


def test_checkout_credentials_policy():
    for path in (PUBLISH, GENESIS):
        for s in steps(load(path)):
            if str(s.get("uses", "")).startswith("actions/checkout@"):
                w = s.get("with", {})
                if w.get("ref") == "engine-state":
                    assert w["path"] == "state-repo"
                    assert w["persist-credentials"] is True
                else:
                    assert w["persist-credentials"] is False


def test_publish_command_order_and_state_path():
    runs = [s.get("run", "") for s in steps(load(PUBLISH))]
    joined = "\n".join(runs)
    order = [
        joined.index("market_engine fetch"),
        joined.index("market_engine advance"),
        joined.index("market_engine verify"),
    ]
    assert order == sorted(order)
    assert "state-repo/state/engine.state.enc" in joined
    assert "pip install -e ./engine" in joined
    assert "--public-key" not in joined


def test_publish_commit_message_and_bot_author():
    commit = next(s for s in steps(load(PUBLISH)) if is_state_commit(s))
    run = commit["run"]
    assert "state: advance to" in run and "[skip ci]" in run
    assert "github-actions[bot]" in run
    assert "git diff" in run  # skips the commit when nothing changed


def test_genesis_guards():
    text = GENESIS.read_text(encoding="utf-8")
    assert "GENESIS-FORCE" in text and "GENESIS" in text
    assert "ls-remote --exit-code --heads origin engine-state" in text
    assert "--orphan" in text
    wf = load(GENESIS)
    genesis_step = next(s for s in steps(wf) if "market_engine genesis" in s.get("run", ""))
    assert {"MARKET_SEED", "STATE_KEY", "SIGNING_KEY"} <= set(genesis_step["env"])
    assert "--launch" in genesis_step["run"]


def test_advance_step_has_secrets_env():
    adv = next(s for s in steps(load(PUBLISH)) if "market_engine advance" in s.get("run", ""))
    assert {"MARKET_SEED", "STATE_KEY", "SIGNING_KEY"} <= set(adv["env"])
