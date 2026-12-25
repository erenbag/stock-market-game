"""Public schema-v1 files: canonical JSON/gzip writers, readers and tick windows."""

from __future__ import annotations

import base64
import binascii
import gzip
import hashlib
import io
import json
import os
import re
import zlib
from collections.abc import Iterable
from dataclasses import dataclass, field
from itertools import repeat
from pathlib import Path

from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

from market_engine.corporate import (
    DAY_MS,
    MARKET_DAY_OFFSET_MS,
    DividendEvent,
    EarningsReport,
)
from market_engine.funds import FundNav
from market_engine.history import Candle, Genesis, aggregate, merge_candles, trim
from market_engine.model import price_kurus
from market_engine.news import HOUR_MS, NewsEvent
from market_engine.news_v2 import RUNBOOK_SWITCH
from market_engine.signing import IntegrityError, parse_public_key, sign, verify
from market_engine.simulator import MarketState, Simulator
from market_engine.universe import Universe

SCHEMA_VERSION = 1
WINDOW_MS = 6 * HOUR_MS
MINUTE_MS = 60_000
MANIFEST_KEEP_MS = 2 * DAY_MS
CANDLES_1M_KEEP_MS = DAY_MS
CANDLES_1H_KEEP_MS = 31 * DAY_MS
EVENTS_KEEP_MS = 30 * DAY_MS
# A player who returns after a long absence must still be able to collect dividends.
DIVIDENDS_KEEP_MS = 400 * DAY_MS
# (name, bucket size, bucket offset): daily candles start at the market day, not at 00:00 UTC.
_INTERVALS = (
    ("1m", MINUTE_MS, 0),
    ("1h", HOUR_MS, 0),
    ("1d", DAY_MS, MARKET_DAY_OFFSET_MS),
)


class PublishError(ValueError):
    """Previous output files are missing or unreadable."""


def canonical_json(obj: object) -> bytes:
    return json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode(
        "utf-8"
    )


def gzip_bytes(data: bytes) -> bytes:
    buf = io.BytesIO()
    with gzip.GzipFile(filename="", mode="wb", fileobj=buf, mtime=0) as gz:
        gz.write(data)
    return buf.getvalue()


