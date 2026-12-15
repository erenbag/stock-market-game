"""Golden test: pins the exact output of a short genesis and its first tick window.

Any change to the RNG streams, the price model, events or the file format changes these
values. If a change is intentional, regenerate the constants by running this file with
``GOLDEN_PRINT=1`` (prints the new values) and paste them below; say so in the commit.
"""

import gzip
import hashlib
import json
import os

from market_engine.history import generate_genesis
from market_engine.publish import PublicData, generate_windows, tick_path, write_outputs
from market_engine.rng import Rng
from market_engine.simulator import Simulator
from market_engine.universe import build_universe

GOLDEN_SEED = b"golden-throwaway-seed-0001"  # throwaway, not a real market seed
LAUNCH = 1_798_761_600_000  # 2027-01-01T00:00Z
WINDOW = 6 * 3_600_000
STEP_MS = 10_000
SIGNAL_ACCURACY = 0.7

GOLDEN_TICK_SHA256 = "7d756659c8299ed2a71cd1711a7133bb722d6310d9b2f7d4b825b64271205180"
GOLDEN_BLKS_FIRST_100 = [
    8744, 8748, 8758, 8760, 8756, 8752, 8747, 8746, 8739, 8743,
    8747, 8754, 8759, 8755, 8756, 8761, 8761, 8759, 8746, 8747,
    8750, 8750, 8758, 8760, 8761, 8769, 8762, 8763, 8764, 8763,
    8765, 8757, 8755, 8753, 8760, 8762, 8765, 8759, 8755, 8761,
    8758, 8760, 8751, 8758, 8754, 8743, 8758, 8760, 8764, 8770,
    8768, 8775, 8773, 8774, 8777, 8768, 8772, 8775, 8776, 8775,
    8776, 8784, 8795, 8791, 8794, 8797, 8793, 8789, 8786, 8787,
    8793, 8787, 8776, 8779, 8786, 8785, 8785, 8795, 8804, 8805,
    8802, 8801, 8801, 8795, 8796, 8799, 8801, 8800, 8804, 8805,
    8805, 8804, 8811, 8812, 8814, 8814, 8816, 8811, 8805, 8804,
]


def test_golden_genesis_and_first_window(tmp_path):
    u = build_universe()
    sim = Simulator(u, Rng(GOLDEN_SEED), SIGNAL_ACCURACY)
    genesis = generate_genesis(sim, LAUNCH, days=2)
    data = PublicData.from_genesis(genesis)
    _, windows = generate_windows(sim, genesis.state, LAUNCH + WINDOW, STEP_MS, data)
    write_outputs(tmp_path, u, data, windows, LAUNCH, STEP_MS // 1000)
    raw = (tmp_path / tick_path(LAUNCH)).read_bytes()
    sha = hashlib.sha256(raw).hexdigest()
    blks = json.loads(gzip.decompress(raw))["prices"]["BLKS"][:100]
    if os.environ.get("GOLDEN_PRINT"):
        print(f"\nGOLDEN_TICK_SHA256 = {sha!r}\nGOLDEN_BLKS_FIRST_100 = {blks!r}")
    assert len(windows) == 1
    assert blks == GOLDEN_BLKS_FIRST_100
    assert sha == GOLDEN_TICK_SHA256
