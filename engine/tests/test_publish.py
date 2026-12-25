import base64
import gzip
import hashlib
import json
import shutil
from pathlib import Path

import pytest

from market_engine import news_v2
from market_engine.history import Candle
from market_engine.news import NewsEvent, load_templates
from market_engine.publish import (
    WINDOW_MS,
    PublicData,
    canonical_json,
    gzip_bytes,
    news_public,
    read_previous,
    tick_path,
    verify_site,
    write_outputs,
)
from market_engine.signing import IntegrityError, key_from_text, public_key_text, sign
from market_engine.universe import build_universe

U = build_universe()
SEED = "test-seed-0123456789"
KEY = "AQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQE="  # throwaway test key (32 x 0x01)
HOUR = 3_600_000
DAY = 86_400_000
LAUNCH = 1_798_761_600_000  # 2027-01-01T00:00Z
LAUNCH_ISO = "2027-01-01T00:00:00Z"
SIGN_KEY = base64.b64encode(bytes(range(32))).decode()  # throwaway TEST signing key
ENV = {"MARKET_SEED": SEED, "STATE_KEY": KEY, "SIGNING_KEY": SIGN_KEY}


def run_genesis(out: Path, state: Path) -> None:
    from market_engine.cli import main

    with pytest.MonkeyPatch.context() as m:  # the old model, whatever the code goes live with
        m.setattr(news_v2, "LIVE_SCHEDULE", ())
        rc = main(
            [
                "genesis",
                "--out", str(out),
                "--state", str(state),
                "--launch", LAUNCH_ISO,
                "--history-days", "2",
            ],
            env=ENV,
        )
    assert rc == 0


@pytest.fixture(scope="module")
def genesis_dir(tmp_path_factory):
    base = tmp_path_factory.mktemp("gen")
    run_genesis(base / "out", base / "state.bin")
    return base / "out"


def read_any(path: Path) -> object:
    data = path.read_bytes()
    if path.suffix == ".gz":
        data = gzip.decompress(data)
    return json.loads(data.decode("utf-8"))


def all_files(out: Path) -> list[Path]:
    return sorted(p for p in out.rglob("*") if p.is_file())


def test_expected_files_exist(genesis_dir):
    names = {p.relative_to(genesis_dir).as_posix() for p in all_files(genesis_dir)}
    assert names == {
        "manifest.json",
        "manifest.sig",
        "universe.json",
        "news.json",
        "corporate.json",
        "funds.json",
        "candles/1m.json.gz",
        "candles/1h.json.gz",
        "candles/1d.json.gz",
        f"ticks/{LAUNCH}.json.gz",
        f"ticks/{LAUNCH + 6 * HOUR}.json.gz",
    }


def test_publish_bytes_deterministic(tmp_path, genesis_dir):
    run_genesis(tmp_path / "out", tmp_path / "state.bin")
    a = {p.relative_to(genesis_dir).as_posix(): p for p in all_files(genesis_dir)}
    b = {p.relative_to(tmp_path / "out").as_posix(): p for p in all_files(tmp_path / "out")}
    assert a.keys() == b.keys()
    for name, path in a.items():
        ha = hashlib.sha256(path.read_bytes()).hexdigest()
        hb = hashlib.sha256(b[name].read_bytes()).hexdigest()
        assert ha == hb, name


def _keys(obj: object) -> set[str]:
    if isinstance(obj, dict):
        out = set(obj)
        for v in obj.values():
            out |= _keys(v)
        return out
    if isinstance(obj, list):
        out: set[str] = set()
        for v in obj:
            out |= _keys(v)
        return out
    return set()


def test_published_files_hide_internal_values(genesis_dir):
    for p in all_files(genesis_dir):
        if p.name == "manifest.sig":  # base64 text, not JSON
            continue
        data = p.read_bytes()
        text = (gzip.decompress(data) if p.suffix == ".gz" else data).decode("utf-8")
        for word in ("log_value", "log_price", "effect", "surprise", "truth"):
            assert word not in text, (p, word)
        # "rumor" is a public news kind (and template id prefix); the hidden rumor
        # state must never appear as a field.
        keys = _keys(json.loads(text))
        assert not keys & {"rumor", "value", "effect", "surprise", "truth", "strength"}, p


