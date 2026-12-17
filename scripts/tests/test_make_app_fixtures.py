import base64
import hashlib
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import make_app_fixtures
from market_engine.publish import verify_site

ROOT = Path(__file__).resolve().parents[2]
COMMITTED = ROOT / "app" / "test" / "fixtures" / "site"


def _files(base: Path) -> dict[str, bytes]:
    return {
        p.relative_to(base).as_posix(): p.read_bytes() for p in sorted(base.rglob("*")) if p.is_file()
    }


def test_regenerating_fixtures_is_byte_identical(tmp_path):
    out = tmp_path / "site"
    make_app_fixtures.generate(out)
    fresh = _files(out)
    committed = _files(COMMITTED)
    assert sorted(fresh) == sorted(committed)
    for name, data in fresh.items():
        assert data == committed[name], name


def test_fixture_key_is_marked_test_only():
    assert "TEST-ONLY" in make_app_fixtures.KEY_SOURCE
    raw = hashlib.sha256(make_app_fixtures.KEY_SOURCE.encode("ascii")).digest()
    assert base64.b64decode(make_app_fixtures.signing_key_text()) == raw
    live = json.loads((ROOT / "config" / "game.json").read_text(encoding="utf-8"))
    fixture = json.loads((COMMITTED / "fixture.json").read_text(encoding="utf-8"))
    assert fixture["public_key"] != live["data_public_key"]
    assert fixture["public_key"] == make_app_fixtures.public_key_text()


def test_fixture_verifies_with_engine(tmp_path):
    out = tmp_path / "site"
    make_app_fixtures.generate(out)
    fixture = json.loads((out / "fixture.json").read_text(encoding="utf-8"))
    published = tmp_path / "published"
    published.mkdir()
    for p in out.rglob("*"):
        if p.is_file() and p.name != "fixture.json":
            dest = published / p.relative_to(out)
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(p.read_bytes())
    verify_site(published, fixture["public_key"])
    assert len(fixture["small_order_keys"]) == 14
    assert fixture["small_order_keys"] == sorted(fixture["small_order_keys"])
