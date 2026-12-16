"""Restore drill: regenerate the live tick windows from an old (backup) state.

The backup of the market is the commit history of the ``engine-state`` branch. The
drill proves that such a backup still restores the market: starting from the old
state it regenerates every tick window the live site also lists and compares the
files byte for byte. Only tick windows are compared; candles, news and the other
files are derived from earlier publications and the ticks.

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
from market_engine.publish import (
    MANIFEST,
    WINDOW_MS,
    PublicData,
    PublishError,
    generate_windows,
    tick_bytes,
    tick_path,
)
from market_engine.rng import Rng, seed_fingerprint
from market_engine.simulator import Simulator
from market_engine.state import StateError, load_state
from market_engine.universe import build_universe


class DrillMismatch(Exception):
    """The old state does not regenerate the live windows (exit 5)."""


@dataclass(frozen=True)
class DrillResult:
    state_t_ms: int
    compared: list[int]  # start_ms of the identical windows


def _live_starts(site_dir: Path) -> list[int]:
    try:
        manifest = json.loads((site_dir / MANIFEST).read_bytes().decode("utf-8"))
        starts = [w["start_ms"] for w in manifest["windows"]]
    except (OSError, ValueError, KeyError, TypeError) as exc:
        raise PublishError(f"live site in {site_dir} has no readable manifest: {exc}") from exc
    if not all(isinstance(s, int) and not isinstance(s, bool) and s >= 0 for s in starts):
        raise PublishError(f"live site in {site_dir} lists a malformed window")
    return sorted(set(starts))


def run_drill(state_path: Path, site_dir: Path, seed: bytes, key: bytes | None) -> DrillResult:
    site_dir = Path(site_dir)
    try:
        saved = load_state(state_path, key)
    except FileNotFoundError as exc:
        raise StateError(f"state file {state_path} not found") from exc
    if saved.seed_fingerprint != seed_fingerprint(seed):
        raise StateError(
            f"MARKET_SEED does not match the seed the state file {state_path} was created with"
        )
    state = saved.state
    if state.t_ms % WINDOW_MS != 0:
        raise StateError("state time is not aligned to a 6-hour window")
    live = _live_starts(site_dir)
    common = [s for s in live if s >= state.t_ms]
    if not common:
        raise DrillMismatch(
            f"no common tick window: the state is at {state.t_ms}, the live windows start "
            f"at {live[0] if live else None}..{live[-1] if live else None}; pick an older state"
        )
    cfg = load_config()
    universe = build_universe()
    sim = Simulator(universe, Rng(seed), cfg.signal_accuracy)
    _, windows = generate_windows(
        sim, state, common[-1] + WINDOW_MS, cfg.tick_seconds * 1000, PublicData()
    )
    regenerated = {w.start_ms: w for w in windows}
    differing = []
    for start in common:
        try:
            live_bytes = (site_dir / tick_path(start)).read_bytes()
        except OSError:
            live_bytes = None
        if start not in regenerated or tick_bytes(universe, regenerated[start]) != live_bytes:
            differing.append(start)
    if differing:
        raise DrillMismatch(
            f"{len(differing)} of {len(common)} tick windows differ from the live site "
            f"(start_ms: {differing})"
        )
    return DrillResult(state.t_ms, common)
