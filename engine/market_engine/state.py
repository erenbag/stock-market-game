"""Market state persistence: canonical JSON, optionally AES-GCM encrypted."""

from __future__ import annotations

import base64
import binascii
import json
import os
from pathlib import Path

from cryptography.exceptions import InvalidTag
from cryptography.hazmat.primitives.ciphers.aead import AESGCM

from market_engine.corporate import DividendEvent
from market_engine.model import CompanyState
from market_engine.simulator import MarketState

MAGIC = b"SMG1"
_NONCE_LEN = 12
_VERSION = 1


class StateError(ValueError):
    """The saved state or its key is unusable."""


def state_to_bytes(state: MarketState) -> bytes:
    doc = {
        "version": _VERSION,
        "t_ms": state.t_ms,
        "companies": {
            cid: {"log_value": c.log_value, "log_price": c.log_price, "rumor": c.rumor}
            for cid, c in state.companies.items()
        },
        "fund_nav_e4": dict(state.fund_nav_e4),
        "pending_dividends": [
            {
                "company_id": d.company_id,
                "announce_ms": d.announce_ms,
                "ex_ms": d.ex_ms,
                "amount_per_share_kurus": d.amount_per_share_kurus,
            }
            for d in state.pending_dividends
        ],
    }
    return json.dumps(doc, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode()


def state_from_bytes(data: bytes) -> MarketState:
    try:
        doc = json.loads(data.decode("utf-8"))
        if doc["version"] != _VERSION:
            raise StateError(f"unsupported state version: {doc['version']!r}")
        return MarketState(
            t_ms=int(doc["t_ms"]),
            companies={
                cid: CompanyState(
                    float(c["log_value"]), float(c["log_price"]), float(c["rumor"])
                )
                for cid, c in doc["companies"].items()
            },
            fund_nav_e4={fid: int(v) for fid, v in doc["fund_nav_e4"].items()},
            pending_dividends=tuple(
                DividendEvent(
                    d["company_id"],
                    int(d["announce_ms"]),
                    int(d["ex_ms"]),
                    int(d["amount_per_share_kurus"]),
                )
                for d in doc["pending_dividends"]
            ),
        )
    except StateError:
        raise
    except (ValueError, KeyError, TypeError, AttributeError) as exc:
        raise StateError(f"state file is corrupted: {exc}") from exc


def key_from_text(b64: str) -> bytes:
    try:
        key = base64.b64decode(b64.strip(), validate=True)
    except (binascii.Error, ValueError) as exc:
        raise StateError("state key is not valid base64") from exc
    if len(key) != 32:
        raise StateError("state key must decode to exactly 32 bytes")
    return key


def encrypt(data: bytes, key: bytes) -> bytes:
    nonce = os.urandom(_NONCE_LEN)
    return MAGIC + nonce + AESGCM(key).encrypt(nonce, data, MAGIC)


def decrypt(blob: bytes, key: bytes) -> bytes:
    if len(blob) < len(MAGIC) + _NONCE_LEN + 16 or not blob.startswith(MAGIC):
        raise StateError("not an encrypted state file")
    nonce = blob[len(MAGIC) : len(MAGIC) + _NONCE_LEN]
    try:
        return AESGCM(key).decrypt(nonce, blob[len(MAGIC) + _NONCE_LEN :], MAGIC)
    except (InvalidTag, ValueError) as exc:
        raise StateError("wrong state key or tampered state file") from exc


def save_state(path: str | Path, state: MarketState, key: bytes | None) -> None:
    data = state_to_bytes(state)
    blob = data if key is None else encrypt(data, key)
    p = Path(path)
    p.parent.mkdir(parents=True, exist_ok=True)
    tmp = p.with_name(p.name + ".tmp")
    tmp.write_bytes(blob)
    os.replace(tmp, p)


def load_state(path: str | Path, key: bytes | None) -> MarketState:
    blob = Path(path).read_bytes()
    encrypted = blob.startswith(MAGIC)
    if key is None:
        if encrypted:
            raise StateError("state file is encrypted but no key was given")
        return state_from_bytes(blob)
    if not encrypted:
        raise StateError("state file is not encrypted but a key was given")
    return state_from_bytes(decrypt(blob, key))
