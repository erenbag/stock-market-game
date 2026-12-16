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


def verify(data: bytes, sig: bytes, public_text: str) -> None:
    try:
        raw = base64.b64decode(public_text.strip(), validate=True)
        if len(raw) != 32:
            raise ValueError("length")
        public = Ed25519PublicKey.from_public_bytes(raw)
    except (binascii.Error, ValueError) as exc:
        raise IntegrityError("public key is not valid base64 of 32 bytes") from exc
    if len(sig) != SIGNATURE_LEN:
        raise IntegrityError("signature has the wrong length")
    try:
        public.verify(sig, data)
    except InvalidSignature as exc:
        raise IntegrityError("signature does not match the data") from exc
