"""Download and verify the previously published site (``fetch``).

Invariant: ``write_outputs`` signs whatever tick files are on disk, so tampered data in
the output directory would be laundered into a valid signature by the next ``advance``.
The only supported flow is therefore ``fetch`` (which verifies signature and hashes)
followed by ``advance``. ``fetch`` never leaves a partial or unverified directory behind.
"""

from __future__ import annotations

import base64
import binascii
import http.client
import json
import shutil
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
from collections.abc import Callable
from pathlib import Path

from market_engine.errors import UsageError
from market_engine.publish import MANIFEST, SIGNATURE, PublishError, _allowed_path, verify_site
from market_engine.signing import IntegrityError, parse_public_key, verify

USER_AGENT = "stock-market-game-engine"
MAX_BYTES = 50 * 1024 * 1024
_RETRY_STATUS = frozenset({408, 429})
_LOOPBACK = frozenset({"127.0.0.1", "localhost", "::1"})


class FetchError(PublishError):
    """The previous publication could not be downloaded (network, HTTP status, size)."""


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        raise FetchError(f"{req.full_url}: redirects are refused (HTTP {code})")


_OPENER = urllib.request.build_opener(_NoRedirect)


def _sleep(seconds: float) -> None:
    time.sleep(seconds)


def _check_url(base_url: str, allow_http: bool) -> str:
    parts = urllib.parse.urlsplit(base_url)
    scheme_ok = (parts.scheme == "https") or (
        allow_http and parts.scheme == "http" and parts.hostname in _LOOPBACK
    )
    if (
        not scheme_ok
        or not parts.hostname
        or parts.query
        or parts.fragment
        or "@" in parts.netloc
        or "?" in base_url
        or "#" in base_url
    ):
        raise UsageError(
            "--base-url must be a plain https:// address without query, fragment or user "
            "info (http://127.0.0.1 with --dev)"
        )
    return base_url if base_url.endswith("/") else base_url + "/"


def _get(
    url: str,
    opener: Callable,
    timeout_s: float,
    retries: int,
    sleep: Callable[[float], None],
    max_bytes: int,
) -> bytes:
    last: Exception | None = None
    attempts = max(1, retries)
    for attempt in range(attempts):
        if attempt:
            sleep(min(2.0 ** (attempt - 1), 8.0))
        req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
        try:
            with opener(req, timeout=timeout_s) as resp:
                data = resp.read(max_bytes + 1)
                declared = resp.headers.get("Content-Length")
        except urllib.error.HTTPError as exc:
            if exc.code in _RETRY_STATUS or exc.code >= 500:
                last = exc
                continue
            raise FetchError(f"{url}: HTTP {exc.code}") from exc
        except (urllib.error.URLError, http.client.HTTPException, OSError) as exc:
            last = exc
            continue
        if len(data) > max_bytes:
            raise FetchError(f"{url}: response larger than {max_bytes} bytes")
        if declared is not None and declared.isdigit() and int(declared) != len(data):
            last = OSError(f"short read: got {len(data)} of {declared} bytes")
            continue
        return data
    raise FetchError(f"{url}: download failed after {attempts} attempts: {last}")


def fetch_site(
    base_url: str,
    out_dir: Path,
    public_text: str,
    *,
    opener: Callable = _OPENER.open,
    timeout_s: float = 30,
    retries: int = 3,
    sleep: Callable[[float], None] | None = None,
    allow_http: bool = False,
    max_bytes: int = MAX_BYTES,
) -> dict:
    """Download the site into ``out_dir`` after full verification; returns the manifest."""
    base = _check_url(base_url, allow_http)
    sleep = sleep or (lambda seconds: _sleep(seconds))
    parse_public_key(public_text)  # configuration errors (UsageError) first
    out_dir = Path(out_dir)
    if out_dir.exists() and (not out_dir.is_dir() or any(out_dir.iterdir())):
        raise UsageError(f"--out {out_dir} is not empty; fetch needs an empty or missing directory")
    out_dir.parent.mkdir(parents=True, exist_ok=True)
    tmp = Path(tempfile.mkdtemp(prefix=".fetch-", dir=out_dir.parent))

    def get(rel: str) -> bytes:
        return _get(base + rel, opener, timeout_s, retries, sleep, max_bytes)

    try:
        manifest_bytes = get(MANIFEST)
        sig_bytes = get(SIGNATURE)
        try:
            sig = base64.b64decode(sig_bytes.strip(), validate=True)
        except (binascii.Error, ValueError) as exc:
            raise IntegrityError("manifest signature is unreadable") from exc
        verify(manifest_bytes, sig, public_text)  # before the manifest is parsed
        try:
            files = json.loads(manifest_bytes.decode("utf-8"))["files"]
            if not isinstance(files, dict):
                raise TypeError("files")
        except (ValueError, KeyError, TypeError) as exc:
            raise IntegrityError("manifest has no valid files table") from exc
        for rel in files:  # validate every path before any URL is built from it
            if not isinstance(rel, str) or not _allowed_path(rel):
                raise IntegrityError(f"manifest lists an invalid path: {rel!r}")
        (tmp / MANIFEST).write_bytes(manifest_bytes)
        (tmp / SIGNATURE).write_bytes(sig_bytes)
        for rel in sorted(files):
            dest = tmp / rel
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(get(rel))
        manifest = verify_site(tmp, public_text)
        try:
            if out_dir.exists():
                out_dir.rmdir()
            tmp.rename(out_dir)
            out_dir.chmod(0o755)  # mkdtemp is 0700; no-op on Windows
        except OSError as exc:
            raise FetchError(f"cannot move the verified download to {out_dir}: {exc}") from exc
        return manifest
    except BaseException:
        shutil.rmtree(tmp, ignore_errors=True)
        raise
