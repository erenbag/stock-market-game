"""Policy tests specific to ci.yml (triggers, caching, l10n check, Windows golden job).

Rules shared by every workflow (SHA pinning, permissions, checkout credentials, job
timeouts) live in test_workflows.py and cover ci.yml there.
"""

from workflow_helpers import CI, load, triggers


def _load() -> dict:
    return load(CI)


def _steps(job: str) -> list[dict]:
    return _load()["jobs"][job]["steps"]


def _with(job: str, action: str) -> list[dict]:
    return [s.get("with", {}) for s in _steps(job) if str(s.get("uses", "")).startswith(action + "@")]


def test_required_job_names_unchanged():
    jobs = _load()["jobs"]
    assert "engine" in jobs and "app" in jobs


def test_push_only_on_main_and_pull_request_on_all_branches():
    on = triggers(_load())
    assert on["push"] == {"branches": ["main"]}
    assert "pull_request" in on


def test_pull_request_trigger_has_no_branch_or_path_filter():
    # a path filter would leave required checks pending forever on unrelated PRs
    pr = triggers(_load())["pull_request"] or {}
    assert not set(pr) & {"branches", "branches-ignore", "paths", "paths-ignore"}


def test_pip_cache_keyed_on_engine_pyproject():
    # Only the engine jobs install packages; the app job runs a stdlib-only script,
    # so caching pip there would save an empty (missing) cache directory.
    for job in ("engine", "engine-windows"):
        ws = _with(job, "actions/setup-python")
        assert ws, job
        assert all(w["cache"] == "pip" for w in ws), job
        assert all(w["cache-dependency-path"] == "engine/pyproject.toml" for w in ws), job


def test_flutter_cache_enabled():
    ws = _with("app", "subosito/flutter-action")
    assert ws and all(w["cache"] is True for w in ws)


def test_generated_l10n_checked_after_pub_get():
    steps = _steps("app")
    runs = [s.get("run", "") for s in steps]
    pub_get = runs.index("flutter pub get")
    gen = runs.index("flutter gen-l10n")
    diff = next(i for i, r in enumerate(runs) if "git diff --exit-code" in r)
    assert pub_get < gen < diff < runs.index("flutter analyze")
    # intent-to-add makes new untracked generated files show up in the diff
    assert "git add -N lib/l10n" in runs[diff]
    assert steps[diff]["working-directory"] == "app"


def test_generated_drift_code_and_schema_dump_checked():
    steps = _steps("app")
    runs = [s.get("run", "") for s in steps]
    build = runs.index("dart run build_runner build")
    dump = runs.index(
        "dart run drift_dev schema dump lib/data/ledger/ledger_database.dart drift_schemas/"
    )
    helpers = runs.index(
        "dart run drift_dev schema generate drift_schemas/ test/generated/ledger_schemas/"
    )
    diff = runs.index(
        "git add -N lib/data/ledger drift_schemas test/generated && git diff --exit-code"
    )
    assert (
        runs.index("flutter pub get") < build < dump < helpers < diff < runs.index("flutter analyze")
    )
    assert all(steps[i]["working-directory"] == "app" for i in (build, dump, helpers, diff))


def test_golden_test_runs_on_windows():
    job = _load()["jobs"]["engine-windows"]
    assert job["runs-on"] == "windows-latest"
    runs = [s.get("run", "") for s in job["steps"]]
    assert any(r.startswith("pytest engine/tests/test_golden.py") for r in runs)
    assert not any("--cov" in r for r in runs)


def test_engine_suite_runs_in_parallel_with_the_coverage_gate():
    # loadfile keeps each module's expensive market fixture in one worker
    runs = [s.get("run", "") for s in _steps("engine")]
    suite = next(r for r in runs if r.startswith("pytest engine/tests scripts/tests"))
    assert "-n auto --dist loadfile" in suite
    assert "--cov-fail-under=96" in suite


def test_app_tests_run_with_the_coverage_gate():
    steps = _steps("app")
    runs = [s.get("run", "") for s in steps]
    tests = runs.index("flutter test --coverage")
    gate = runs.index("python scripts/check_dart_coverage.py")
    assert runs.index("flutter analyze") < tests < gate
    assert steps[tests]["working-directory"] == "app"
    assert "working-directory" not in steps[gate]
    # a second, plain run would only cost time
    assert "flutter test" not in runs
