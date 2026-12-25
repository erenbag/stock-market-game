import base64
import functools
import http.server
import shutil
import threading
from pathlib import Path
from typing import ClassVar

import pytest

from market_engine.cli import main
from market_engine.errors import UsageError
from market_engine.fetch import FetchError, fetch_site
from market_engine.publish import read_previous
from market_engine.signing import IntegrityError, key_from_text, public_key_text

SEED = "test-seed-0123456789"
KEY = "AQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQE="  # throwaway test key
SIGN_KEY = base64.b64encode(bytes(range(32))).decode()  # throwaway TEST signing key
ENV = {"MARKET_SEED": SEED, "STATE_KEY": KEY, "SIGNING_KEY": SIGN_KEY}
PUB = public_key_text(key_from_text(SIGN_KEY))
LAUNCH_ISO = "2027-01-01T00:00:00Z"


class _Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *args):
        pass


class _Flaky(_Quiet):
    """Fails the first ``fail_times`` requests with 503, then serves normally."""

    fail_times = 0
    seen = 0

    def do_GET(self):
        type(self).seen += 1
        if type(self).seen <= type(self).fail_times:
            self.send_error(503)
            return
        super().do_GET()


class _Site:
    def __init__(self, directory: Path, handler=_Quiet):
        h = functools.partial(handler, directory=str(directory))
        self.server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), h)
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)

    @property
    def url(self) -> str:
        return f"http://127.0.0.1:{self.server.server_address[1]}/"

    def __enter__(self):
        self.thread.start()
        return self

    def __exit__(self, *exc):
        self.server.shutdown()
        self.server.server_close()


def run(base: Path, cmd: str, *extra: str, env=ENV) -> int:
    args = {
        "genesis": ["--launch", LAUNCH_ISO, "--history-days", "2"],
        "advance": [],
    }[cmd]
    return main(
        [cmd, "--out", str(base / "out"), "--state", str(base / "state.bin"), *args, *extra],
        env=env,
    )


def do_fetch(url: str, out: Path, *extra: str) -> int:
    return main(
        ["fetch", "--base-url", url, "--out", str(out), "--public-key", PUB, "--dev", *extra],
        env={},
    )


@pytest.fixture(autouse=True)
def _no_sleep(monkeypatch):
    monkeypatch.setattr("market_engine.fetch._sleep", lambda _s: None)


@pytest.fixture(scope="module")
def served(tmp_path_factory):
    base = tmp_path_factory.mktemp("served")
    assert run(base, "genesis") == 0
    return base / "out"


@pytest.fixture
def site(served, tmp_path):
    dst = tmp_path / "site"
    shutil.copytree(served, dst)
    return dst


def test_fetch_downloads_full_site_and_read_previous_reads_it(site, tmp_path):
    out = tmp_path / "got"
    with _Site(site) as s:
        manifest = fetch_site(s.url, out, PUB, allow_http=True)
    assert manifest["files"]
    for rel in manifest["files"]:
        assert (out / rel).read_bytes() == (site / rel).read_bytes()
    assert (out / "manifest.sig").is_file()
    assert read_previous(out).manifest == manifest
    assert [p.name for p in tmp_path.iterdir() if p.name.startswith(".")] == []


def test_fetch_cli_ok(site, tmp_path):
    with _Site(site) as s:
        assert do_fetch(s.url, tmp_path / "got") == 0
    assert (tmp_path / "got" / "manifest.json").is_file()


def test_a_page_next_to_the_signed_files_changes_nothing(site, tmp_path):
    # the publish workflow adds gizlilik.html after `verify`
    signed = _files(site)
    (site / "gizlilik.html").write_text("<p>page</p>", encoding="utf-8")
    out = tmp_path / "got"
    with _Site(site) as s:
        assert do_fetch(s.url, out) == 0
        assert main(["check", "--base-url", s.url, "--public-key", PUB, "--dev",
                     "--now", LAUNCH_ISO], env={}) == 0
    assert _files(out) == signed
    assert main(["verify", "--out", str(out), "--public-key", PUB], env={}) == 0


def test_tampered_file_exits_3_and_leaves_no_out_dir(site, tmp_path):
    (site / "news.json").write_bytes(b"[]")
    out = tmp_path / "got"
    with _Site(site) as s:
        assert do_fetch(s.url, out) == 3
    assert not out.exists()
    assert [p for p in tmp_path.iterdir() if p.name != "site"] == []


