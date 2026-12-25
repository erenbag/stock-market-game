"""Policy tests for the GitHub Actions workflows (pinning, secrets, ordering)."""

import re
import shlex
import shutil
import subprocess
import sys

import pytest
import yaml
from workflow_helpers import (
    CI,
    DRILL,
    FILES,
    GENESIS,
    HEALTH,
    INCIDENT_SH,
    PUBLISH,
    REPO,
    SHA_RE,
    is_deploy,
    is_state_commit,
    load,
    step_index,
    steps,
    triggers,
    uses_lines,
)

from market_engine.cli import _parser


def test_workflow_files_exist():
    assert PUBLISH.exists() and GENESIS.exists() and HEALTH.exists() and DRILL.exists()


@pytest.mark.parametrize("path", FILES, ids=lambda p: p.name)
def test_every_uses_pinned_to_sha_with_version_comment(path):
    lines = uses_lines(path)
    for ln in lines:
        body, _, comment = ln.partition("#")
        ref = body.split("uses:", 1)[1].strip()
        assert SHA_RE.match(ref), f"{path.name}: not SHA-pinned: {ln}"
        assert re.match(r"\s*v?\d+\.\d+", comment), f"{path.name}: no version comment: {ln}"


@pytest.mark.parametrize("path", FILES, ids=lambda p: p.name)
def test_top_level_permissions_read_only(path):
    assert load(path)["permissions"] == {"contents": "read"}


@pytest.mark.parametrize("path", FILES, ids=lambda p: p.name)
def test_no_secrets_on_pull_request(path):
    if "pull_request" in triggers(load(path)):
        assert "secrets." not in path.read_text(encoding="utf-8")


SECRETS_RE = re.compile(r"secrets\s*[.\[]")


@pytest.mark.parametrize("path", FILES, ids=lambda p: p.name)
def test_no_expressions_inside_run(path):
    # secrets, inputs and github.* reach shell code only through env variables
    for s in steps(load(path)):
        assert "${{" not in s.get("run", ""), f"{path.name}: expression in run: {s.get('name')}"


@pytest.mark.parametrize("path", FILES, ids=lambda p: p.name)
def test_secrets_only_in_step_env(path):
    wf = load(path)
    assert not SECRETS_RE.search(yaml.safe_dump(wf.get("env", {}))), "workflow-level env"
    for job in wf["jobs"].values():
        assert not SECRETS_RE.search(yaml.safe_dump(job.get("env", {}))), "job-level env"
        rest = {k: v for k, v in job.items() if k not in ("steps", "env")}
        assert not SECRETS_RE.search(yaml.safe_dump(rest))
        for s in job.get("steps", []):
            outside_env = {k: v for k, v in s.items() if k != "env"}
            assert not SECRETS_RE.search(yaml.safe_dump(outside_env)), s.get("name")


ARRAY_EXPANSION_RE = re.compile(r'"?\$\{\w+\[@\]\}"?')
VAR_EXPANSION_RE = re.compile(r"\$\{\w+\}|\$\w+")
STOP_TOKENS = {";", "&&", "||", "|", ">", ">>"}


def engine_commands(run: str) -> list[list[str]]:
    """Every `python -m market_engine ...` invocation in a run block, as argv."""
    text = re.sub(r"\\\r?\n", " ", run)
    out = []
    for line in text.splitlines():
        idx = line.find("python -m market_engine")
        if idx < 0:
            continue
        cmd = ARRAY_EXPANSION_RE.sub("", line[idx:])  # optional flags such as --force
        cmd = VAR_EXPANSION_RE.sub("1", cmd)  # shell variables become a plain value
        lex = shlex.shlex(cmd, posix=True, punctuation_chars=";&|>")
        lex.whitespace_split = True
        tokens = list(lex)
        for i, tok in enumerate(tokens):
            if tok in STOP_TOKENS:
                tokens = tokens[:i]
                break
        out.append(tokens[3:])
    return out


def test_engine_commands_extraction():
    run = 'set -e\npython -m market_engine genesis --out site \\\n  --launch "$LAUNCH" "${extra[@]}"\n'
    assert engine_commands(run) == [["genesis", "--out", "site", "--launch", "1"]]
    assert engine_commands('python -m market_engine check > "$f"') == [["check"]]


