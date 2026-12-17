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

# SHA-256 of every other published file (the manifest is derived from these). When daily candles
# moved to the market day (21:00 UTC) only ``candles/1d.json.gz`` changed (it was
# afffc13b9dac894de06d654d59c57c32d3dc2d8fd661a189baae2f0dc87e04fd); the rest are unchanged.
GOLDEN_FILE_SHA256 = {
    "candles/1d.json.gz": "17ba8d6f0d379853d491524c7dab9b5b43f73d1af3a6e2c2da6a067970972535",
    "candles/1h.json.gz": "fcde36dfc99b1a31df19d387e82b487ac2c8ff38f806309bac901cc567763cd1",
    "candles/1m.json.gz": "2ede871d8cb1936c0da1a59ca283f653be6aa629e407f5397faa323f23bec743",
    "corporate.json": "4e4302c9b083d61b0bf95cb170231ec1e21a396d6726c07db935a5bdba7028db",
    "funds.json": "eb22a7c556e1d836944afc124bb79baf9a02fe8766e26d85673019782aaba895",
    "news.json": "f93fc11acf4110703242bb11c34b8df13524f59c0fee02b72ed57f150938d1e9",
    "universe.json": "8bde75f3342c3a3a606335ae11781dbce0a403245a89b13ca21a0b0c7acc7150",
}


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
    files = {
        p.relative_to(tmp_path).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
        for p in tmp_path.rglob("*")
        if p.is_file() and p.name != "manifest.json" and p.parent.name != "ticks"
    }
    if os.environ.get("GOLDEN_PRINT"):
        print(f"\nGOLDEN_FILE_SHA256 = {files!r}")
    assert files == GOLDEN_FILE_SHA256
