"""Freshness check of the published site and incident issue decisions.

``check`` downloads only ``manifest.json`` and ``manifest.sig``, verifies the signature
over the raw manifest bytes and compares ``generated_at_ms`` with the current time.
``incident_action`` decides what the workflows do with the single open ``incident``
issue; the workflows only execute that decision with ``gh``. An incident is closed only
by data generated after its last failure (its ``createdAt``/``updatedAt``; every
"still failing" comment moves ``updatedAt``), so fresh-but-old data cannot close an
incident a failing publish has just opened.
"""

from __future__ import annotations

import base64
import binascii
import json
from collections.abc import Callable, Sequence
from datetime import UTC, datetime, timedelta
from typing import Literal

from market_engine.errors import UsageError
from market_engine.fetch import _OPENER, MAX_BYTES, _check_url, _get, _sleep
from market_engine.publish import MANIFEST, SIGNATURE
from market_engine.signing import IntegrityError, parse_public_key, verify

Action = Literal["open", "comment", "close", "none"]


def manifest_generated_at_ms(
    base_url: str,
    public_text: str,
    *,
    opener: Callable = _OPENER.open,
    timeout_s: float = 30,
    retries: int = 3,
    sleep: Callable[[float], None] | None = None,
    allow_http: bool = False,
) -> int:
    """``generated_at_ms`` of the published, correctly signed manifest."""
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
    return generated


_EPOCH = datetime(1970, 1, 1, tzinfo=UTC)


def _iso_ms(value: object) -> int:
    if not isinstance(value, str):
        raise UsageError("issue times must be ISO 8601 strings")
    try:
        dt = datetime.fromisoformat(value)
    except ValueError as exc:
        raise UsageError(f"issue time is not ISO 8601: {value!r}") from exc
    if dt.tzinfo is None:
        raise UsageError(f"issue time has no timezone: {value!r}")
    return (dt - _EPOCH) // timedelta(milliseconds=1)


def parse_issues(raw: object) -> list[dict]:
    """Validate ``gh issue list --json number,createdAt,updatedAt``; sorted by number."""
    if not isinstance(raw, list):
        raise UsageError("open issue list must be a JSON array")
    issues = []
    for item in raw:
        number = item.get("number") if isinstance(item, dict) else None
        if not isinstance(number, int) or isinstance(number, bool) or number < 1:
            raise UsageError("open issue list entries need a positive integer 'number'")
        if "createdAt" not in item or "updatedAt" not in item:
            raise UsageError("open issue list entries need 'createdAt' and 'updatedAt'")
        _iso_ms(item["createdAt"])
        _iso_ms(item["updatedAt"])
        issues.append(item)
    return sorted(issues, key=lambda i: i["number"])


def last_failure_ms(issue: dict) -> int:
    return max(_iso_ms(issue["createdAt"]), _iso_ms(issue["updatedAt"]))


def incident_action(
    open_issues: Sequence[dict], healthy: bool, generated_at_ms: int | None = None
) -> Action:
    """Keep at most one open incident: open it, comment on it, or close it.

    Unhealthy: comment on the open incident, open one only if none is open. Healthy:
    close only when the data was generated after the last failure of every open
    incident; otherwise (or when the data time is unknown) leave them open.
    """
    if not healthy:
        return "comment" if open_issues else "open"
    if not open_issues or generated_at_ms is None:
        return "none"
    latest = max(last_failure_ms(i) for i in open_issues)
    return "close" if generated_at_ms > latest else "none"