@pytest.mark.parametrize("path", [PUBLISH, GENESIS, HEALTH, DRILL, INCIDENT_SH], ids=lambda p: p.name)
def test_engine_commands_parse_with_the_real_cli(path):
    if path.suffix == ".sh":
        cmds = engine_commands(path.read_text(encoding="utf-8"))
    else:
        cmds = [c for s in steps(load(path)) for c in engine_commands(s.get("run", ""))]
    assert cmds, "no market_engine command found"
    for argv in cmds:
        try:
            _parser().parse_args(argv)
        except SystemExit as exc:
            pytest.fail(f"{path.name}: CLI rejects {argv} (exit {exc.code})")


@pytest.mark.parametrize("path", [PUBLISH, GENESIS], ids=lambda p: p.name)
def test_deploy_before_state_commit(path):
    wf = load(path)
    all_steps = steps(wf)
    commit_at = step_index(wf, is_state_commit)
    deploys = [i for i, s in enumerate(all_steps) if is_deploy(s)]
    assert deploys and all(i < commit_at for i in deploys)
    assert all_steps[commit_at].get("if") == "success()"


@pytest.mark.parametrize("path", [PUBLISH, GENESIS], ids=lambda p: p.name)
def test_deploy_retries_once_after_a_pause(path):
    # actions/deploy-pages#451: right after upload-pages-artifact in the same
    # job, deploy-pages can intermittently find no "github-pages" artifact.
    all_steps = steps(load(path))
    deploys = [i for i, s in enumerate(all_steps) if is_deploy(s)]
    assert len(deploys) == 2
    first, retry = (all_steps[i] for i in deploys)
    assert first["id"] == "deployment"
    assert first.get("continue-on-error") is True
    assert "if" not in first
    failed = "steps.deployment.outcome == 'failure'"
    assert retry["id"] == "deployment-retry"
    assert retry.get("if") == failed
    assert "continue-on-error" not in retry
    assert retry["uses"] == first["uses"]
    pauses = all_steps[deploys[0] + 1 : deploys[1]]
    assert len(pauses) == 1
    assert pauses[0].get("if") == failed
    assert re.fullmatch(r"sleep \d+", pauses[0]["run"].strip())
    assert 10 <= int(pauses[0]["run"].split()[1]) <= 60


@pytest.mark.parametrize("path", [PUBLISH, GENESIS], ids=lambda p: p.name)
def test_environment_url_falls_back_to_the_retry(path):
    env = next(j["environment"] for j in load(path)["jobs"].values() if "environment" in j)
    assert env["url"] == (
        "${{ steps.deployment-retry.outputs.page_url || steps.deployment.outputs.page_url }}"
    )


@pytest.mark.parametrize("path", [PUBLISH, GENESIS], ids=lambda p: p.name)
def test_concurrency_group_publish_without_cancel(path):
    c = load(path)["concurrency"]
    assert c["group"] == "publish"
    assert c["cancel-in-progress"] is False


@pytest.mark.parametrize(("path", "name"), [(PUBLISH, "publish"), (GENESIS, "genesis")])
def test_job_runs_only_on_main_with_least_permissions(path, name):
    wf = load(path)
    for job in [wf["jobs"][name]]:
        assert "refs/heads/main" in job["if"]
        assert job["permissions"] == {"contents": "write", "pages": "write", "id-token": "write"}
        assert job["environment"]["name"] == "github-pages"


def privacy_steps(wf: dict) -> list[dict]:
    return [s for s in steps(wf) if "privacy_page.py" in s.get("run", "")]


@pytest.mark.parametrize("path", [PUBLISH, GENESIS], ids=lambda p: p.name)
def test_privacy_page_is_copied_between_verify_and_upload(path):
    # verify refuses files that the manifest does not list
    wf = load(path)
    (copy,) = privacy_steps(wf)
    at = steps(wf).index(copy)
    assert "market_engine verify --out site" in steps(wf)[at - 1]["run"]
    assert steps(wf)[at + 1]["uses"].startswith("actions/upload-pages-artifact@")
    assert steps(wf)[at + 1]["with"] == {"path": "site"}


@pytest.mark.parametrize("path", [PUBLISH, GENESIS], ids=lambda p: p.name)
def test_privacy_page_can_neither_stop_nor_hold_up_the_market(path):
    (copy,) = privacy_steps(load(path))
    assert copy["continue-on-error"] is True
    assert copy["timeout-minutes"] == 1
    assert "if" not in copy  # not after a failed verify
    assert "env" not in copy


