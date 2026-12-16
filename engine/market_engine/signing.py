"""Ed25519 signing of the published manifest.

Keys travel as base64 text of the raw 32 bytes. Error messages never contain key
material or the offending input.
"""

from __future__ import annotations

import base64
import binascii

from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric.ed25519 import (
    Ed25519PrivateKey,
    Ed25519PublicKey,
)

from market_engine.errors import UsageError

SIGNATURE_LEN = 64


class IntegrityError(Exception):
    """Published files do not match their signature or hashes (exit 3)."""


def key_from_text(text: str) -> Ed25519PrivateKey:
    try:
        raw = base64.b64decode(text.strip(), validate=True)
    except (binascii.Error, ValueError) as exc:
        raise UsageError("signing key is not valid base64") from exc
    if len(raw) != 32:
        raise UsageError("signing key must decode to exactly 32 bytes")
    return Ed25519PrivateKey.from_private_bytes(raw)


def public_key_text(private: Ed25519PrivateKey) -> str:
    raw = private.public_key().public_bytes(
        serialization.Encoding.Raw, serialization.PublicFormat.Raw
    )
    return base64.b64encode(raw).decode("ascii")


def sign(data: bytes, private: Ed25519PrivateKey) -> bytes:
    return private.sign(data)


def _small_order_encodings() -> frozenset[bytes]:
    """All 8 torsion points, with both sign bits and non-canonical (y >= p) forms."""
    p = 2**255 - 19
    ys = [0, 1, p - 1]  # orders 4, 1, 2
    for le in (  # the two y values of the order-8 points (little-endian)
        "c7176a703d4dd84fba3c0b760d10670f2a2053fa2c39ccc64ec7fd7792ac037a",
        "26e8958fc2b227b045c3f489f2ef98f0d5dfac05d3c63339b13802886d53fc05",
    ):
        ys.append(int.from_bytes(bytes.fromhex(le), "little") & (2**255 - 1))
    return frozenset(
        (y | (sign << 255)).to_bytes(32, "little")
        for base in ys
        for y in (base, base + p)
        if y < 2**255
        for sign in (0, 1)
    )


_SMALL_ORDER = _small_order_encodings()


def parse_public_key(public_text: str) -> Ed25519PublicKey:
    """Decode a public key; refuse malformed and small-order keys (UsageError).

    A small-order key (e.g. the all-zero placeholder in config) lets anyone forge
    signatures, so it must never be accepted for verification.
    """
    try:
        raw = base64.b64decode(public_text.strip(), validate=True)
        if len(raw) != 32:
            raise ValueError("length")
        key = Ed25519PublicKey.from_public_bytes(raw)
    except (binascii.Error, ValueError) as exc:
        raise UsageError("public key is not configured or invalid") from exc
    if raw in _SMALL_ORDER:
        raise UsageError("public key is not configured or invalid (small-order key)")
    return key


def verify(data: bytes, sig: bytes, public_text: str) -> None:
    public = parse_public_key(public_text)
    if len(sig) != SIGNATURE_LEN:
        raise IntegrityError("signature has the wrong length")
    try:
        public.verify(sig, data)
    except InvalidSignature as exc:
        raise IntegrityError("signature does not match the data") from exc
