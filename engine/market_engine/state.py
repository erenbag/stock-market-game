"""Market state persistence: canonical JSON, optionally AES-GCM encrypted."""

from __future__ import annotations

import base64
import binascii
import json
import os
from dataclasses import dataclass
from pathlib import Path

from cryptography.exceptions import InvalidTag
from cryptography.hazmat.primitives.ciphers.aead import AESGCM

from market_engine.corporate import DividendEvent
from market_engine.errors import StateError
from market_engine.model import CompanyState
from market_engine.news_v2 import MODELS
from market_engine.simulator import MarketState

MAGIC = b"SMG1"
_NONCE_LEN = 12
# Version 2 added seed_fingerprint; version 1 files are rejected (none were ever deployed).
# Version 3 added news_models. Version 2 is still read: the live state and its backups.
_VERSION = 3
_READABLE = (2, 3)


@dataclass(frozen=True)
class SavedState:
    state: MarketState
    seed_fingerprint: str  # see rng.seed_fingerprint; never the seed itself
    # Switches of the news model the market has passed: (version, from_ms), ascending.
    news_models: tuple[tuple[int, int], ...] = ()


def state_to_bytes(
    state: MarketState, seed_fingerprint: str, news_models: tuple[tuple[int, int], ...]
) -> bytes:
    doc = {
        "version": _VERSION,
        "seed_fingerprint": seed_fingerprint,
        "news_models": [list(row) for row in news_models],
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


def _news_models(rows: object, t_ms: int) -> tuple[tuple[int, int], ...]:
    """Validated switches: known versions, versions and times ascending, all passed."""
    found: list[tuple[int, int]] = []
    if not isinstance(rows, list):
        raise StateError("state file has malformed news_models")
    for row in rows:
        # type(): a bool is an int and 1.0 equals 1
        if not isinstance(row, list) or [type(x) for x in row] != [int, int]:
            raise StateError("state file has malformed news_models")
        version, from_ms = row
        if version not in MODELS:
            raise StateError(f"state file uses the unknown news model {version}")
        if from_ms >= t_ms or (found and (version <= found[-1][0] or from_ms <= found[-1][1])):
            raise StateError("state file has news_models that are not ascending or not passed yet")
        found.append((version, from_ms))
    return tuple(found)


def state_from_bytes(data: bytes) -> SavedState:
    try:
        doc = json.loads(data.decode("utf-8"))
        version = doc["version"]
        if version not in _READABLE:
            raise StateError(
                f"unsupported state version: {version!r} (this code reads {_READABLE})"
            )
        fingerprint = doc["seed_fingerprint"]
        if not isinstance(fingerprint, str) or not fingerprint:
            raise StateError("state file has no seed fingerprint")
        state = MarketState(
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
        models = () if version == 2 else _news_models(doc["news_models"], state.t_ms)
        return SavedState(state, fingerprint, models)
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


def save_state(
    path: str | Path,
    state: MarketState,
    key: bytes | None,
    seed_fingerprint: str,
    news_models: tuple[tuple[int, int], ...],
) -> None:
    data = state_to_bytes(state, seed_fingerprint, news_models)
    blob = data if key is None else encrypt(data, key)
    p = Path(path)
    p.parent.mkdir(parents=True, exist_ok=True)
    tmp = p.with_name(p.name + ".tmp")
    tmp.write_bytes(blob)
    os.replace(tmp, p)


def load_state(path: str | Path, key: bytes | None) -> SavedState:
    blob = Path(path).read_bytes()
    encrypted = blob.startswith(MAGIC)
    if key is None:
        if encrypted:
            raise StateError("state file is encrypted but no key was given")
        return state_from_bytes(blob)
    if not encrypted:
        raise StateError("state file is not encrypted but a key was given")
    return state_from_bytes(decrypt(blob, key))
