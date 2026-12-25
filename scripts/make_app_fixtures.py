"""Generate the signed engine output used as Flutter test fixtures.

Deterministic: fixed seed, fixed TEST-ONLY signing key, fixed launch/now times.
The live signing key and any real secret are never read; the environment of the
engine call is built here.

    engine/.venv/Scripts/python scripts/make_app_fixtures.py [--out DIR]
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import json
import shutil
import sys
import tempfile
from datetime import datetime
from pathlib import Path
from unittest import mock

from market_engine import cli, news_v2
from market_engine.signing import _SMALL_ORDER, key_from_text
from market_engine.signing import public_key_text as engine_public_key_text

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OUT = ROOT / "app" / "test" / "fixtures" / "site"

SEED = "test-seed-app-fixture-0001"
KEY_SOURCE = "TEST-ONLY stockgame app fixture signing key"
LAUNCH = "2027-01-01T00:00:00Z"
NOW = "2027-01-01T06:30:00Z"
HISTORY_DAYS = 3


def signing_key_text() -> str:
    raw = hashlib.sha256(KEY_SOURCE.encode("ascii")).digest()
    return base64.b64encode(raw).decode("ascii")


def public_key_text() -> str:
    return engine_public_key_text(key_from_text(signing_key_text()))



def _ms(text: str) -> int:
    return int(datetime.fromisoformat(text).timestamp() * 1000)


def generate(out: Path) -> None:
    """Write the fixture site (published files + fixture.json) into ``out``."""
    out = Path(out)
    if out.exists():
        shutil.rmtree(out)
    env = {"MARKET_SEED": SEED, "SIGNING_KEY": signing_key_text()}
    with tempfile.TemporaryDirectory() as tmp:
        state = Path(tmp) / "state.json"
        common = ["--dev", "--no-encrypt", "--out", str(out), "--state", str(state)]
        steps = [
            ["genesis", *common, "--launch", LAUNCH, "--history-days", str(HISTORY_DAYS)],
            ["advance", *common, "--now", NOW],
        ]
        for argv in steps:
            # The committed files come from the old news model, whatever the code goes live with.
            with mock.patch.object(news_v2, "LIVE_SCHEDULE", ()):
                code = cli.main(argv, env)
            if code != 0:
                raise SystemExit(f"engine {argv[0]} failed with exit code {code}")
    fixture = {
        "public_key": public_key_text(),
        "launch_ms": _ms(LAUNCH),
        "now_ms": _ms(NOW),
        "small_order_keys": sorted(base64.b64encode(k).decode("ascii") for k in _SMALL_ORDER),
    }
    (out / "fixture.json").write_text(
        json.dumps(fixture, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n"
    )


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT)
    args = parser.parse_args(argv)
    generate(args.out)
    total = sum(p.stat().st_size for p in args.out.rglob("*") if p.is_file())
    print(f"wrote fixtures to {args.out} ({total} bytes)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