def test_tampered_manifest_is_rejected_before_parsing(site, tmp_path):
    (site / "manifest.json").write_bytes(b"not json at all")
    with _Site(site) as s, pytest.raises(IntegrityError):
        fetch_site(s.url, tmp_path / "got", PUB, allow_http=True)


def test_wrong_public_key_exits_3(site, tmp_path):
    other = public_key_text(key_from_text(base64.b64encode(b"\x07" * 32).decode()))
    with _Site(site) as s:
        code = main(
            ["fetch", "--base-url", s.url, "--out", str(tmp_path / "got"),
             "--public-key", other, "--dev"],
            env={},
        )
    assert code == 3
    assert not (tmp_path / "got").exists()


def test_missing_tick_404_exits_3(site, tmp_path):
    next(site.glob("ticks/*.json.gz")).unlink()
    out = tmp_path / "got"
    with _Site(site) as s:
        assert do_fetch(s.url, out) == 3
    assert not out.exists()


def test_missing_signature_exits_3(site, tmp_path):
    (site / "manifest.sig").unlink()
    with _Site(site) as s:
        assert do_fetch(s.url, tmp_path / "got") == 3


def test_transient_failures_are_retried(site, tmp_path):
    class Flaky(_Flaky):
        fail_times = 2
        seen = 0

    sleeps: list[float] = []
    with _Site(site, Flaky) as s:
        fetch_site(s.url, tmp_path / "got", PUB, allow_http=True, sleep=sleeps.append)
    assert len(sleeps) == 2
    assert (tmp_path / "got" / "manifest.json").is_file()


def test_retries_exhausted_exits_3(site, tmp_path):
    class Flaky(_Flaky):
        fail_times = 10**6
        seen = 0

    with _Site(site, Flaky) as s, pytest.raises(FetchError):
        fetch_site(s.url, tmp_path / "got", PUB, allow_http=True, sleep=lambda _: None)
    assert not (tmp_path / "got").exists()
    assert Flaky.seen == 3


def test_connection_refused_exits_3(tmp_path):
    with _Site(tmp_path) as s:
        url = s.url
    assert do_fetch(url, tmp_path / "got") == 3


def test_non_empty_out_dir_exits_2(site, tmp_path, served):
    out = tmp_path / "got"
    out.mkdir()
    (out / "x").write_text("x")
    with _Site(site) as s:
        assert do_fetch(s.url, out) == 2
    assert (out / "x").read_text() == "x"


def test_empty_existing_out_dir_is_filled(site, tmp_path):
    out = tmp_path / "got"
    out.mkdir()
    with _Site(site) as s:
        assert do_fetch(s.url, out) == 0
    assert (out / "manifest.json").is_file()


def test_http_requires_dev(site, tmp_path):
    with _Site(site) as s:
        code = main(
            ["fetch", "--base-url", s.url, "--out", str(tmp_path / "got"), "--public-key", PUB],
            env={},
        )
    assert code == 2
    with pytest.raises(UsageError):
        fetch_site("http://example.com/", tmp_path / "x", PUB)
    with pytest.raises(UsageError):
        fetch_site("ftp://example.com/", tmp_path / "x", PUB, allow_http=True)
    with pytest.raises(UsageError):  # dev http is for loopback only
        fetch_site("http://example.com/", tmp_path / "x", PUB, allow_http=True)


def test_default_public_key_is_the_configured_one(site, tmp_path):
    # the configured (real) key is used by default; the test site is signed with
    # another key, so fetch fails as an integrity error
    with _Site(site) as s:
        code = main(
            ["fetch", "--base-url", s.url, "--out", str(tmp_path / "got"), "--dev"], env={}
        )
    assert code == 3


def test_manifest_with_bad_path_is_not_requested(site, tmp_path):
    # signed manifest listing a traversal path: rejected before any URL is built
    import json

    from market_engine.publish import canonical_json
    from market_engine.signing import sign

    m = json.loads((site / "manifest.json").read_text("utf-8"))
    m["files"]["../evil"] = "0" * 64
    raw = canonical_json(m)
    (site / "manifest.json").write_bytes(raw)
    (site / "manifest.sig").write_bytes(base64.b64encode(sign(raw, key_from_text(SIGN_KEY))))
    requested: list[str] = []

    class Spy(_Quiet):
        def do_GET(self):
            requested.append(self.path)
            super().do_GET()

    with _Site(site, Spy) as s, pytest.raises(IntegrityError):
        fetch_site(s.url, tmp_path / "got", PUB, allow_http=True)
    assert all("evil" not in p for p in requested)
    assert requested == ["/manifest.json", "/manifest.sig"]


