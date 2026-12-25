"""Restore drill: regenerate the live tick windows from an old (backup) state.

The backup of the market is the commit history of the ``engine-state`` branch. The
drill proves that such a backup still restores the market: starting from the old
state it regenerates every tick window the live site also lists and compares the
files byte for byte. Only tick windows are compared; candles, news and the other
files are derived from earlier publications and the ticks. With a HEAD state (the
newest engine-state commit) the drill also regenerates the state up to HEAD's time and
compares the canonical serialized state (not the ciphertext, which uses a random nonce).

The drill runs entirely in memory: it never writes a file and never signs anything,
so it needs ``MARKET_SEED`` and ``STATE_KEY`` but no signing key. The site directory
should come from ``fetch`` (which verifies signature and hashes); the drill itself only
reads it.
"""

from __future__ import annotations

import json
from dataclasses import dataclass
from pathlib import Path

from market_engine.config import load_config
from market_engine.news_v2 import passed_switches, schedule_for
from market_engine.publish import (
    MANIFEST,
    WINDOW_MS,
    PublicData,
    PublishError,
    generate_windows,
    tick_bytes,
    tick_path,
)
from market_engine.rng import seed_fingerprint
from market_engine.simulator import live_simulator
from market_engine.state import SavedState, StateError, load_state, state_to_bytes


class DrillMismatch(Exception):
    """The old state does not regenerate the live windows (exit 5)."""


@dataclass(frozen=True)
class DrillResult:
    state_t_ms: int
    compared: list[int]  # start_ms of the identical windows
    head_t_ms: int | None = None  # HEAD state time, when it was checked


def _live_starts(site_dir: Path) -> list[int]:
    try:
        manifest = json.loads((site_dir / MANIFEST).read_bytes().decode("utf-8"))
        starts = [w["start_ms"] for w in manifest["windows"]]
    except (OSError, ValueError, KeyError, TypeError) as exc:
        raise PublishError(f"live site in {site_dir} has no readable manifest: {exc}") from exc
    if not all(isinstance(s, int) and not isinstance(s, bool) and s >= 0 for s in starts):
        raise PublishError(f"live site in {site_dir} lists a malformed window")
    return sorted(set(starts))


def _load(path: Path, seed: bytes, key: bytes | None) -> SavedState:
    try:
        saved = load_state(path, key)
    except FileNotFoundError as exc:
        raise StateError(f"state file {path} not found") from exc
    if saved.seed_fingerprint != seed_fingerprint(seed):
        raise StateError(f"MARKET_SEED does not match the seed the state file {path} was created with")
    return saved


def run_drill(
    state_path: Path,
    site_dir: Path,
    seed: bytes,
    key: bytes | None,
    head_path: Path | None = None,
) -> DrillResult:
    site_dir = Path(site_dir)
    saved = _load(state_path, seed, key)
    state = saved.state
    head = None if head_path is None else _load(head_path, seed, key)
    if head is not None and head.state.t_ms < state.t_ms:
        raise StateError(
            f"HEAD state {head_path} ({head.state.t_ms}) is older than the old state "
            f"{state_path} ({state.t_ms}); pass them the other way round"
        )
    if state.t_ms % WINDOW_MS != 0:
        raise StateError("state time is not aligned to a 6-hour window")
    schedule = schedule_for(saved)
    if head is not None:
        schedule_for(head)  # refuses a HEAD that an old commit carried past a switch
    live = _live_starts(site_dir)
    common = [s for s in live if s >= state.t_ms]
    if not common:
        raise DrillMismatch(
            f"no common tick window: the state is at {state.t_ms}, the live windows start "
            f"at {live[0] if live else None}..{live[-1] if live else None}; pick an older state"
        )
    cfg = load_config()
    sim = live_simulator(seed, schedule)
    step_ms = cfg.tick_seconds * 1000
    windows = []
    if head is not None:
        state, part = generate_windows(sim, state, head.state.t_ms, step_ms, PublicData())
        windows += part
        switches = passed_switches(schedule, state.t_ms)
        if state_to_bytes(state, saved.seed_fingerprint, switches) != state_to_bytes(
            head.state, head.seed_fingerprint, head.news_models
        ):
            raise DrillMismatch(
                f"the state regenerated up to {head.state.t_ms} differs from the HEAD state"
            )
    if state.t_ms < common[-1] + WINDOW_MS:
        _, part = generate_windows(sim, state, common[-1] + WINDOW_MS, step_ms, PublicData())
        windows += part
    regenerated = {w.start_ms: w for w in windows}
    differing = []
    for start in common:
        try:
            live_bytes = (site_dir / tick_path(start)).read_bytes()
        except OSError:
            live_bytes = None
        if start not in regenerated or tick_bytes(sim.universe, regenerated[start]) != live_bytes:
            differing.append(start)
    if differing:
        raise DrillMismatch(
            f"{len(differing)} of {len(common)} tick windows differ from the live site "
            f"(start_ms: {differing})"
        )
    return DrillResult(saved.state.t_ms, common, None if head is None else head.state.t_ms)