def test_tick_window_shape(genesis_dir):
    manifest = read_any(genesis_dir / "manifest.json")
    assert manifest["schema_version"] == 1
    assert manifest["tick_seconds"] == 10
    assert manifest["generated_at_ms"] == LAUNCH
    assert manifest["windows"] == [
        {"start_ms": LAUNCH, "end_ms": LAUNCH + 6 * HOUR, "path": f"ticks/{LAUNCH}.json.gz"},
        {
            "start_ms": LAUNCH + 6 * HOUR,
            "end_ms": LAUNCH + 12 * HOUR,
            "path": f"ticks/{LAUNCH + 6 * HOUR}.json.gz",
        },
    ]
    for w in manifest["windows"]:
        tick = read_any(genesis_dir / w["path"])
        assert tick["start_ms"] == w["start_ms"]
        assert tick["start_ms"] % (6 * HOUR) == 0
        assert tick["step_ms"] == 10_000
        assert tick["companies"] == [c.id for c in U.companies]
        assert set(tick["prices"]) == set(tick["companies"])
        for prices in tick["prices"].values():
            assert len(prices) == 2160
            assert all(isinstance(x, int) and x > 0 for x in prices)


def test_tick_windows_are_continuous_with_candles(genesis_dir):
    t0 = read_any(genesis_dir / f"ticks/{LAUNCH}.json.gz")
    c1m = read_any(genesis_dir / "candles/1m.json.gz")
    for cid, prices in t0["prices"].items():
        by_t = {k[0]: k for k in c1m[cid]}
        # minute candles cover the live window and agree with tick prices
        first = by_t[LAUNCH + 60_000]
        assert first[1] == prices[6] and first[4] == prices[11]
        # launch bucket: opened by the last history price, then window prices
        launch_bucket = by_t[LAUNCH]
        assert launch_bucket[4] == prices[5]


def test_universe_file(genesis_dir):
    u = read_any(genesis_dir / "universe.json")
    assert [s["id"] for s in u["sectors"]] == [s.id for s in U.sectors]
    assert set(u["companies"][0]) == {
        "id", "name", "sector_id", "shares_outstanding", "dividend_yield",
    }
    assert set(u["funds"][0]) == {"id", "name", "kind", "sector_id", "risk"}
    assert set(u["sectors"][0]) == {"id", "name_key", "risk"}


def _news_event(**changes):
    fields = {
        "id": "1798774910000-SFBT-rumor_new_invention",
        "time_ms": 1_798_774_910_000,
        "kind": "rumor",
        "template_id": "rumor_new_invention",
        "company_id": "SFBT",
        "sector_id": None,
        "params": {"company": "SFBT"},
        "effect": 0.033803,
    }
    return NewsEvent(**(fields | changes))


def test_news_public_row_of_a_first_item():
    assert news_public(_news_event()) == {
        "id": "1798774910000-SFBT-rumor_new_invention",
        "time_ms": 1_798_774_910_000,
        "kind": "rumor",
        "template_id": "rumor_new_invention",
        "company_id": "SFBT",
        "sector_id": None,
        "params": {"company": "SFBT"},
    }


def test_news_public_row_of_a_follow_up():
    event = _news_event(
        id="1798780730000-SFBT-rumor_confirmed_documents",
        time_ms=1_798_780_730_000,
        kind="rumor_confirmed",
        template_id="rumor_confirmed_documents",
        follow_up_of="1798774910000-SFBT-rumor_new_invention",
    )
    assert news_public(event) == {
        "id": "1798780730000-SFBT-rumor_confirmed_documents",
        "time_ms": 1_798_780_730_000,
        "kind": "rumor_confirmed",
        "template_id": "rumor_confirmed_documents",
        "company_id": "SFBT",
        "sector_id": None,
        "params": {"company": "SFBT"},
        "follow_up_of": "1798774910000-SFBT-rumor_new_invention",
    }


