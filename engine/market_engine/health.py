"""Freshness check of the published site and incident issue decisions.

``check`` downloads only ``manifest.json`` and ``manifest.sig``, verifies the signature
over the raw manifest bytes and compares ``generated_at_ms`` with the current time.
``incident_action`` decides what the workflows do with the single open ``incident``
issue; the workflows only execute that decision with ``gh``.
"""

from __future__ import annotations

import base64
import binascii
import json
from collections.abc import Callable, Sequence
from typing import Literal

from market_engine.errors import UsageError
from market_engine.fetch import _OPENER, MAX_BYTES, _check_url, _get, _sleep
from market_engine.publish import MANIFEST, SIGNATURE
from market_engine.signing import IntegrityError, parse_public_key, verify

Action = Literal["open", "comment", "close", "none"]


def manifest_age_ms(
    base_url: str,
    public_text: str,
    now_ms: int,
    *,
    opener: Callable = _OPENER.open,
    timeout_s: float = 30,
    retries: int = 3,
    sleep: Callable[[float], None] | None = None,
    allow_http: bool = False,
) -> int:
    """Age of the published, correctly signed manifest at ``now_ms`` (may be negative)."""
    base = _check_url(base_url, allow_http)
    parse_public_key(public_text)  # configuration errors (UsageError) first
    sleep = sleep or (lambda seconds: _sleep(seconds))
    manifest_bytes = _get(base + MANIFEST, opener, timeout_s, retries, sleep, MAX_BYTES)
    sig_bytes = _get(base + SIGNATURE, opener, timeout_s, retries, sleep, MAX_BYTES)
    try:
        sig = base64.b64decode(sig_bytes.strip(), validate=True)
    except (binascii.Error, ValueError) as exc:
        raise IntegrityError("manifest signature is unreadable") from exc
    verify(manifest_bytes, sig, public_text)  # before the manifest is parsed
    try:
        generated = json.loads(manifest_bytes.decode("utf-8"))["generated_at_ms"]
    except (ValueError, KeyError, TypeError) as exc:
        raise IntegrityError("manifest has no generated_at_ms") from exc
    if not isinstance(generated, int) or isinstance(generated, bool):
        raise IntegrityError("manifest generated_at_ms is not an integer")
    return now_ms - generated


def incident_action(open_issues: Sequence[dict], healthy: bool) -> Action:
    """Keep at most one open incident: open it, comment on it, or close it."""
    if healthy:
        return "close" if open_issues else "none"
    return "comment" if open_issues else "open"


def issue_numbers(raw: object) -> list[int]:
    """Validate ``gh issue list --json number`` output; returns the numbers, ascending."""
    if not isinstance(raw, list):
        raise UsageError("open issue list must be a JSON array")
    numbers = []
    for item in raw:
        number = item.get("number") if isinstance(item, dict) else None
        if not isinstance(number, int) or isinstance(number, bool) or number < 1:
            raise UsageError("open issue list entries need a positive integer 'number'")
        numbers.append(number)
    return sorted(numbers)
