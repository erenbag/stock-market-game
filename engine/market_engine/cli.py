"""Command line: ``python -m market_engine genesis|advance|verify|fetch|check|incident|drill``.

This is the only module that reads the wall clock (default for ``advance --now``)
and the environment (``MARKET_SEED``, ``STATE_KEY``).
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import time
from collections.abc import Mapping, Sequence
from datetime import UTC, datetime, timedelta
from pathlib import Path

from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

from market_engine.config import load_config
from market_engine.corporate import DAY_MS
from market_engine.drill import DrillMismatch, run_drill
from market_engine.errors import UsageError
from market_engine.fetch import fetch_site
from market_engine.health import incident_action, manifest_generated_at_ms, parse_issues
from market_engine.history import generate_genesis
from market_engine.news import HOUR_MS
from market_engine.news_v2 import genesis_schedule, passed_switches, schedule_for, utc_text
from market_engine.publish import (
    WINDOW_MS,
    PublicData,
    PublishError,
    advance_published,
    ceil_window,
    clear_ticks,
    generate_windows,
    published_end_ms,
    read_previous,
    verify_site,
    write_outputs,
)
from market_engine.rng import seed_fingerprint, seed_from_text
from market_engine.signing import IntegrityError
from market_engine.signing import key_from_text as signing_key_from_text
from market_engine.simulator import live_simulator
from market_engine.state import StateError, key_from_text, load_state, save_state

EXIT_OK = 0
EXIT_USAGE = 2
EXIT_STATE = 3
EXIT_STALE = 4
EXIT_DRILL = 5
_EPOCH = datetime(1970, 1, 1, tzinfo=UTC)


def parse_iso_ms(text: str, name: str) -> int:
    try:
        dt = datetime.fromisoformat(text)
    except ValueError as exc:
        raise UsageError(f"{name}: not an ISO 8601 time: {text!r}") from exc
    if dt.tzinfo is None:
        raise UsageError(f"{name}: time needs a timezone, e.g. 2027-01-01T00:00:00Z")
    return (dt - _EPOCH) // timedelta(milliseconds=1)


def _seed(env: Mapping[str, str]) -> bytes:
    text = env.get("MARKET_SEED", "")
    if not text:
        raise UsageError("environment variable MARKET_SEED is missing or empty")
    try:
        return seed_from_text(text)
    except ValueError as exc:
        raise UsageError(f"environment variable MARKET_SEED is invalid: {exc}") from exc


def _key(env: Mapping[str, str], args: argparse.Namespace, writes: bool = True) -> bytes | None:
    if args.no_encrypt:
        if not args.dev:
            raise UsageError("--no-encrypt is only allowed together with --dev")
        how = "written" if writes else "read"
        print(f"warning: --no-encrypt: state is {how} in plain text (dev only)", file=sys.stderr)
        return None
    text = env.get("STATE_KEY", "")
    if not text:
        raise UsageError("environment variable STATE_KEY is missing or empty")
    try:
        return key_from_text(text)
    except StateError as exc:
        raise UsageError(f"environment variable STATE_KEY is invalid: {exc}") from exc


def _signing_key(env: Mapping[str, str], args: argparse.Namespace) -> Ed25519PrivateKey | None:
    text = env.get("SIGNING_KEY", "")
    if not text:
        if not args.dev:
            raise UsageError("environment variable SIGNING_KEY is missing or empty")
        print("warning: SIGNING_KEY not set: output is written unsigned (dev only)", file=sys.stderr)
        return None
    try:
        return signing_key_from_text(text)
    except UsageError as exc:
        raise UsageError(f"environment variable SIGNING_KEY is invalid: {exc}") from exc


def _parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(prog="python -m market_engine")
    sub = p.add_subparsers(dest="command", required=True)
    for name in ("genesis", "advance"):
        s = sub.add_parser(name)
        s.add_argument("--out", required=True, type=Path, help="output directory")
        s.add_argument("--state", required=True, type=Path, help="state file")
        s.add_argument("--dev", action="store_true", help="allow local-only options")
        s.add_argument("--no-encrypt", action="store_true", help="plain state (needs --dev)")
        if name == "genesis":
            s.add_argument("--launch", required=True, help="launch time, ISO 8601 with zone")
            s.add_argument("--history-days", type=int, default=365)
            s.add_argument("--force", action="store_true", help="overwrite an existing state")
        else:
            s.add_argument("--now", help="current time, ISO 8601 (default: UTC clock)")
    v = sub.add_parser("verify", help="check signature and hashes of a published directory")
    v.add_argument("--out", required=True, type=Path, help="published directory")
    v.add_argument("--public-key", help="base64 Ed25519 public key (default: config)")
    f = sub.add_parser("fetch", help="download and verify the previously published site")
    f.add_argument("--base-url", help="published site address (default: config)")
    f.add_argument("--out", required=True, type=Path, help="empty or missing target directory")
    f.add_argument("--public-key", help="base64 Ed25519 public key (default: config)")
    f.add_argument("--dev", action="store_true", help="allow http://127.0.0.1")
    c = sub.add_parser("check", help="exit 4 if the published manifest is too old")
    c.add_argument("--base-url", help="published site address (default: config)")
    c.add_argument("--max-age-hours", type=float, default=8.0)
    c.add_argument("--now", help="current time, ISO 8601 (default: UTC clock)")
    c.add_argument("--public-key", help="base64 Ed25519 public key (default: config)")
    c.add_argument("--dev", action="store_true", help="allow http://127.0.0.1")
    c.add_argument("--github-output", type=Path, help="append generated_at_ms=N to this file")
    i = sub.add_parser("incident", help="decide what to do with the open incident issue")
    i.add_argument("--healthy", required=True, help="true or false")
    i.add_argument(
        "--open-issues", required=True, type=Path,
        help="gh issue list --json number,createdAt,updatedAt",
    )
    i.add_argument("--generated-at-ms", type=int, help="data time from check (needed to close)")
    d = sub.add_parser("drill", help="regenerate the live tick windows from an old state")
    d.add_argument("--state", required=True, type=Path, help="old (backup) state file")
    d.add_argument("--head-state", type=Path, help="newest state; must be regenerated exactly")
    d.add_argument("--site", required=True, type=Path, help="live site fetched with fetch")
    d.add_argument("--dev", action="store_true", help="allow local-only options")
    d.add_argument("--no-encrypt", action="store_true", help="plain state (needs --dev)")
    return p


def _report(files: list[str], out: Path, started: float) -> None:
    for f in files:
        print(f"{f}\t{(out / f).stat().st_size}")
    print(f"{len(files)} files in {time.monotonic() - started:.1f} s")


def _check_paths(args: argparse.Namespace) -> None:
    if args.state.resolve().is_relative_to(args.out.resolve()):
        raise UsageError(
            f"--state {args.state} is inside --out {args.out}; the output directory is "
            "published, keep the state file outside it (e.g. engine/state/state.json)"
        )


def _genesis(args: argparse.Namespace, env: Mapping[str, str]) -> int:
    started = time.monotonic()
    _check_paths(args)
    launch_ms = parse_iso_ms(args.launch, "--launch")
    if launch_ms % WINDOW_MS != 0:
        raise UsageError("--launch must be aligned to 00/06/12/18 UTC")
    if args.history_days < 1:
        raise UsageError("--history-days must be at least 1")
    seed = _seed(env)
    key = _key(env, args)
    signing_key = _signing_key(env, args)
    if args.state.exists() and not args.force:
        raise UsageError(f"state file {args.state} already exists (use --force to replace it)")
    cfg = load_config()
    schedule = genesis_schedule(launch_ms - args.history_days * DAY_MS)
    sim = live_simulator(seed, schedule)
    genesis = generate_genesis(sim, launch_ms, days=args.history_days)
    data = PublicData.from_genesis(genesis)
    until = ceil_window(launch_ms + cfg.window_hours * HOUR_MS)
    state, windows = generate_windows(sim, genesis.state, until, cfg.tick_seconds * 1000, data)
    clear_ticks(args.out)  # a forced genesis must not keep windows of another market
    files = write_outputs(
        args.out, sim.universe, data, windows, launch_ms, cfg.tick_seconds, signing_key
    )
    switches = passed_switches(schedule, state.t_ms)
    save_state(args.state, state, key, seed_fingerprint(seed), switches)
    _report(files, args.out, started)
    return EXIT_OK


def _check_in_step(manifest: dict, state_t_ms: int, out: Path) -> None:
    """The output must reach at least the state time.

    Output ahead of the state is fine (the windows are regenerated identically), but
    output behind it would leave a gap the state can no longer fill.
    """
    last_end = published_end_ms(manifest)
    if last_end is None or last_end < state_t_ms:
        raise StateError(
            f"--out {out} is behind the state file (output ends at {last_end}, state is at "
            f"{state_t_ms}); the last output was probably not published. Restore the "
            "published output or the matching state before running advance again"
        )


def _advance(args: argparse.Namespace, env: Mapping[str, str]) -> int:
    started = time.monotonic()
    _check_paths(args)
    now_ms = _now_ms(args.now)
    seed = _seed(env)
    key = _key(env, args)
    signing_key = _signing_key(env, args)
    cfg = load_config()
    try:
        saved = load_state(args.state, key)
    except FileNotFoundError as exc:
        raise StateError(f"state file {args.state} not found") from exc
    if saved.seed_fingerprint != seed_fingerprint(seed):
        raise StateError(
            f"MARKET_SEED does not match the seed the state file {args.state} was created "
            "with; use the original MARKET_SEED (or run genesis again)"
        )
    state = saved.state
    if state.t_ms % WINDOW_MS != 0:
        raise StateError("state time is not aligned to a 6-hour window")
    schedule = schedule_for(saved)
    prev = read_previous(args.out)
    _check_in_step(prev.manifest, state.t_ms, args.out)
    published_at = prev.manifest.get("generated_at_ms")
    # Only a time given by hand: the clock may be before the launch genesis was dated to.
    if args.now is not None and type(published_at) is int and now_ms < published_at:
        raise UsageError(
            f"--now {utc_text(now_ms)} is before the last publication ({utc_text(published_at)})"
        )
    sim = live_simulator(seed, schedule)
    until = ceil_window(now_ms + cfg.window_hours * HOUR_MS)
    state, windows = advance_published(
        sim, state, until, cfg.tick_seconds * 1000, prev, args.out
    )
    # Every guard is above this line: nothing has been written yet.
    files = write_outputs(
        args.out, sim.universe, prev.data, windows, now_ms, cfg.tick_seconds, signing_key
    )
    if windows:
        switches = passed_switches(schedule, state.t_ms)
        save_state(args.state, state, key, saved.seed_fingerprint, switches)
    _report(files, args.out, started)
    return EXIT_OK


def _verify(args: argparse.Namespace) -> int:
    public = args.public_key or load_config().data_public_key
    manifest = verify_site(args.out, public)
    print(f"ok: {len(manifest['files'])} files verified")
    return EXIT_OK


def _fetch(args: argparse.Namespace) -> int:
    public = args.public_key or load_config().data_public_key
    manifest = fetch_site(args.base_url or load_config().data_base_url, args.out, public, allow_http=args.dev)
    print(f"ok: {len(manifest['files'])} files fetched and verified")
    return EXIT_OK


def _now_ms(text: str | None) -> int:
    return time.time_ns() // 1_000_000 if text is None else parse_iso_ms(text, "--now")


def _check(args: argparse.Namespace) -> int:
    if not args.max_age_hours > 0:
        raise UsageError("--max-age-hours must be positive")
    now_ms = _now_ms(args.now)
    cfg = load_config()
    generated = manifest_generated_at_ms(
        args.base_url or cfg.data_base_url,
        args.public_key or cfg.data_public_key,
        allow_http=args.dev,
    )
    print(f"generated_at_ms={generated}")
    if args.github_output is not None:
        with args.github_output.open("a", encoding="utf-8", newline="\n") as fh:
            fh.write(f"generated_at_ms={generated}\n")
    age_ms = now_ms - generated
    age_h = age_ms / HOUR_MS
    if age_ms > args.max_age_hours * HOUR_MS:
        print(
            f"error: stale: manifest is {age_h:.2f} h old (limit {args.max_age_hours:g} h)",
            file=sys.stderr,
        )
        return EXIT_STALE
    print(f"ok: fresh: manifest is {age_h:.2f} h old (limit {args.max_age_hours:g} h)")
    return EXIT_OK


def _incident(args: argparse.Namespace) -> int:
    if args.healthy not in ("true", "false"):
        raise UsageError("--healthy must be true or false")
    try:
        raw = json.loads(args.open_issues.read_text(encoding="utf-8"))
    except (OSError, ValueError) as exc:
        raise UsageError(f"--open-issues {args.open_issues} is missing or not JSON") from exc
    issues = parse_issues(raw)
    numbers = [i["number"] for i in issues]
    action = incident_action(issues, args.healthy == "true", args.generated_at_ms)
    targets = {"open": [], "none": [], "comment": numbers[:1], "close": numbers}[action]
    print(" ".join([action, *map(str, targets)]))
    return EXIT_OK


def _drill(args: argparse.Namespace, env: Mapping[str, str]) -> int:
    seed = _seed(env)
    key = _key(env, args, writes=False)
    result = run_drill(args.state, args.site, seed, key, args.head_state)
    print(
        f"ok: compared={len(result.compared)} tick windows identical "
        f"(state at {result.state_t_ms}, windows {result.compared[0]}..{result.compared[-1]})"
    )
    if result.head_t_ms is not None:
        print(f"ok: head state identical (regenerated up to {result.head_t_ms})")
    return EXIT_OK


def main(argv: Sequence[str] | None = None, env: Mapping[str, str] | None = None) -> int:
    env = os.environ if env is None else env
    try:
        args = _parser().parse_args(argv)
    except SystemExit as exc:  # argparse already printed the message
        return EXIT_OK if exc.code == 0 else EXIT_USAGE
    try:
        if args.command == "genesis":
            return _genesis(args, env)
        if args.command == "verify":
            return _verify(args)
        if args.command == "fetch":
            return _fetch(args)
        if args.command == "check":
            return _check(args)
        if args.command == "incident":
            return _incident(args)
        if args.command == "drill":
            return _drill(args, env)
        return _advance(args, env)
    except UsageError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return EXIT_USAGE
    except (StateError, PublishError, IntegrityError) as exc:
        print(f"error: {exc}", file=sys.stderr)
        return EXIT_STATE
    except DrillMismatch as exc:
        print(f"error: drill failed: {exc}", file=sys.stderr)
        return EXIT_DRILL