def test_news_has_template_ids_only(genesis_dir):
    ids = {t.id for t in load_templates()}
    news = read_any(genesis_dir / "news.json")
    assert news, "two days should contain some news"
    for n in news:
        assert set(n) == {
            "id", "time_ms", "kind", "template_id", "company_id", "sector_id", "params",
        }
        assert n["template_id"] in ids
    assert [n["time_ms"] for n in news] == sorted(n["time_ms"] for n in news)


def test_corporate_and_funds_shape(genesis_dir):
    corp = read_any(genesis_dir / "corporate.json")
    assert set(corp) == {"earnings", "dividends"}
    assert corp["earnings"], "two days should contain some earnings"
    for e in corp["earnings"]:
        assert set(e) == {
            "company_id", "time_ms", "week_index", "net_income_kurus", "eps_kurus",
            "book_value_per_share_kurus",
        }
    for d in corp["dividends"]:
        assert set(d) == {"company_id", "announce_ms", "ex_ms", "amount_per_share_kurus"}
    funds = read_any(genesis_dir / "funds.json")
    assert set(funds) == {f.id for f in U.funds}
    for series in funds.values():
        days = [d for d, _ in series]
        assert days == sorted(set(days))


def test_canonical_json_and_gzip_are_stable():
    doc = {"b": 1, "a": "Çaybahçe"}
    assert canonical_json(doc) == '{"a":"Çaybahçe","b":1}'.encode()
    assert gzip_bytes(b"x") == gzip_bytes(b"x")
    assert gzip_bytes(b"x")[4:8] == b"\x00\x00\x00\x00"  # mtime


def test_read_previous_roundtrip(genesis_dir):
    prev = read_previous(genesis_dir)
    assert isinstance(prev.data, PublicData)
    assert prev.manifest["windows"][0]["start_ms"] == LAUNCH
    assert all(isinstance(k, Candle) for k in prev.data.candles_1d["BLKS"])
    assert prev.data.news and prev.data.earnings


def test_window_constant():
    assert WINDOW_MS == news_v2._WINDOW_MS == 6 * HOUR


def test_window_seam_matches_uninterrupted_run(genesis_dir):
    from market_engine.config import load_config
    from market_engine.history import generate_genesis
    from market_engine.model import price_kurus
    from market_engine.rng import Rng
    from market_engine.simulator import Simulator

    sim = Simulator(U, Rng(SEED.encode()), load_config().signal_accuracy)
    g = generate_genesis(sim, LAUNCH, days=2)
    _, out = sim.advance(g.state, LAUNCH + 12 * HOUR, 10_000)
    w0 = read_any(genesis_dir / f"ticks/{LAUNCH}.json.gz")
    w1 = read_any(genesis_dir / f"ticks/{LAUNCH + 6 * HOUR}.json.gz")
    for c in U.companies:
        expected = [price_kurus(g.state.companies[c.id])] + [p[c.id] for _, p in out.prices[:-1]]
        got = w0["prices"][c.id] + w1["prices"][c.id]
        assert len(got) == 4320
        assert got == expected, c.id


# --- hashes and signature (Task 2) ----------------------------------------------------



TEST_PUBLIC = public_key_text(key_from_text(SIGN_KEY))


@pytest.fixture
def signed_dir(tmp_path, genesis_dir):
    out = tmp_path / "site"
    shutil.copytree(genesis_dir, out)
    return out


def test_manifest_lists_hashes_of_all_files_sorted(genesis_dir):
    manifest = read_any(genesis_dir / "manifest.json")
    files = manifest["files"]
    expected = {
        p.relative_to(genesis_dir).as_posix()
        for p in all_files(genesis_dir)
        if p.name not in ("manifest.json", "manifest.sig")
    }
    assert set(files) == expected
    assert "manifest.json" not in files
    assert list(files) == sorted(files)
    for rel, digest in files.items():
        assert digest == hashlib.sha256((genesis_dir / rel).read_bytes()).hexdigest()
    assert manifest["schema_version"] == 1


