import re

from market_engine.news import HOUR_MS, load_templates, news_for_hour
from market_engine.rng import Rng
from market_engine.universe import build_universe

SEED = b"news-test-seed-0123456789"
DAY = 24 * HOUR_MS
RANGES = {"fundamental": (0.03, 0.10), "rumor": (0.04, 0.12), "sector": (0.02, 0.06)}


def test_templates_valid():
    ts = load_templates()
    assert len({t.id for t in ts}) == len(ts)
    for kind, minimum in (("fundamental", 8), ("rumor", 8), ("sector", 4)):
        for d in ("up", "down"):
            n = sum(1 for t in ts if t.kind == kind and t.direction == d)
            assert n >= minimum // 2, (kind, d)
    for t in ts:
        assert t.kind in RANGES and t.direction in ("up", "down")
        names = set(re.findall(r"\{(\w+)\}", t.text_tr))
        assert names == ({"sector"} if t.kind == "sector" else {"company"}), t.id
        assert "{" not in re.sub(r"\{\w+\}", "", t.text_tr)
        assert t.strength == RANGES[t.kind]


def test_news_is_pure():
    u = build_universe()
    hours = list(range(0, 200 * HOUR_MS, HOUR_MS))
    first = {h: news_for_hour(u, Rng(SEED), h, 0.7) for h in hours}
    r2 = Rng(SEED)
    for h in reversed(hours):
        assert news_for_hour(u, r2, h, 0.7) == first[h]


def _all(days, acc=0.7):
    u, r = build_universe(), Rng(SEED)
    out = []
    for h in range(0, days * DAY, HOUR_MS):
        out.extend(news_for_hour(u, r, h, acc))
    return out


def test_rates_and_mix():
    evs = _all(60)
    company = [e for e in evs if e.company_id]
    sector = [e for e in evs if not e.company_id]
    assert abs(len(company) - 600) <= 60
    assert abs(len(sector) - 5 * 0.2 * 60) <= 0.25 * 60
    fund = sum(1 for e in company if e.kind == "fundamental")
    assert abs(fund / len(company) - 0.4) <= 0.06
    assert len({e.time_ms % HOUR_MS for e in evs}) > 150
    used = {e.template_id for e in evs}
    assert used == {t.id for t in load_templates()}


def test_signal_accuracy():
    u, r = build_universe(), Rng(SEED)
    tpl = {t.id: t for t in load_templates()}
    total = right = 0
    for h in range(0, 3 * 365 * DAY, HOUR_MS):
        for e in news_for_hour(u, r, h, 0.7):
            if e.kind != "rumor":
                continue
            total += 1
            if (e.effect > 0) == (tpl[e.template_id].direction == "up"):
                right += 1
    assert total > 500
    assert 0.65 <= right / total <= 0.75


def test_fundamental_effect_matches_direction():
    tpl = {t.id: t for t in load_templates()}
    seen = {"fundamental": 0, "sector": 0}
    for e in _all(120):
        if e.kind == "rumor":
            continue
        t = tpl[e.template_id]
        seen[e.kind] += 1
        assert (e.effect > 0) == (t.direction == "up")
        assert t.strength[0] <= abs(e.effect) <= t.strength[1]
        if e.kind == "sector":
            assert e.company_id is None and e.params == {"sector": e.sector_id}
        else:
            assert e.sector_id is None and e.params == {"company": e.company_id}
    assert all(seen.values())


def test_times_on_grid_and_inside_hour():
    u, r = build_universe(), Rng(SEED)
    for h in range(0, 30 * DAY, HOUR_MS):
        evs = news_for_hour(u, r, h, 0.7)
        assert evs == sorted(evs, key=lambda e: (e.time_ms, e.id))
        for e in evs:
            assert h <= e.time_ms < h + HOUR_MS
            assert e.time_ms % 10_000 == 0
            assert e.id.startswith(f"{e.time_ms}-")