def test_oversized_response_is_rejected(site, tmp_path):
    with _Site(site) as s, pytest.raises(FetchError):
        fetch_site(s.url, tmp_path / "got", PUB, allow_http=True, max_bytes=100)
    assert not (tmp_path / "got").exists()


def _files(out: Path) -> dict[str, bytes]:
    return {p.relative_to(out).as_posix(): p.read_bytes() for p in out.rglob("*") if p.is_file()}


@pytest.mark.slow
def test_fetch_advance_chain_equals_direct_chain(tmp_path):
    direct = tmp_path / "direct"
    direct.mkdir()
    assert run(direct, "genesis") == 0
    assert run(direct, "advance", "--now", "2027-01-01T13:00:00Z") == 0
    assert run(direct, "advance", "--now", "2027-01-02T07:00:00Z") == 0

    chain = tmp_path / "chain"
    chain.mkdir()
    assert run(chain, "genesis") == 0
    for now in ("2027-01-01T13:00:00Z", "2027-01-02T07:00:00Z"):
        pub_dir = tmp_path / "pub"
        shutil.rmtree(pub_dir, ignore_errors=True)
        shutil.copytree(chain / "out", pub_dir)
        shutil.rmtree(chain / "out")
        with _Site(pub_dir) as s:
            assert do_fetch(s.url, chain / "out") == 0
        assert run(chain, "advance", "--now", now) == 0
    assert _files(chain / "out") == _files(direct / "out")


@pytest.mark.slow
def test_published_ahead_of_state_still_advances(tmp_path):
    # publish got ahead of the saved state (state commit lost): fetch -> advance succeeds
    base = tmp_path / "b"
    base.mkdir()
    assert run(base, "genesis") == 0
    old_state = (base / "state.bin").read_bytes()
    assert run(base, "advance", "--now", "2027-01-01T13:00:00Z") == 0
    ahead = tmp_path / "ahead"
    shutil.copytree(base / "out", ahead)
    (base / "state.bin").write_bytes(old_state)
    shutil.rmtree(base / "out")
    with _Site(ahead) as s:
        assert do_fetch(s.url, base / "out") == 0
    assert run(base, "advance", "--now", "2027-01-01T13:00:00Z") == 0
    assert _files(base / "out") == _files(ahead)


@pytest.mark.slow
def test_tampered_publication_never_reaches_advance(tmp_path):
    # invariant: write_outputs signs whatever ticks are on disk, so the only supported flow
    # is fetch (verify) -> advance; a failed fetch leaves no out dir for advance to use
    base = tmp_path / "b"
    base.mkdir()
    assert run(base, "genesis") == 0
    pub = tmp_path / "pub"
    shutil.copytree(base / "out", pub)
    shutil.rmtree(base / "out")
    tick = next(pub.glob("ticks/*.json.gz"))
    tick.write_bytes(tick.read_bytes()[:-3] + b"xyz")
    with _Site(pub) as s:
        assert do_fetch(s.url, base / "out") == 3
    assert not (base / "out").exists()
    assert run(base, "advance", "--now", "2027-01-01T13:00:00Z") == 3


def _resign(site: Path, mutate) -> None:
    import json

    from market_engine.publish import canonical_json
    from market_engine.signing import sign

    m = json.loads((site / "manifest.json").read_text("utf-8"))
    mutate(m)
    raw = canonical_json(m)
    (site / "manifest.json").write_bytes(raw)
    (site / "manifest.sig").write_bytes(base64.b64encode(sign(raw, key_from_text(SIGN_KEY))))


@pytest.mark.parametrize("bad", [[1], [{}], ["x"], [{"start_ms": 1}], 5])
def test_malformed_windows_entry_is_integrity_error(site, bad):
    from market_engine.publish import verify_site

    _resign(site, lambda m: m.__setitem__("windows", bad))
    with pytest.raises(IntegrityError):
        verify_site(site, PUB)


def test_non_ascii_digit_tick_path_is_rejected(site):
    from market_engine.publish import _allowed_path

    assert _allowed_path("ticks/123.json.gz")
    assert not _allowed_path("ticks/\u0661\u0662.json.gz")


def _counting():
    class C(_Quiet):
        log: ClassVar[list[str]] = []

        def do_GET(self):
            type(self).log.append(self.path)
            super().do_GET()

    return C