def test_manifest_sig_is_base64_of_64_bytes_without_newline(genesis_dir):
    raw = (genesis_dir / "manifest.sig").read_bytes()
    assert raw == raw.strip() and raw.isascii()
    assert len(base64.b64decode(raw, validate=True)) == 64


def test_verify_site_accepts_signed_output(genesis_dir):
    manifest = verify_site(genesis_dir, TEST_PUBLIC)
    assert manifest["windows"][0]["start_ms"] == LAUNCH


def test_verify_site_rejects_changed_file(signed_dir):
    p = signed_dir / "news.json"
    p.write_bytes(p.read_bytes() + b" ")
    with pytest.raises(IntegrityError):
        verify_site(signed_dir, TEST_PUBLIC)


def test_verify_site_rejects_deleted_file(signed_dir):
    (signed_dir / "funds.json").unlink()
    with pytest.raises(IntegrityError):
        verify_site(signed_dir, TEST_PUBLIC)


def test_verify_site_rejects_unlisted_tick_file(signed_dir):
    extra = signed_dir / tick_path(LAUNCH - 6 * HOUR)
    extra.write_bytes(b"x")
    with pytest.raises(IntegrityError):
        verify_site(signed_dir, TEST_PUBLIC)


def test_verify_site_rejects_changed_manifest(signed_dir):
    p = signed_dir / "manifest.json"
    p.write_bytes(p.read_bytes().replace(b'"tick_seconds":10', b'"tick_seconds":11'))
    with pytest.raises(IntegrityError):
        verify_site(signed_dir, TEST_PUBLIC)


def test_verify_site_rejects_missing_or_bad_signature(signed_dir):
    sig = signed_dir / "manifest.sig"
    sig.write_bytes(b"not base64!")
    with pytest.raises(IntegrityError):
        verify_site(signed_dir, TEST_PUBLIC)
    sig.unlink()
    with pytest.raises(IntegrityError):
        verify_site(signed_dir, TEST_PUBLIC)


def test_verify_site_rejects_wrong_public_key(genesis_dir):
    other = public_key_text(key_from_text(base64.b64encode(bytes(range(1, 33))).decode()))
    with pytest.raises(IntegrityError):
        verify_site(genesis_dir, other)


def test_verify_site_rejects_path_traversal_in_files(signed_dir):
    manifest = read_any(signed_dir / "manifest.json")
    manifest["files"]["../evil"] = "0" * 64
    raw = canonical_json(manifest)
    (signed_dir / "manifest.json").write_bytes(raw)
    sig = base64.b64encode(sign(raw, key_from_text(SIGN_KEY)))
    (signed_dir / "manifest.sig").write_bytes(sig)
    with pytest.raises(IntegrityError):
        verify_site(signed_dir, TEST_PUBLIC)


def test_rewrite_is_idempotent_and_unsigned_write_removes_stale_sig(signed_dir):
    # unsigned rewrite (dev) must not leave a signature that no longer matches
    prev = read_previous(signed_dir)
    write_outputs(signed_dir, U, prev.data, [], LAUNCH, 10)
    assert not (signed_dir / "manifest.sig").exists()
    assert "files" in read_any(signed_dir / "manifest.json")


def _resign(site, manifest):
    raw = canonical_json(manifest)
    (site / "manifest.json").write_bytes(raw)
    (site / "manifest.sig").write_bytes(base64.b64encode(sign(raw, key_from_text(SIGN_KEY))))


@pytest.mark.parametrize("rel", ["notes.txt", "ticks/abc.json.gz", "ticks/../news.json", "ticks/1.json"])
def test_verify_site_rejects_paths_outside_the_allowlist(signed_dir, rel):
    manifest = read_any(signed_dir / "manifest.json")
    (signed_dir / "notes.txt").write_bytes(b"x")
    manifest["files"][rel] = hashlib.sha256(b"x").hexdigest()
    _resign(signed_dir, manifest)
    with pytest.raises(IntegrityError):
        verify_site(signed_dir, TEST_PUBLIC)


