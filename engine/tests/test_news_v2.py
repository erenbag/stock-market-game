from itertools import pairwise

import pytest

from market_engine.news_v2 import Effect

START_MS = 1_798_761_600_000
MINUTE_MS = 60_000
DAY_MS = 86_400_000


def _effect(shape, duration_ms):
    return Effect(START_MS, START_MS + duration_ms, mean=0.01, sd=0.02, shape=shape)


@pytest.mark.parametrize(
    ("minute", "share"),
    [
        (-1, 0.0),
        (0, 0.0),
        (1, 0.129481),
        (5, 0.500122),
        (10, 0.750183),
        (30, 0.984615),
        (60, 1.0),
        (90, 1.0),
    ],
)
def test_decay_part(minute, share):
    effect = _effect("decay", 60 * MINUTE_MS)
    assert effect.part(START_MS + minute * MINUTE_MS) == pytest.approx(share, abs=1e-6)


@pytest.mark.parametrize(
    ("day", "share"), [(-1, 0.0), (0, 0.0), (7, 0.333333), (21, 1.0), (30, 1.0)]
)
def test_linear_part(day, share):
    effect = _effect("linear", 21 * DAY_MS)
    assert effect.part(START_MS + day * DAY_MS) == pytest.approx(share, abs=1e-6)


@pytest.mark.parametrize("shape", ["linear", "decay"])
def test_part_is_exact_at_the_ends_and_never_decreases(shape):
    effect = _effect(shape, 60 * MINUTE_MS)
    shares = [effect.part(START_MS + s * 1000) for s in range(-10, 3611, 10)]
    assert shares[:2] == [0.0, 0.0]
    assert shares[-2:] == [1.0, 1.0]
    # Strictly rising inside the window: no 10 second tick has a negative variance share.
    inside = shares[1:-1]
    assert all(a < b for a, b in pairwise(inside))


@pytest.mark.parametrize("shape", ["linear", "decay"])
def test_zero_duration_is_complete_at_its_moment(shape):
    effect = _effect(shape, 0)
    assert effect.part(START_MS - 1) == 0.0
    assert effect.part(START_MS) == 1.0
    assert effect.part(START_MS + 1) == 1.0


def test_effect_moves_the_value_unless_told_otherwise():
    assert _effect("linear", MINUTE_MS).price_only is False


def test_effect_rejects_an_unknown_shape():
    with pytest.raises(ValueError, match="shape"):
        _effect("cubic", MINUTE_MS)


def test_effect_rejects_an_end_before_its_start():
    with pytest.raises(ValueError, match="end"):
        _effect("linear", -1)
