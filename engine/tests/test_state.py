import base64
import json
import os
import struct
import time

import pytest
from cryptography.hazmat.primitives.ciphers.aead import AESGCM

from market_engine.corporate import EPOCH_MONDAY_MS
from market_engine.rng import Rng, seed_fingerprint
from market_engine.simulator import Simulator, initial_market_state
from market_engine.state import (
    SavedState,
    StateError,
    decrypt,
    encrypt,
    key_from_text,
    load_state,
    save_state,
    state_from_bytes,
    state_to_bytes,
)
from market_engine.universe import build_universe

U = build_universe()
SEED = b"test-seed-0123456789"
FP = seed_fingerprint(SEED)
DAY = 86_400_000
HOUR = 3_600_000
TICK = 10_000
T0 = EPOCH_MONDAY_MS + 52 * 7 * DAY * 55  # first AKMH dividend ex-time is T0 + 2.25 days
T_END = T0 + 3 * DAY
EX_MS = T0 + 2 * DAY + 6 * HOUR


def _sim():
    return Simulator(U, Rng(SEED), 0.7)


def _bits(x: float) -> bytes:
    return struct.pack(">d", x)


def _assert_states_bit_equal(a, b):
    assert a.t_ms == b.t_ms
    assert a.fund_nav_e4 == b.fund_nav_e4
    assert a.pending_dividends == b.pending_dividends
    assert a.companies.keys() == b.companies.keys()
    for cid, ca in a.companies.items():
        cb = b.companies[cid]
        assert _bits(ca.log_value) == _bits(cb.log_value)
        assert _bits(ca.log_price) == _bits(cb.log_price)
        assert _bits(ca.rumor) == _bits(cb.rumor)


def _advanced_state():
    return _sim().advance(initial_market_state(U, T0), T0 + DAY, 60_000)[0]


def test_roundtrip_exact(tmp_path):
    state = _advanced_state()
    back = state_from_bytes(state_to_bytes(state, FP))
    assert back.seed_fingerprint == FP
    _assert_states_bit_equal(state, back.state)
    assert state_to_bytes(back.state, FP) == state_to_bytes(state, FP)
    key = AESGCM.generate_key(256)
    p = tmp_path / "sub" / "state.bin"
    save_state(p, state, key, FP)
    loaded = load_state(p, key)
    assert loaded == SavedState(loaded.state, FP)
    _assert_states_bit_equal(state, loaded.state)
    p2 = tmp_path / "plain" / "state.json"
    save_state(p2, state, None, FP)
    _assert_states_bit_equal(state, load_state(p2, None).state)


def test_state_stores_fingerprint_not_seed():
    raw = state_to_bytes(_advanced_state(), FP)
    doc = json.loads(raw)
    assert doc["version"] == 2
    assert doc["seed_fingerprint"] == FP
    assert SEED not in raw


def test_old_or_fingerprintless_state_rejected():
    doc = json.loads(state_to_bytes(_advanced_state(), FP))
    doc["version"] = 1
    with pytest.raises(StateError, match="version"):
        state_from_bytes(json.dumps(doc).encode())
    doc["version"] = 2
    del doc["seed_fingerprint"]
    with pytest.raises(StateError):
        state_from_bytes(json.dumps(doc).encode())


def test_encrypted_file_hides_plaintext(tmp_path):
    key = AESGCM.generate_key(256)
    p = tmp_path / "state.bin"
    save_state(p, _advanced_state(), key, FP)
    raw = p.read_bytes()
    assert raw.startswith(b"SMG1")
    assert b"log_value" not in raw


def test_wrong_key_rejected(tmp_path):
    p = tmp_path / "state.bin"
    save_state(p, _advanced_state(), AESGCM.generate_key(256), FP)
    with pytest.raises(StateError):
        load_state(p, AESGCM.generate_key(256))


def test_tampered_file_rejected(tmp_path):
    key = AESGCM.generate_key(256)
    p = tmp_path / "state.bin"
    save_state(p, _advanced_state(), key, FP)
    raw = bytearray(p.read_bytes())
    raw[-5] ^= 0x01
    p.write_bytes(bytes(raw))
    with pytest.raises(StateError):
        load_state(p, key)
    with pytest.raises(StateError):
        decrypt(b"XXXX" + bytes(raw[4:]), key)


def test_bad_key_text_rejected():
    with pytest.raises(StateError):
        key_from_text("not base64 !!")
    with pytest.raises(StateError):
        key_from_text(base64.b64encode(os.urandom(16)).decode())
    key = os.urandom(32)
    assert key_from_text(base64.b64encode(key).decode()) == key


def test_key_presence_mismatch_rejected(tmp_path):
    key = AESGCM.generate_key(256)
    enc = tmp_path / "enc.bin"
    plain = tmp_path / "plain.json"
    state = _advanced_state()
    save_state(enc, state, key, FP)
    save_state(plain, state, None, FP)
    with pytest.raises(StateError):
        load_state(enc, None)
    with pytest.raises(StateError):
        load_state(plain, key)
    assert decrypt(encrypt(b"x", key), key) == b"x"


@pytest.fixture(scope="module")
def run_a():
    t = time.perf_counter()
    result = _sim().advance(initial_market_state(U, T0), T_END, TICK)
    print(f"run A: {time.perf_counter() - t:.1f}s")
    return result


@pytest.mark.parametrize(
    "split",
    [T0 + DAY + HOUR // 2 + 40 * TICK, T0 + DAY + 7 * HOUR, EX_MS - TICK],
    ids=["mid_hour", "on_hour", "one_tick_before_ex"],
)
def test_resume_equals_uninterrupted(run_a, split, tmp_path):
    final_a, out_a = run_a
    assert any(d.company_id == "AKMH" and d.ex_ms == EX_MS for d in out_a.dividends)
    sim = _sim()
    mid, out1 = sim.advance(initial_market_state(U, T0), split, TICK)
    key = AESGCM.generate_key(256)
    p = tmp_path / "state.bin"
    save_state(p, mid, key, FP)
    resumed = load_state(p, key).state
    final_b, out2 = _sim().advance(resumed, T_END, TICK)
    _assert_states_bit_equal(final_a, final_b)
    assert out1.prices + out2.prices == out_a.prices
    assert out1.news + out2.news == out_a.news
    assert out1.earnings + out2.earnings == out_a.earnings
    assert out1.dividends + out2.dividends == out_a.dividends
    assert out1.fund_navs + out2.fund_navs == out_a.fund_navs