@pytest.mark.parametrize("path", [PUBLISH, GENESIS], ids=lambda p: p.name)
@pytest.mark.parametrize(
    ("page", "published"),
    [("<p>finished</p></html>", True), ("<p>[[unfinished]]</p></html>", False), (None, False)],
)
def test_privacy_step_command_runs(path, page, published, tmp_path):
    (tmp_path / "scripts").mkdir()
    shutil.copy(REPO / "scripts" / "privacy_page.py", tmp_path / "scripts")
    (tmp_path / "web").mkdir()
    if page is not None:
        (tmp_path / "web" / "gizlilik.html").write_text(page, encoding="utf-8")
    (tmp_path / "site").mkdir()
    (tmp_path / "site" / "manifest.json").write_bytes(b"signed")
    (copy,) = privacy_steps(load(path))
    program, *args = shlex.split(copy["run"])
    assert program == "python"
    done = subprocess.run([sys.executable, *args], cwd=tmp_path, capture_output=True, check=False)
    assert done.returncode == (1 if page is None else 0)
    assert (tmp_path / "site" / "gizlilik.html").exists() is published
    assert (tmp_path / "site" / "manifest.json").read_bytes() == b"signed"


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


@pytest.mark.parametrize("path", FILES, ids=lambda p: p.name)
def test_every_checkout_drops_credentials(path):
    assert any(str(s.get("uses", "")).startswith("actions/checkout@") for s in steps(load(path)))
    for s in steps(load(path)):
        if str(s.get("uses", "")).startswith("actions/checkout@"):
            assert s.get("with", {}).get("persist-credentials") is False, s


def test_state_checkout_path():
    for path in (PUBLISH, GENESIS):
        state = [s for s in steps(load(path)) if s.get("with", {}).get("ref") == "engine-state"]
        assert [s["with"]["path"] for s in state] == ["state-repo"]


PUSH_RE = re.compile(r"^\s*(git .*)?push ", re.MULTILINE)


@pytest.mark.parametrize("path", [PUBLISH, GENESIS], ids=lambda p: p.name)
def test_push_uses_header_token_from_step_env(path):
    pushes = [s for s in steps(load(path)) if PUSH_RE.search(s.get("run", ""))]
    assert pushes
    for s in pushes:
        assert s["env"]["GH_TOKEN"] == "${{ github.token }}"
        assert "http.https://github.com/.extraheader" in s["run"]
        assert "x-access-token:%s" in s["run"]
        assert "@github.com" not in s["run"]  # no token in remote URLs
        assert "set -x" not in s["run"]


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
    assert "date -u" not in run  # the time comes from the published manifest
    assert "site/manifest.json" in run and "end_ms" in run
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


def test_genesis_validates_history_days_before_secrets():
    wf = load(GENESIS)
    check = steps(wf)[0]
    assert check["env"]["HISTORY_DAYS"] == "${{ inputs.history_days }}"
    assert "HISTORY_DAYS" in check["run"] and "3650" in check["run"]
    first_secret = step_index(wf, lambda s: SECRETS_RE.search(yaml.safe_dump(s.get("env", {}))))
    assert first_secret > 0


def test_publish_header_documents_order_and_concurrency():
    head = PUBLISH.read_text(encoding="utf-8").split("name:", 1)[0]
    assert "fetch" in head and "advance" in head and "verify" in head and "deploy" in head
    assert "genesis" in head and "pending" in head


@pytest.mark.parametrize(
    ("path", "job", "minutes"),
    [(PUBLISH, "publish", 30), (PUBLISH, "incident", 10), (GENESIS, "genesis", 90),
     (HEALTH, "health", 10), (DRILL, "drill", 30),
     (CI, "engine", 30), (CI, "app", 20), (CI, "engine-windows", 20), (CI, "supabase", 15)],
)
def test_every_job_has_a_timeout(path, job, minutes):
    # fetch has only per-socket timeouts; a slow-drip server must not hold a run for 6 h
    assert load(path)["jobs"][job].get("timeout-minutes") == minutes


@pytest.mark.parametrize("path", FILES, ids=lambda p: p.name)
def test_no_job_without_timeout(path):
    for name, job in load(path)["jobs"].items():
        assert isinstance(job.get("timeout-minutes"), int), f"{path.name}: {name}"


