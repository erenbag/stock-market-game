"""Counter-based keyed RNG: every draw is a pure function of (seed, stream, time, k)."""

import hashlib
import math

MIN_SEED_BYTES = 16


def seed_from_text(text: str) -> bytes:
    """Seed bytes from the secret text; surrounding whitespace (e.g. a newline) is ignored."""
    seed = text.strip().encode("utf-8")
    if len(seed) < MIN_SEED_BYTES:
        raise ValueError(f"seed must be at least {MIN_SEED_BYTES} bytes")
    return seed


def seed_fingerprint(seed: bytes) -> str:
    """One-way fingerprint that ties a saved state to its seed without revealing it.

    Only the first 64 bytes are used, the same bytes the Rng uses.
    """
    return hashlib.blake2b(b"smg-seed-fingerprint-v1", key=seed[:64], digest_size=16).hexdigest()


class Rng:
    def __init__(self, seed: bytes) -> None:
        if len(seed) < MIN_SEED_BYTES:
            raise ValueError(f"seed must be at least {MIN_SEED_BYTES} bytes")
        self._key = bytes(seed[:64])

    def uniform(self, stream: str, t_ms: int, k: int = 0) -> float:
        """Uniform draw in the open interval (0, 1)."""
        h = hashlib.blake2b(
            f"{stream}|{t_ms}|{k}".encode(), key=self._key, digest_size=8
        ).digest()
        n = int.from_bytes(h, "big") >> 11
        return (n + 0.5) / 2**53

    def normal(self, stream: str, t_ms: int, k: int = 0) -> float:
        """Standard normal draw (Box-Muller)."""
        u1 = self.uniform(stream, t_ms, 2 * k)
        u2 = self.uniform(stream, t_ms, 2 * k + 1)
        return math.sqrt(-2.0 * math.log(u1)) * math.cos(2.0 * math.pi * u2)