def test_verify_site_rejects_symlinked_file(signed_dir, tmp_path):
    target = tmp_path / "elsewhere.json"
    target.write_bytes((signed_dir / "news.json").read_bytes())
    (signed_dir / "news.json").unlink()
    try:
        (signed_dir / "news.json").symlink_to(target)
    except (OSError, NotImplementedError):
        pytest.skip("symlinks not available")
    with pytest.raises(IntegrityError):
        verify_site(signed_dir, TEST_PUBLIC)


def test_verify_site_requires_every_public_file_in_files(signed_dir):
    manifest = read_any(signed_dir / "manifest.json")
    del manifest["files"]["funds.json"]
    _resign(signed_dir, manifest)
    with pytest.raises(IntegrityError):
        verify_site(signed_dir, TEST_PUBLIC)


def test_verify_site_requires_every_window_in_files(signed_dir):
    manifest = read_any(signed_dir / "manifest.json")
    del manifest["files"][manifest["windows"][0]["path"]]
    _resign(signed_dir, manifest)
    with pytest.raises(IntegrityError):
        verify_site(signed_dir, TEST_PUBLIC)


def test_verify_site_refuses_small_order_public_key(genesis_dir):
    from market_engine.errors import UsageError

    with pytest.raises(UsageError):
        verify_site(genesis_dir, base64.b64encode(bytes(32)).decode())


def test_add_prices_daily_candles_use_market_day_and_split_equals_whole():
    start = LAUNCH - 5 * HOUR
    pts = [(start + i * 10 * 60_000, 1000 + (i * 37) % 91) for i in range(120)]  # 20 h
    whole, split = PublicData(), PublicData()
    whole.add_prices({"X": pts})
    split.add_prices({"X": pts[:50]})
    split.add_prices({"X": pts[50:]})
    assert whole.candles_1d == split.candles_1d
    assert all(k.t_ms % DAY == 21 * HOUR for k in whole.candles_1d["X"])
    assert [k.t_ms for k in whole.candles_1d["X"]] == [LAUNCH - 2 * DAY + 21 * HOUR, LAUNCH - DAY + 21 * HOUR]
    assert all(k.t_ms % HOUR == 0 for k in whole.candles_1h["X"])


def test_first_daily_candle_is_never_trimmed():
    # The app recognises a market by it (app/lib/domain/market_marker.dart).
    first = Candle(LAUNCH, 4000, 4100, 3950, 4050)
    last = Candle(LAUNCH + 9 * DAY, 4200, 4300, 4100, 4210)
    data = PublicData(
        candles_1m={"X": [first, last]}, candles_1d={"X": [first, last]}
    )
    data.trim(LAUNCH + 509 * DAY)
    assert data.candles_1m == {"X": []}
    assert data.candles_1d == {"X": [Candle(LAUNCH, 4000, 4100, 3950, 4050), last]}


def test_trim_keeps_dividends_400_days_but_news_and_earnings_30_days():
    now = LAUNCH
    data = PublicData(
        news=[{"id": "old", "time_ms": now - 31 * DAY}, {"id": "new", "time_ms": now - 29 * DAY}],
        earnings=[
            {"company_id": "old", "time_ms": now - 31 * DAY},
            {"company_id": "new", "time_ms": now - 29 * DAY},
        ],
        dividends=[
            {"company_id": "gone", "announce_ms": now - 401 * DAY},
            {"company_id": "kept", "announce_ms": now - 399 * DAY},
        ],
    )
    data.trim(now)
    assert [d["company_id"] for d in data.dividends] == ["kept"]
    assert [n["id"] for n in data.news] == ["new"]
    assert [e["company_id"] for e in data.earnings] == ["new"]