def test_404_is_requested_exactly_once(site, tmp_path):
    next(site.glob("ticks/*.json.gz")).unlink()
    C = _counting()
    with _Site(site, C) as s:
        assert do_fetch(s.url, tmp_path / "got") == 3
    assert C.log.count("/ticks/" + "x") == 0
    missing = [p for p in C.log if p.startswith("/ticks/")]
    assert len(missing) == len(set(missing))  # no path requested twice


def test_integrity_error_is_not_retried(site, tmp_path):
    (site / "news.json").write_bytes(b"[]")
    C = _counting()
    with _Site(site, C) as s:
        assert do_fetch(s.url, tmp_path / "got") == 3
    assert C.log.count("/news.json") == 1


def test_redirect_is_refused_not_retried(site, tmp_path):
    class Redir(_Quiet):
        hits = 0

        def do_GET(self):
            type(self).hits += 1
            self.send_response(302)
            self.send_header("Location", "/elsewhere")
            self.end_headers()

    with _Site(site, Redir) as s:
        assert do_fetch(s.url, tmp_path / "got") == 3
    assert Redir.hits == 1
    assert not (tmp_path / "got").exists()


def test_truncated_body_is_retried_then_succeeds(site, tmp_path):
    class Trunc(_Quiet):
        seen = 0

        def do_GET(self):
            type(self).seen += 1
            if type(self).seen == 1:
                self.send_response(200)
                self.send_header("Content-Length", "1000")
                self.end_headers()
                self.wfile.write(b"short")
                self.close_connection = True
                return
            super().do_GET()

    with _Site(site, Trunc) as s:
        fetch_site(s.url, tmp_path / "got", PUB, allow_http=True, sleep=lambda _: None)
    assert (tmp_path / "got" / "manifest.json").is_file()


def test_truncated_body_exhausted_exits_3_without_leftovers(site, tmp_path):
    class Trunc(_Quiet):
        seen = 0

        def do_GET(self):
            type(self).seen += 1
            self.send_response(200)
            self.send_header("Content-Length", "1000")
            self.end_headers()
            self.wfile.write(b"short")
            self.close_connection = True

    with _Site(site, Trunc) as s:
        assert do_fetch(s.url, tmp_path / "got") == 3
    assert Trunc.seen == 3
    assert [p for p in tmp_path.iterdir() if p.name != "site"] == []


def test_retry_on_429_and_408(site, tmp_path):
    for status in (429, 408):

        class Once(_Quiet):
            seen = 0
            code = status

            def do_GET(self):
                type(self).seen += 1
                if type(self).seen == 1:
                    self.send_error(type(self).code)
                    return
                super().do_GET()

        out = tmp_path / f"got{status}"
        with _Site(site, Once) as s:
            fetch_site(s.url, out, PUB, allow_http=True, sleep=lambda _: None)
        assert (out / "manifest.json").is_file()


@pytest.mark.parametrize(
    "url",
    [
        "https://example.com/?x=1",
        "https://example.com/#frag",
        "https://user:pw@example.com/",
        "https://@example.com/",
    ],
)
def test_url_with_query_fragment_or_userinfo_rejected(url, tmp_path):
    with pytest.raises(UsageError):
        fetch_site(url, tmp_path / "x", PUB)


def test_rename_failure_is_fetch_error(site, tmp_path, monkeypatch):
    def boom(self, target):
        raise PermissionError("denied")

    monkeypatch.setattr(Path, "rename", boom)
    with _Site(site) as s, pytest.raises(FetchError):
        fetch_site(s.url, tmp_path / "got", PUB, allow_http=True)
    assert [p for p in tmp_path.iterdir() if p.name != "site"] == []


def test_base_url_defaults_to_config(site, tmp_path, monkeypatch):
    import types

    from market_engine import cli

    with _Site(site) as s:
        monkeypatch.setattr(cli, "load_config", lambda: types.SimpleNamespace(data_base_url=s.url))
        code = main(
            ["fetch", "--out", str(tmp_path / "got"), "--public-key", PUB, "--dev"], env={}
        )
    assert code == 0
    assert (tmp_path / "got" / "manifest.json").is_file()


def test_fetch_placeholder_public_key_exits_2(site, tmp_path, monkeypatch):
    import dataclasses

    from market_engine import cli
    from market_engine.config import load_config

    placeholder = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="
    monkeypatch.setattr(
        cli, "load_config", lambda: dataclasses.replace(load_config(), data_public_key=placeholder)
    )
    with _Site(site) as s:
        code = main(
            ["fetch", "--base-url", s.url, "--out", str(tmp_path / "got"), "--dev"], env={}
        )
    assert code == 2