# --- health and incidents -------------------------------------------------------------

INCIDENT_PERMS = {"contents": "read", "issues": "write"}
INCIDENT_CONCURRENCY = {"group": "incident", "cancel-in-progress": False}
PUBLISH_INCIDENT_IF = (
    "always() && github.ref == 'refs/heads/main' && "
    "contains(fromJSON('[\"failure\",\"cancelled\"]'), needs.publish.result)"
)


def incident_steps(wf: dict, healthy: str) -> list[dict]:
    return [s for s in steps(wf) if f"scripts/incident.sh {healthy}" in s.get("run", "")]


def test_health_triggers_and_cron():
    t = triggers(load(HEALTH))
    assert set(t) == {"schedule", "workflow_dispatch"}
    assert t["schedule"] == [{"cron": "47 */2 * * *"}]


def test_health_uses_no_secrets_and_least_permissions():
    assert not SECRETS_RE.search(HEALTH.read_text(encoding="utf-8"))
    wf = load(HEALTH)
    assert list(wf["jobs"]) == ["health"]
    job = wf["jobs"]["health"]
    assert job["permissions"] == INCIDENT_PERMS
    assert "refs/heads/main" in job["if"]
    assert "environment" not in job
    assert job["concurrency"] == INCIDENT_CONCURRENCY


def test_health_runs_check_then_incident_steps():
    wf = load(HEALTH)
    check = step_index(wf, lambda s: "market_engine check" in s.get("run", ""))
    check_step = steps(wf)[check]
    assert "--max-age-hours" not in check_step["run"]  # the 8 h default applies
    assert check_step["id"] == "check"
    assert '--github-output "$GITHUB_OUTPUT"' in check_step["run"]
    (opened,) = incident_steps(wf, "false")
    (closed,) = incident_steps(wf, "true")
    assert opened["if"] == "failure()"
    assert closed["if"] == "success()"
    for s in (opened, closed):
        assert steps(wf).index(s) > check
        assert s["env"]["GH_TOKEN"] == "${{ github.token }}"
        assert s["env"]["GH_REPO"] == "${{ github.repository }}"
    # close only for data generated after the incident's last failure
    assert closed["env"]["GENERATED_AT_MS"] == "${{ steps.check.outputs.generated_at_ms }}"


def test_publish_failure_opens_incident_in_a_separate_least_privilege_job():
    wf = load(PUBLISH)
    assert set(wf["jobs"]) == {"publish", "incident"}
    job = wf["jobs"]["incident"]
    assert job["needs"] == "publish"
    assert job["if"] == PUBLISH_INCIDENT_IF  # failed or cancelled (e.g. timeout) publish
    assert job["permissions"] == INCIDENT_PERMS
    assert job["concurrency"] == INCIDENT_CONCURRENCY
    assert "environment" not in job
    assert not SECRETS_RE.search(yaml.safe_dump(job))
    (opened,) = [s for s in job["steps"] if "scripts/incident.sh false" in s.get("run", "")]
    assert opened["env"]["GH_TOKEN"] == "${{ github.token }}"
    assert incident_steps(wf, "true") == []  # only the freshness check closes incidents


def test_incident_script_keeps_one_issue_and_creates_label_only_if_absent():
    text = INCIDENT_SH.read_text(encoding="utf-8")
    assert text.startswith("#!/usr/bin/env bash")
    assert "set -euo pipefail" in text
    assert "gh issue list --label incident --state open --json number,createdAt,updatedAt" in text
    assert "--generated-at-ms" in text and "GENERATED_AT_MS" in text
    assert "market_engine incident --healthy" in text
    for cmd in ("gh issue create", "gh issue comment", "gh issue close"):
        assert cmd in text
    assert "gh label list" in text and "gh label create incident" in text
    assert "--force" not in text
    assert not re.search(r"\|\s*grep", text)  # no `gh ... | grep -q` under pipefail
    assert "${{" not in text and "set -x" not in text


def test_readme_has_health_badge():
    readme = (REPO / "README.md").read_text(encoding="utf-8")
    badge = "actions/workflows/health.yml/badge.svg"
    assert f"![health](https://github.com/erenbag/stock-market-game/{badge})" in readme


