import statistics

import pytest

from market_engine.rng import Rng, seed_fingerprint, seed_from_text

SEED = b"0123456789abcdef"


def test_same_inputs_same_output():
    assert Rng(SEED).uniform("a", 5) == Rng(SEED).uniform("a", 5)


def test_streams_are_independent():
    r = Rng(SEED)
    assert r.uniform("a", 5) != r.uniform("b", 5)


def test_seed_changes_output():
    assert Rng(SEED).uniform("a", 5) != Rng(b"fedcba9876543210").uniform("a", 5)


def test_uniform_range_and_mean():
    r = Rng(SEED)
    xs = [r.uniform("u", i) for i in range(10_000)]
    assert all(0.0 < x < 1.0 for x in xs)
    assert abs(statistics.fmean(xs) - 0.5) < 0.01


def test_normal_moments():
    r = Rng(SEED)
    xs = [r.normal("n", i) for i in range(20_000)]
    assert abs(statistics.fmean(xs)) < 0.03
    assert abs(statistics.pstdev(xs) - 1.0) < 0.03


def test_short_seed_rejected():
    with pytest.raises(ValueError):
        Rng(b"short")
    with pytest.raises(ValueError):
        seed_from_text("short")


def test_seed_from_text():
    assert seed_from_text("0123456789abcdef") == SEED


def test_seed_from_text_strips_whitespace():
    assert seed_from_text("0123456789abcdef\n") == SEED
    assert seed_from_text("  0123456789abcdef\r\n") == SEED
    with pytest.raises(ValueError):
        seed_from_text("   short    \n")


def test_seed_fingerprint():
    fp = seed_fingerprint(SEED)
    assert fp == seed_fingerprint(b"0123456789abcdef")
    assert len(fp) == 32 and int(fp, 16) >= 0
    assert fp != seed_fingerprint(b"fedcba9876543210")
    assert SEED.hex() not in fp and "0123456789abcdef" not in fp


def test_golden_values():
    r = Rng(b"golden-seed-0001")
    assert round(r.uniform("p|BLKS", 0), 12) == 0.225547516667
    assert round(r.normal("p|BLKS", 10000), 12) == -0.010867821275
