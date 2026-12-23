"""New news model: effects that run on after a news item.

An effect is a pure function of time. The simulator turns the share reached at
two moments into the mean and variance of the step between them.
"""

from __future__ import annotations

from dataclasses import dataclass

_DECAY_HALFLIFE_MS = 5 * 60_000
_SHAPES = ("linear", "decay")


@dataclass(frozen=True)
class Effect:
    """Log price contribution spread over ``(start_ms, end_ms]``."""

    start_ms: int
    end_ms: int
    mean: float
    sd: float
    shape: str  # "linear" | "decay"
    price_only: bool = False

    def __post_init__(self) -> None:
        if self.shape not in _SHAPES:
            raise ValueError(f"unknown effect shape: {self.shape!r}")
        if self.end_ms < self.start_ms:
            raise ValueError("effect end is before its start")

    def part(self, t_ms: int) -> float:
        """Share of the effect reached at ``t_ms``: 0 up to the start, 1 from the end on.

        An effect without duration is complete at its own moment.
        """
        if t_ms >= self.end_ms:
            return 1.0
        if t_ms <= self.start_ms:
            return 0.0
        elapsed = t_ms - self.start_ms
        duration = self.end_ms - self.start_ms
        if self.shape == "linear":
            return elapsed / duration
        return (1 - 0.5 ** (elapsed / _DECAY_HALFLIFE_MS)) / (
            1 - 0.5 ** (duration / _DECAY_HALFLIFE_MS)
        )