# --- restore drill --------------------------------------------------------------------


def test_drill_triggers_monthly_and_dispatch_with_commits_back():
    t = triggers(load(DRILL))
    assert set(t) == {"schedule", "workflow_dispatch"}
    (cron,) = [c["cron"] for c in t["schedule"]]
    minute, hour, day, month, weekday = cron.split()
    assert minute.isdigit() and hour.isdigit()  # one fixed time, not every minute
    assert day.isdigit() and int(day) <= 28 and (month, weekday) == ("*", "*")
    inputs = t["workflow_dispatch"]["inputs"]
    assert set(inputs) == {"commits_back"}
    assert str(inputs["commits_back"]["default"]) == "4"


def test_drill_is_read_only_on_main_with_secrets_in_drill_step_only():
    text = DRILL.read_text(encoding="utf-8")
    wf = load(DRILL)
    assert "concurrency" not in wf  # must never replace a pending publish run
    assert list(wf["jobs"]) == ["drill"]
    job = wf["jobs"]["drill"]
    assert "refs/heads/main" in job["if"]
    assert job["permissions"] == {"contents": "read"}
    assert job["environment"]["name"] == "github-pages"
    assert "write" not in yaml.safe_dump(job["permissions"])
    assert "deploy-pages" not in text and "upload-pages-artifact" not in text
    assert not PUSH_RE.search(text) and "SIGNING_KEY" not in text
    with_secrets = [s for s in steps(wf) if SECRETS_RE.search(yaml.safe_dump(s.get("env", {})))]
    assert len(with_secrets) == 1
    assert set(with_secrets[0]["env"]) == {"MARKET_SEED", "STATE_KEY"}
    assert "market_engine drill" in with_secrets[0]["run"]


def test_drill_order_and_state_extraction():
    wf = load(DRILL)
    check = steps(wf)[0]
    assert check["env"]["COMMITS_BACK"] == "${{ inputs.commits_back || '4' }}"
    assert "COMMITS_BACK" in check["run"] and "200" in check["run"]
    (state,) = [s for s in steps(wf) if s.get("with", {}).get("ref") == "engine-state"]
    assert state["with"]["path"] == "state-repo" and state["with"]["fetch-depth"] == 0
    extract = step_index(wf, lambda s: "git -C state-repo show" in s.get("run", ""))
    run = steps(wf)[extract]["run"]
    assert 'HEAD~$COMMITS_BACK:state/engine.state.enc' in run
    assert '> "$RUNNER_TEMP/old-state.enc"' in run  # outside the workspace and live-site
    assert '"HEAD:state/engine.state.enc" > "$RUNNER_TEMP/head-state.enc"' in run
    fetch = step_index(wf, lambda s: "market_engine fetch" in s.get("run", ""))
    drill = step_index(wf, lambda s: "market_engine drill" in s.get("run", ""))
    assert 0 < extract < drill and fetch < drill
    drill_run = steps(wf)[drill]["run"]
    assert '--state "$RUNNER_TEMP/old-state.enc" --site live-site' in drill_run
    assert '--head-state "$RUNNER_TEMP/head-state.enc"' in drill_run


# --- database -------------------------------------------------------------------------


def test_supabase_job_tests_a_local_database_with_a_pinned_cli():
    job = load(CI)["jobs"]["supabase"]
    assert "permissions" not in job  # nothing beyond the read-only top level
    assert "environment" not in job and "if" not in job
    assert not SECRETS_RE.search(yaml.safe_dump(job))
    assert job["env"] == {"SUPABASE_TELEMETRY_DISABLED": "1"}
    runs = [s["run"] for s in job["steps"] if "run" in s]
    # the database only, not the whole stack; one exact version, never "latest"
    assert runs == ["npx --yes supabase@3.8.0 db start", "npx --yes supabase@3.8.0 test db"]
    assert not any(s.get("continue-on-error") for s in job["steps"])


def test_supabase_cli_has_one_version_everywhere():
    files = [
        CI,
        REPO / "supabase/config.toml",
        REPO / "docs/veri-modeli.md",
        *(REPO / "supabase/tests").glob("*.sql"),
    ]
    for f in files:
        versions = re.findall(r"supabase@([^\s`]+)", f.read_text(encoding="utf-8"))
        assert versions and set(versions) == {"3.8.0"}, f.name