def ceil_window(t_ms: int) -> int:
    return -(-t_ms // WINDOW_MS) * WINDOW_MS


# --- public record conversion (drops internal fields) ---------------------------------


def news_public(e: NewsEvent) -> dict:
    row = {
        "id": e.id,
        "time_ms": e.time_ms,
        "kind": e.kind,
        "template_id": e.template_id,
        "company_id": e.company_id,
        "sector_id": e.sector_id,
        "params": dict(e.params),
    }
    if e.follow_up_of is not None:
        row["follow_up_of"] = e.follow_up_of
    return row


def earnings_public(r: EarningsReport) -> dict:
    return {
        "company_id": r.company_id,
        "time_ms": r.time_ms,
        "week_index": r.week_index,
        "net_income_kurus": r.net_income_kurus,
        "eps_kurus": r.eps_kurus,
        "book_value_per_share_kurus": r.book_value_per_share_kurus,
    }


def dividend_public(d: DividendEvent) -> dict:
    return {
        "company_id": d.company_id,
        "announce_ms": d.announce_ms,
        "ex_ms": d.ex_ms,
        "amount_per_share_kurus": d.amount_per_share_kurus,
    }


@dataclass
class PublicData:
    """Everything published besides ticks, in public (leak-free) form."""

    candles_1m: dict[str, list[Candle]] = field(default_factory=dict)
    candles_1h: dict[str, list[Candle]] = field(default_factory=dict)
    candles_1d: dict[str, list[Candle]] = field(default_factory=dict)
    news: list[dict] = field(default_factory=list)
    earnings: list[dict] = field(default_factory=list)
    dividends: list[dict] = field(default_factory=list)
    funds: dict[str, list[list[int]]] = field(default_factory=dict)

    def candles(self, name: str) -> dict[str, list[Candle]]:
        return {"1m": self.candles_1m, "1h": self.candles_1h, "1d": self.candles_1d}[name]

    def add_events(
        self,
        news: list[NewsEvent],
        earnings: list[EarningsReport],
        dividends: list[DividendEvent],
        navs: list[FundNav],
    ) -> None:
        """Merge new events; re-adding a known event (same key) replaces it."""
        self.news = _merge_records(self.news, map(news_public, news), ("time_ms", "id"))
        self.earnings = _merge_records(
            self.earnings, map(earnings_public, earnings), ("time_ms", "company_id")
        )
        self.dividends = _merge_records(
            self.dividends, map(dividend_public, dividends), ("ex_ms", "company_id")
        )
        changed: dict[str, dict[int, int]] = {}
        for n in navs:
            if n.fund_id not in changed:
                changed[n.fund_id] = {d: v for d, v in self.funds.get(n.fund_id, [])}
            changed[n.fund_id][n.day_ms] = n.nav_e4
        for fid, series in changed.items():
            self.funds[fid] = [[d, series[d]] for d in sorted(series)]

    def add_prices(self, series: dict[str, list[tuple[int, int]]]) -> None:
        for name, interval, offset in _INTERVALS:
            target = self.candles(name)
            for cid, pts in series.items():
                target[cid] = merge_candles(target.get(cid, []), aggregate(pts, interval, offset))

    def trim(self, now_ms: int) -> None:
        for cid in self.candles_1m:
            self.candles_1m[cid] = trim(self.candles_1m[cid], now_ms - CANDLES_1M_KEEP_MS)
        for cid in self.candles_1h:
            self.candles_1h[cid] = trim(self.candles_1h[cid], now_ms - CANDLES_1H_KEEP_MS)
        cut = now_ms - EVENTS_KEEP_MS
        self.news = [n for n in self.news if n["time_ms"] > cut]
        self.earnings = [e for e in self.earnings if e["time_ms"] > cut]
        dividend_cut = now_ms - DIVIDENDS_KEEP_MS
        self.dividends = [d for d in self.dividends if d["announce_ms"] > dividend_cut]

    @classmethod
    def from_genesis(cls, g: Genesis) -> PublicData:
        data = cls(
            candles_1m={k: list(v) for k, v in g.candles_1m.items()},
            candles_1h={k: list(v) for k, v in g.candles_1h.items()},
            candles_1d={k: list(v) for k, v in g.candles_1d.items()},
        )
        # announced but not yet paid dividends are public information
        data.add_events(
            g.news, g.earnings, g.dividends + list(g.state.pending_dividends), g.fund_navs
        )
        return data


def _merge_records(old: list[dict], new: Iterable[dict], key: tuple[str, ...]) -> list[dict]:
    """Union of records by ``key`` (new wins), sorted by ``key``."""
    by_key = {tuple(r[k] for k in key): r for r in old}
    for r in new:
        by_key[tuple(r[k] for k in key)] = r
    return [by_key[k] for k in sorted(by_key)]


# --- tick windows ---------------------------------------------------------------------


@dataclass(frozen=True)
class TickWindow:
    start_ms: int
    step_ms: int
    prices: dict[str, list[int]]  # universe order


def generate_windows(
    sim: Simulator, state: MarketState, until_ms: int, step_ms: int, data: PublicData
) -> tuple[MarketState, list[TickWindow]]:
    """Advance ``state`` one 6-hour window at a time up to ``until_ms``.

    Index 0 of a window is the price at its start; the price at its end belongs to the
    next window. Generated prices and events are merged into ``data``.
    """
    if state.t_ms % WINDOW_MS != 0:
        raise ValueError("state time is not aligned to a 6-hour window")
    if WINDOW_MS % step_ms != 0:
        raise ValueError("step_ms must divide the 6-hour window")
    ids = [c.id for c in sim.universe.companies]
    windows: list[TickWindow] = []
    while state.t_ms < until_ms:
        start = state.t_ms
        prices = {cid: [price_kurus(state.companies[cid])] for cid in ids}
        state, out = sim.advance(state, start + WINDOW_MS, step_ms)
        for _, p in out.prices[:-1]:
            for cid in ids:
                prices[cid].append(p[cid])
        windows.append(TickWindow(start, step_ms, prices))
        times = [start] + [t for t, _ in out.prices[:-1]]
        data.add_prices({cid: list(zip(times, prices[cid], strict=True)) for cid in ids})
        announced = list(state.pending_dividends)  # public once announced
        data.add_events(out.news, out.earnings, out.dividends + announced, out.fund_navs)
    return state, windows


# --- files ----------------------------------------------------------------------------


def _write(path: Path, data: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.exists() and path.read_bytes() == data:
        return
    tmp = path.with_name(path.name + ".tmp")
    tmp.write_bytes(data)
    os.replace(tmp, path)


def _candles_doc(candles: dict[str, list[Candle]]) -> dict:
    return {cid: [[k.t_ms, k.o, k.h, k.l, k.c] for k in ks] for cid, ks in candles.items()}


def universe_doc(u: Universe) -> dict:
    return {
        "sectors": [{"id": s.id, "name_key": s.name_key, "risk": s.risk} for s in u.sectors],
        "companies": [
            {
                "id": c.id,
                "name": c.name,
                "sector_id": c.sector_id,
                "shares_outstanding": c.shares_outstanding,
                "dividend_yield": c.dividend_yield,
            }
            for c in u.companies
        ],
        "funds": [
            {"id": f.id, "name": f.name, "kind": f.kind, "sector_id": f.sector_id, "risk": f.risk}
            for f in u.funds
        ],
    }


def tick_path(start_ms: int) -> str:
    return f"ticks/{start_ms}.json.gz"


def tick_doc(universe: Universe, w: TickWindow) -> dict:
    return {
        "start_ms": w.start_ms,
        "step_ms": w.step_ms,
        "companies": [c.id for c in universe.companies],
        "prices": w.prices,
    }


def tick_bytes(universe: Universe, w: TickWindow) -> bytes:
    """The exact published bytes of a tick window file."""
    return gzip_bytes(canonical_json(tick_doc(universe, w)))


def _tick_files(out_dir: Path) -> dict[int, Path]:
    """Tick window files (``ticks/<digits>.json.gz``) by start time."""
    ticks_dir = Path(out_dir) / "ticks"
    found: dict[int, Path] = {}
    if ticks_dir.is_dir():
        for p in ticks_dir.iterdir():
            start_s = p.name.removesuffix(".json.gz")
            if p.is_file() and p.name.endswith(".json.gz") and start_s.isdigit():
                found[int(start_s)] = p
    return found


def clear_ticks(out_dir: Path) -> None:
    """Delete all tick window files (used by genesis so no foreign window survives)."""
    for p in _tick_files(out_dir).values():
        p.unlink()


MANIFEST = "manifest.json"
SIGNATURE = "manifest.sig"
PUBLIC_FILES = (
    MANIFEST,
    "universe.json",
    "candles/1m.json.gz",
    "candles/1h.json.gz",
    "candles/1d.json.gz",
    "news.json",
    "corporate.json",
    "funds.json",
)


def write_outputs(
    out_dir: Path,
    universe: Universe,
    data: PublicData,
    windows: list[TickWindow],
    now_ms: int,
    tick_seconds: int,
    signing_key: Ed25519PrivateKey | None = None,
) -> list[str]:
    """Write all public files; returns the published files (sorted relative paths).

    Order: data files, then ``manifest.json`` (with the SHA-256 of every other file),
    then ``manifest.sig``. Without ``signing_key`` (dev only) no signature is written
    and a stale one is removed.
    """
    out_dir = Path(out_dir)
    data.trim(now_ms)
    for w in windows:
        _write(out_dir / tick_path(w.start_ms), tick_bytes(universe, w))

    (out_dir / "ticks").mkdir(parents=True, exist_ok=True)
    listed: list[dict] = []
    for start, p in _tick_files(out_dir).items():
        if start + WINDOW_MS > now_ms - MANIFEST_KEEP_MS:
            listed.append({"start_ms": start, "end_ms": start + WINDOW_MS, "path": tick_path(start)})
        else:
            p.unlink()
    listed.sort(key=lambda w: w["start_ms"])

    _write(out_dir / "universe.json", canonical_json(universe_doc(universe)))
    for name, _, _ in _INTERVALS:
        _write(
            out_dir / "candles" / f"{name}.json.gz",
            gzip_bytes(canonical_json(_candles_doc(data.candles(name)))),
        )
    _write(out_dir / "news.json", canonical_json(data.news))
    _write(
        out_dir / "corporate.json",
        canonical_json({"earnings": data.earnings, "dividends": data.dividends}),
    )
    _write(out_dir / "funds.json", canonical_json(data.funds))
    data_files = sorted(
        [*(f for f in PUBLIC_FILES if f != MANIFEST), *(w["path"] for w in listed)]
    )
    manifest = {
        "schema_version": SCHEMA_VERSION,
        "generated_at_ms": now_ms,
        "tick_seconds": tick_seconds,
        "windows": listed,
        "files": {f: hashlib.sha256((out_dir / f).read_bytes()).hexdigest() for f in data_files},
    }
    # manifest last: a reader that sees it can trust the files it lists
    manifest_bytes = canonical_json(manifest)
    _write(out_dir / MANIFEST, manifest_bytes)
    if signing_key is None:
        (out_dir / SIGNATURE).unlink(missing_ok=True)
        return sorted([*data_files, MANIFEST])
    sig = base64.b64encode(sign(manifest_bytes, signing_key))
    _write(out_dir / SIGNATURE, sig)
    return sorted([*data_files, MANIFEST, SIGNATURE])


@dataclass(frozen=True)
class Previous:
    data: PublicData
    manifest: dict


def _read_json(path: Path) -> object:
    raw = path.read_bytes()
    if path.suffix == ".gz":
        raw = gzip.decompress(raw)
    return json.loads(raw.decode("utf-8"))


def read_previous(out_dir: Path) -> Previous:
    out_dir = Path(out_dir)
    try:
        manifest = _read_json(out_dir / "manifest.json")
        if manifest.get("schema_version") != SCHEMA_VERSION:  # type: ignore[union-attr]
            raise PublishError(f"unsupported schema_version in {out_dir / 'manifest.json'}")
        data = PublicData()
        for name, _, _ in _INTERVALS:
            doc = _read_json(out_dir / "candles" / f"{name}.json.gz")
            data.candles(name).update(
                {cid: [Candle(*k) for k in ks] for cid, ks in doc.items()}  # type: ignore[union-attr]
            )
        data.news = list(_read_json(out_dir / "news.json"))  # type: ignore[arg-type]
        corp = _read_json(out_dir / "corporate.json")
        data.earnings = list(corp["earnings"])  # type: ignore[index]
        data.dividends = list(corp["dividends"])  # type: ignore[index]
        data.funds = dict(_read_json(out_dir / "funds.json"))  # type: ignore[arg-type]
    except PublishError:
        raise
    except (OSError, ValueError, KeyError, TypeError, AttributeError) as exc:
        raise PublishError(f"previous output in {out_dir} is missing or unreadable: {exc}") from exc
    return Previous(data, manifest)  # type: ignore[arg-type]


def published_end_ms(manifest: dict) -> int | None:
    """End of the last published window."""
    ends = [w.get("end_ms") for w in manifest.get("windows", [])]
    return max((e for e in ends if isinstance(e, int)), default=None)


def _check_ticks(universe: Universe, windows: list[TickWindow], out_dir: Path) -> None:
    differing = []
    for w in windows:
        path = Path(out_dir) / tick_path(w.start_ms)
        if not path.is_file():
            continue  # it left the site before
        try:
            live = _read_json(path)
        except (OSError, EOFError, ValueError, zlib.error) as exc:
            raise PublishError(f"published tick window {w.start_ms} is unreadable") from exc
        if live != tick_doc(universe, w):
            differing.append(w.start_ms)
    if differing:
        raise PublishError(
            f"the prices made again for the tick windows {differing} differ from the published "
            f'ones; nothing was written, see docs/runbook.md, "{RUNBOOK_SWITCH}"'
        )


def _same_candle(live: Candle, again: Candle, start_ms: int) -> bool:
    """``again`` holds only the prices from ``start_ms`` on; both end at the same moment."""
    if live.t_ms >= start_ms:
        return live == again
    return (
        live.t_ms == again.t_ms and live.h >= again.h and live.l <= again.l and live.c == again.c
    )


def _differences(live: PublicData, again: PublicData, start_ms: int, generated_at: int) -> list[str]:
    """What in ``again``, made from ``start_ms`` to the published end, is not in ``live``.

    ``live`` was trimmed at ``generated_at``. universe.json holds names, not market data.
    """
    after = max(start_ms, generated_at - EVENTS_KEEP_MS)
    announced = generated_at - DIVIDENDS_KEEP_MS

    def events(rows: list[dict]) -> list[dict]:
        return [r for r in rows if r["time_ms"] > after]

    def dividends(rows: list[dict]) -> list[dict]:
        # Before #47 the engine also published dividends of zero, which pay nothing.
        return [
            d for d in rows
            if d["ex_ms"] > start_ms
            and d["announce_ms"] > announced
            and d["amount_per_share_kurus"] > 0
        ]

    def navs(funds: dict[str, list[list[int]]]) -> dict[str, list[list[int]]]:
        late = {fid: [n for n in rows if n[0] > start_ms] for fid, rows in funds.items()}
        return {fid: rows for fid, rows in late.items() if rows}

    found = []
    # Rows as published: two follow-ups with the same moment and id are one row.
    if events(live.news) != events(again.news):
        found.append("news")
    if events(live.earnings) != events(again.earnings):
        found.append("earnings")
    if dividends(live.dividends) != dividends(again.dividends):
        found.append("dividends")
    if navs(live.funds) != navs(again.funds):
        found.append("funds")
    keep = {"1m": CANDLES_1M_KEEP_MS, "1h": CANDLES_1H_KEEP_MS}
    for name, interval, _ in _INTERVALS:
        first = start_ms - interval + 1
        if name in keep:
            first = max(first, generated_at - keep[name])
        a, b = live.candles(name), again.candles(name)
        for cid in sorted(a.keys() | b.keys()):
            x, y = trim(a.get(cid, []), first), trim(b.get(cid, []), first)
            if len(x) != len(y) or not all(map(_same_candle, x, y, repeat(start_ms))):
                found.append(f"{name} candles")
                break
    return found


def advance_published(
    sim: Simulator,
    state: MarketState,
    until_ms: int,
    step_ms: int,
    prev: Previous,
    out_dir: Path,
) -> tuple[MarketState, list[TickWindow]]:
    """``generate_windows`` on top of a publication that may be ahead of ``state``.

    Published market data never changes. What lies between the state and the published end is
    made again and only compared; raises PublishError when ticks, candles, news, earnings,
    dividends or fund NAVs differ. New data starts at the published end. Writes nothing.
    Opened JSON is compared, not the compressed bytes, which depend on the zlib version.
    """
    for w in prev.manifest.get("windows", []):
        if not (Path(out_dir) / tick_path(w["start_ms"])).is_file():
            raise PublishError(f"published tick window {w['start_ms']} is missing in {out_dir}")
    start = state.t_ms
    end = published_end_ms(prev.manifest) or 0
    if not start < min(end, until_ms):
        return generate_windows(sim, state, until_ms, step_ms, prev.data)
    generated_at = prev.manifest.get("generated_at_ms")
    if type(generated_at) is not int:
        raise PublishError("previous manifest has no generated_at_ms")

    again = PublicData()
    state, windows = generate_windows(sim, state, end, step_ms, again)
    _check_ticks(sim.universe, windows, out_dir)
    differences = _differences(prev.data, again, start, generated_at)
    if differences:
        raise PublishError(
            f"the {', '.join(differences)} made again between {start} and {end} differ from the "
            f'published ones; nothing was written, see docs/runbook.md, "{RUNBOOK_SWITCH}"'
        )
    state, new = generate_windows(sim, state, until_ms, step_ms, prev.data)
    return state, windows + new


_TICK_RE = re.compile(r"ticks/[0-9]+\.json\.gz")
_ALLOWED_FIXED = frozenset(f for f in PUBLIC_FILES if f != MANIFEST)


def _allowed_path(rel: str) -> bool:
    return rel in _ALLOWED_FIXED or _TICK_RE.fullmatch(rel) is not None


def _has_symlink(out_dir: Path, rel: str) -> bool:
    path = out_dir
    for part in rel.split("/"):
        path = path / part
        if path.is_symlink():
            return True
    return False


def verify_site(out_dir: Path, public_text: str) -> dict:
    """Verify signature, per-file SHA-256 and the exact file set; returns the manifest."""
    out_dir = Path(out_dir)
    parse_public_key(public_text)  # configuration errors (UsageError) come first
    try:
        manifest_bytes = (out_dir / MANIFEST).read_bytes()
        sig = base64.b64decode((out_dir / SIGNATURE).read_bytes().strip(), validate=True)
    except FileNotFoundError as exc:
        raise IntegrityError(f"{exc.filename} is missing") from exc
    except (OSError, binascii.Error, ValueError) as exc:
        raise IntegrityError("manifest or its signature is unreadable") from exc
    verify(manifest_bytes, sig, public_text)
    try:
        manifest = json.loads(manifest_bytes.decode("utf-8"))
        files = manifest["files"]
        if not isinstance(files, dict):
            raise TypeError("files")
    except (ValueError, KeyError, TypeError) as exc:
        raise IntegrityError("manifest has no valid files table") from exc
    for rel, digest in files.items():
        if not _allowed_path(rel) or _has_symlink(out_dir, rel):
            raise IntegrityError(f"manifest lists an invalid path: {rel!r}")
        try:
            actual = hashlib.sha256((out_dir / rel).read_bytes()).hexdigest()
        except OSError as exc:
            raise IntegrityError(f"listed file {rel} is missing or unreadable") from exc
        if actual != digest:
            raise IntegrityError(f"file {rel} does not match its hash")
    missing = _ALLOWED_FIXED - set(files)
    try:
        listed = {w["path"] for w in manifest.get("windows", [])}
    except (KeyError, TypeError, AttributeError) as exc:
        raise IntegrityError("manifest has a malformed windows table") from exc
    missing |= listed - set(files)
    if missing:
        raise IntegrityError(f"manifest does not list required files: {sorted(missing)}")
    present = {p.relative_to(out_dir).as_posix() for p in out_dir.rglob("*") if p.is_file()}
    extra = present - set(files) - {MANIFEST, SIGNATURE}
    if extra:
        raise IntegrityError(f"unlisted files present: {sorted(extra)}")
    return manifest
