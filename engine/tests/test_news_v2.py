import hashlib
import json
import re
from collections import Counter
from dataclasses import FrozenInstanceError, replace
from itertools import pairwise
from statistics import median

import pytest

from market_engine import news_v2
from market_engine.config import load_config
from market_engine.corporate import earnings_surprise, earnings_time
from market_engine.model import params_v2
from market_engine.news import load_templates as load_old_templates
from market_engine.news_v2 import (
    LIVE_SCHEDULE,
    MODELS,
    Effect,
    Hour,
    NewsModel,
    earnings_effects,
    events_of_hour,
    load_templates,
)
from market_engine.rng import Rng
from market_engine.universe import build_universe

START_MS = 1_798_761_600_000
MINUTE_MS = 60_000
HOUR_MS = 3_600_000
DAY_MS = 86_400_000
U = build_universe()
MODEL = NewsModel(2)
SEED = b"plan6a-test-seed-0001"


def _effect(shape, duration_ms, halflife_ms=300_000):
    return Effect(
        START_MS,
        START_MS + duration_ms,
        mean=0.01,
        sd=0.02,
        shape=shape,
        halflife_ms=halflife_ms,
    )


@pytest.mark.parametrize(
    ("minute", "share"),
    [
        (-1, 0.0),
        (0, 0.0),
        (1, 0.129481),
        (5, 0.500122),
        (10, 0.750183),
        (30, 0.984615),
        (60, 1.0),
        (90, 1.0),
    ],
)
def test_decay_part(minute, share):
    effect = _effect("decay", 60 * MINUTE_MS)
    assert effect.part(START_MS + minute * MINUTE_MS) == pytest.approx(share, abs=1e-6)


@pytest.mark.parametrize(
    ("day", "share"), [(-1, 0.0), (0, 0.0), (7, 0.333333), (21, 1.0), (30, 1.0)]
)
def test_linear_part(day, share):
    effect = _effect("linear", 21 * DAY_MS)
    assert effect.part(START_MS + day * DAY_MS) == pytest.approx(share, abs=1e-6)


@pytest.mark.parametrize("shape", ["linear", "decay"])
def test_part_is_exact_at_the_ends_and_never_decreases(shape):
    effect = _effect(shape, 60 * MINUTE_MS)
    shares = [effect.part(START_MS + s * 1000) for s in range(-10, 3611, 10)]
    assert shares[:2] == [0.0, 0.0]
    assert shares[-2:] == [1.0, 1.0]
    # Strictly rising inside the window: no 10 second tick has a negative variance share.
    inside = shares[1:-1]
    assert all(a < b for a, b in pairwise(inside))


@pytest.mark.parametrize("shape", ["linear", "decay"])
def test_zero_duration_is_complete_at_its_moment(shape):
    effect = _effect(shape, 0)
    assert effect.part(START_MS - 1) == 0.0
    assert effect.part(START_MS) == 1.0
    assert effect.part(START_MS + 1) == 1.0


def test_effect_moves_the_value_unless_told_otherwise():
    assert _effect("linear", MINUTE_MS).price_only is False


def test_effect_rejects_an_unknown_shape():
    with pytest.raises(ValueError, match="shape"):
        _effect("cubic", MINUTE_MS)


def test_effect_rejects_an_end_before_its_start():
    with pytest.raises(ValueError, match="end"):
        _effect("linear", -1)


def test_decay_half_life_belongs_to_the_effect():
    effect = _effect("decay", 60 * MINUTE_MS, halflife_ms=600_000)
    # (1 - 0.5^(10/10)) / (1 - 0.5^(60/10)) = 0.5 / 0.984375
    assert effect.part(START_MS + 10 * MINUTE_MS) == pytest.approx(0.507937, abs=1e-6)


@pytest.mark.parametrize("halflife_ms", [None, 0, -1])
def test_decay_needs_a_half_life(halflife_ms):
    with pytest.raises(ValueError, match="half-life"):
        _effect("decay", MINUTE_MS, halflife_ms)
    assert _effect("linear", MINUTE_MS, None).part(START_MS + 30_000) == 0.5


# --- One year of events of the test seed -------------------------------------------------


@pytest.fixture(scope="module")
def year():
    rng = Rng(SEED)
    return [
        events_of_hour(U, rng, START_MS + h * HOUR_MS, MODEL, from_ms=0) for h in range(365 * 24)
    ]


@pytest.fixture(scope="module")
def year_news(year):
    return sorted((e for hour in year for e in hour.news), key=lambda e: (e.time_ms, e.id))


@pytest.fixture(scope="module")
def year_leaks(year):
    """(news item, leak effect) pairs; a leak ends when its news item comes out."""
    found = []
    for hour in year:
        for e in hour.news:
            found += [
                (e, x)
                for company_id, x in hour.effects
                if company_id == e.company_id
                and x.shape == "linear"
                and not x.price_only
                and x.end_ms == e.time_ms
            ]
    return sorted(found, key=lambda pair: pair[0].time_ms)


@pytest.fixture(scope="module")
def year_fakes(year):
    return [(cid, x) for hour in year for cid, x in hour.effects if x.price_only]


def test_first_four_news_items(year_news):
    assert [
        ((e.time_ms - START_MS) / 1000, e.kind, e.template_id, e.company_id)
        for e in year_news[:4]
    ] == [
        (13_310, "rumor", "rumor_new_invention", "SFBT"),
        (19_130, "rumor_confirmed", "rumor_confirmed_documents", "SFBT"),
        (35_970, "rumor", "rumor_factory_stop", "LYLK"),
        (36_740, "rumor_denied", "rumor_denied_source", "LYLK"),
    ]
    assert [e.effect for e in year_news[:4]] == pytest.approx(
        [0.033803, 0.014487, -0.059954, 0.059954], abs=1e-6
    )
    assert year_news[3].effect == -year_news[2].effect
    assert year_news[0].id == "1798774910000-SFBT-rumor_new_invention"
    assert year_news[1].id == "1798780730000-SFBT-rumor_confirmed_documents"
    assert year_news[1].follow_up_of == "1798774910000-SFBT-rumor_new_invention"


def test_counts_of_one_year(year_news, year_leaks, year_fakes):
    assert Counter(e.kind for e in year_news) == {
        "rumor": 1778,
        "rumor_confirmed": 1228,
        "rumor_denied": 550,
        "fundamental": 1434,
        "long_term": 279,
        "major": 51,
        "sector": 349,
    }
    assert len(year_news) == 5669
    assert len({e.id for e in year_news}) == 5669
    assert len(year_fakes) == 1086
    assert len(year_leaks) == 438
    assert sum(e.kind == "major" for e, _ in year_leaks) == 15
    assert {e.kind for e, _ in year_leaks} == {"fundamental", "major", "long_term"}


def test_first_three_leaks(year_leaks):
    assert [
        (
            (e.time_ms - START_MS) / 1000,
            e.template_id,
            e.company_id,
            (x.end_ms - x.start_ms) // MINUTE_MS,
        )
        for e, x in year_leaks[:3]
    ] == [
        (37_590, "recall", "RYHZ", 38),
        (72_190, "new_product", "EKTF", 107),
        (112_920, "contract_win", "GVRC", 102),
    ]
    assert [x.mean for _, x in year_leaks[:3]] == pytest.approx(
        [-0.001741, 0.004273, 0.002997], abs=1e-6
    )
    assert [e.effect for e, _ in year_leaks[:3]] == pytest.approx(
        [-0.020101, 0.021482, 0.014302], abs=1e-6
    )


CLASS_FACTOR = {1: 0.7, 2: 1.0, 3: 1.25}


def _unscaled(company_id, value):
    return abs(value) / CLASS_FACTOR[U.company(company_id).vol_class]


def test_leaks_and_fake_moves_have_the_same_look(year_leaks, year_fakes):
    leaks = [(e.company_id, x) for e, x in year_leaks]
    for moves in (leaks, year_fakes):
        sizes = [_unscaled(cid, x.mean) for cid, x in moves]
        assert 0.00225 <= min(sizes) < 0.0024
        assert 0.0081 < max(sizes) <= 0.00825
        minutes = [(x.end_ms - x.start_ms) / MINUTE_MS for _, x in moves]
        assert 30 <= min(minutes) < 32
        assert 118 < max(minutes) <= 120
        assert {(x.shape, x.sd) for _, x in moves} == {("linear", 0.0)}
        up = sum(x.mean > 0 for _, x in moves) / len(moves)
        assert 0.4 < up < 0.6
    for e, x in year_leaks:
        assert (x.mean > 0) == (e.effect > 0)


def test_every_rumor_gets_exactly_one_follow_up(year_news):
    rumors = {e.id: e for e in year_news if e.kind == "rumor"}
    follow_ups = [e for e in year_news if e.kind in ("rumor_confirmed", "rumor_denied")]
    assert Counter(e.follow_up_of for e in follow_ups) == dict.fromkeys(rumors, 1)
    assert sum(e.follow_up_of is not None for e in year_news) == len(follow_ups)
    delays = []
    for e in follow_ups:
        rumor = rumors[e.follow_up_of]
        assert (e.company_id, e.sector_id, e.params) == (rumor.company_id, None, rumor.params)
        delays.append((e.time_ms - rumor.time_ms) / MINUTE_MS)
        if e.kind == "rumor_denied":
            assert e.effect == -rumor.effect
        else:
            assert e.effect == pytest.approx(rumor.effect * 3 / 7, rel=1e-12)
    assert min(delays) >= 10
    assert max(delays) <= 1440
    assert 100 <= median(delays) <= 145
    confirmed = sum(e.kind == "rumor_confirmed" for e in follow_ups)
    assert 0.65 <= confirmed / len(follow_ups) <= 0.75


def test_all_moments_are_on_the_ten_second_grid(year, year_news):
    assert all(e.time_ms % 10_000 == 0 for e in year_news)
    for hour in year:
        for _, x in hour.effects:
            assert x.start_ms % 10_000 == 0
            assert x.end_ms % 10_000 == 0


def test_strength_ranges(year_news, year_leaks):
    leaks = {e.id: x.mean for e, x in year_leaks}
    ranges = {
        "fundamental": (0.015, 0.055),
        "major": (0.10, 0.20),
        "long_term": (0.02, 0.05),
        "rumor": (0.021, 0.049),  # 0.7 x (0.03, 0.07)
    }
    class_2_major = 0
    for e in year_news:
        if e.kind in ranges:
            low, high = ranges[e.kind]
            size = _unscaled(e.company_id, e.effect + leaks.get(e.id, 0.0))
            assert low - 1e-12 <= size <= high + 1e-12
            class_2_major += e.kind == "major" and U.company(e.company_id).vol_class == 2
        elif e.kind == "sector":
            assert 0.01 <= abs(e.effect) <= 0.03
    assert class_2_major > 0


def test_direction_follows_the_template(year_news):
    direction = {t.id: t.direction for t in load_templates("news_templates_v2.json")}
    for e in year_news:
        if e.follow_up_of is None:
            assert (e.effect > 0) == (direction[e.template_id] == "up")
    assert {e.template_id for e in year_news} == set(direction)


def test_hours_do_not_depend_on_the_order_they_are_asked_for(year):
    rng = Rng(SEED)
    for h in reversed(range(300)):
        hour = events_of_hour(U, rng, START_MS + h * HOUR_MS, MODEL, from_ms=0)
        assert hour == year[h]


def test_hour_news_is_sorted_by_time_and_id(year):
    for hour in year:
        assert list(hour.news) == sorted(hour.news, key=lambda e: (e.time_ms, e.id))


def test_removing_a_company_leaves_the_others_unchanged():
    smaller = replace(U, companies=tuple(c for c in U.companies if c.id != "SFBT"))
    for h in range(24 * 14):
        full = events_of_hour(U, Rng(SEED), START_MS + h * HOUR_MS, MODEL, 0)
        less = events_of_hour(smaller, Rng(SEED), START_MS + h * HOUR_MS, MODEL, 0)
        assert less.news == tuple(e for e in full.news if e.company_id != "SFBT")
        assert less.effects == tuple(x for x in full.effects if x[0] != "SFBT")


# --- Chosen draws ------------------------------------------------------------------------


class ScriptedRng:
    """Draws by (stream, index); every other draw is 0.999, which means "nothing happens"."""

    def __init__(self, draws, normal=0.0):
        self.draws = draws
        self.z = normal
        self.asked = []

    def uniform(self, stream, t_ms, k=0):
        assert t_ms == START_MS
        return self.draws.get((stream, k), 0.999)

    def normal(self, stream, t_ms, k=0):
        self.asked.append((stream, t_ms, k))
        return self.z


def _news_draws(company_id, kind_u, *, slot_u=0.5, strength_u=0.5, template_u=0.0):
    return {
        (f"n2|{company_id}", 0): 0.0,
        (f"n2|{company_id}", 1): template_u,
        (f"n2|{company_id}", 2): strength_u,
        (f"n2|{company_id}", 3): slot_u,
        (f"n2-kind|{company_id}", 0): kind_u,
    }


def _hour(draws, from_ms=0, until_ms=None, model=MODEL):
    return events_of_hour(U, ScriptedRng(draws), START_MS, model, from_ms, until_ms)


HALF_PAST = START_MS + 30 * MINUTE_MS  # slot_u 0.5: slot 180 of 360


@pytest.mark.parametrize(
    ("u", "kind"),
    [
        (0.014, "major"),
        (0.016, "long_term"),
        (0.094, "long_term"),
        (0.096, "fundamental"),
        (0.49, "fundamental"),
        (0.51, "rumor"),
    ],
)
def test_kind_cuts(u, kind):
    assert _hour(_news_draws("NBZM", u)).news[0].kind == kind


@pytest.mark.parametrize(
    ("stream", "below", "above"),
    [("n2|NBZM", 0.0208, 0.0209), ("n2|food", 0.0083, 0.0084)],
)
def test_news_rates(stream, below, above):
    # 0.5 / 24 = 0.020833 per company and hour, 0.2 / 24 = 0.008333 per sector and hour
    assert len(_hour({(stream, 0): below}).news) >= 1
    assert _hour({(stream, 0): above}) == Hour(news=(), effects=())


def _run_on(start, end, mean, sd, shape):
    return (start, end, pytest.approx(mean, abs=1e-12), pytest.approx(sd, abs=1e-12), shape)


def _plain(effects):
    return [(x.start_ms, x.end_ms, x.mean, x.sd, x.shape) for x in effects]


# Class 3 company (factor 1.25), middle strength, first template of the kind.
@pytest.mark.parametrize(
    ("kind_u", "jump", "run_on"),
    [
        (0.3, 0.04375, [(60, 0.004375, 0.0196875, "decay")]),
        (0.01, -0.1875, [(60, -0.01875, 0.084375, "decay")]),
        (
            0.05,
            0.04375,
            [
                (60, 0.004375, 0.0196875, "decay"),
                (21 * 24 * 60, 0.0175, 0.02625, "linear"),
            ],
        ),
    ],
)
def test_effects_after_company_news(kind_u, jump, run_on):
    hour = _hour(_news_draws("DRSU", kind_u))
    (event,) = hour.news
    assert event.time_ms == HALF_PAST
    assert event.effect == pytest.approx(jump, abs=1e-12)
    assert {cid for cid, _ in hour.effects} == {"DRSU"}
    assert _plain(x for _, x in hour.effects) == [
        _run_on(HALF_PAST, HALF_PAST + minutes * MINUTE_MS, mean, sd, shape)
        for minutes, mean, sd, shape in run_on
    ]
    assert not any(x.price_only for _, x in hour.effects)


@pytest.mark.parametrize(
    ("truth_u", "kind", "template", "jump", "sd"),
    [
        (0.69, "rumor_confirmed", "rumor_confirmed_company", 0.01875, 0.0028125),
        (0.71, "rumor_denied", "rumor_denied_company", -0.04375, 0.0065625),
    ],
)
def test_rumor_and_its_follow_up(truth_u, kind, template, jump, sd):
    draws = _news_draws("DRSU", 0.9) | {
        ("n2-resolve|DRSU", 0): truth_u,
        ("n2-resolve|DRSU", 1): 0.5,
        ("n2-resolve|DRSU", 2): 0.49,
    }
    hour = _hour(draws)
    rumor, follow_up = hour.news
    # 0.05 x 1.25 = 0.0625; 0.7 of it at once
    assert (rumor.kind, rumor.template_id) == ("rumor", "rumor_takeover")
    assert rumor.effect == pytest.approx(0.04375, abs=1e-12)
    assert (follow_up.kind, follow_up.template_id) == (kind, template)
    assert follow_up.effect == pytest.approx(jump, abs=1e-12)
    # 10 min x 144^0.5 = 2 hours
    resolved = HALF_PAST + 120 * MINUTE_MS
    assert follow_up.time_ms == resolved
    assert _plain(x for _, x in hour.effects) == [
        _run_on(HALF_PAST, HALF_PAST + 60 * MINUTE_MS, 0.0, 0.0065625, "decay"),
        _run_on(resolved, resolved + 60 * MINUTE_MS, 0.0, sd, "decay"),
    ]


def test_sector_news_moves_every_member_by_its_own_factor():
    draws = {("n2|energy", 0): 0.0, ("n2|energy", 1): 0.0, ("n2|energy", 2): 0.5}
    hour = _hour(draws | {("n2|energy", 3): 0.5})
    (event,) = hour.news
    assert (event.kind, event.company_id, event.sector_id) == ("sector", None, "energy")
    assert event.params == {"sector": "energy"}
    assert event.effect == pytest.approx(0.02, abs=1e-12)  # without a class factor
    assert [cid for cid, _ in hour.effects] == ["GNSK", "RZGL", "DRSU", "AKMH"]
    assert _plain(x for _, x in hour.effects) == [
        _run_on(HALF_PAST, HALF_PAST + 60 * MINUTE_MS, mean, sd, "decay")
        for mean, sd in [(0.002, 0.009), (0.002, 0.009), (0.0025, 0.01125), (0.0014, 0.0063)]
    ]


def test_template_index_covers_the_pool_and_stays_inside():
    picked = [
        _hour(_news_draws("NBZM", 0.01, template_u=u)).news[0].template_id
        for u in (0.24, 0.26, 0.51, 0.76, 1.0)
    ]
    assert picked == [
        "accounting_scandal", "license_revoked", "merger_offer", "breakthrough", "breakthrough",
    ]


def test_moment_stays_inside_the_hour():
    event = _hour(_news_draws("NBZM", 0.3, slot_u=1.0)).news[0]
    assert event.time_ms == START_MS + 3590 * 1000


def test_fake_move():
    draws = {
        ("n2-false|DRSU", 0): 0.0062,
        ("n2-false|DRSU", 1): 0.5,
        ("n2-false|DRSU", 2): 0.51,
        ("n2-false|DRSU", 3): 0.5,
        ("n2-false|DRSU", 4): 0.5001,
    }
    hour = _hour(draws)
    assert hour.news == ()
    ((company_id, move),) = hour.effects
    assert company_id == "DRSU"
    assert move.price_only is True
    # -0.15 x 0.035 x 1.25; 75 minutes and half a second, rounded down
    assert _plain([move]) == [
        _run_on(HALF_PAST, HALF_PAST + 75 * MINUTE_MS, -0.0065625, 0.0, "linear")
    ]
    up = _hour(draws | {("n2-false|DRSU", 2): 0.49}).effects[0][1]
    assert up.mean == pytest.approx(0.0065625, abs=1e-12)
    assert _hour(draws | {("n2-false|DRSU", 0): 0.0063}).effects == ()  # 0.15 / 24 = 0.00625


# --- Switch boundaries -------------------------------------------------------------------


def _leaked():
    return _news_draws("NBZM", 0.3) | {
        ("n2-leak|NBZM", 0): 0.24,
        ("n2-leak|NBZM", 1): 0.0,  # 30 minutes: from the start of the hour to the news
        ("n2-leak|NBZM", 2): 0.5,
    }


def test_leak_is_taken_from_the_jump():
    hour = _hour(_leaked())
    leak, after = [x for _, x in hour.effects]
    assert _plain([leak]) == [_run_on(START_MS, HALF_PAST, 0.00525, 0.0, "linear")]
    assert leak.price_only is False
    assert hour.news[0].effect == pytest.approx(0.035 - 0.00525, abs=1e-12)
    # What comes later is measured by the whole strength, leaked or not.
    assert (after.mean, after.sd) == (pytest.approx(0.0035), pytest.approx(0.01575))
    assert len(_hour(_leaked() | {("n2-leak|NBZM", 0): 0.26}).effects) == 1


@pytest.mark.parametrize(
    ("from_ms", "leaked"),
    [(START_MS - 1, True), (START_MS, False), (START_MS + 1, False), (HALF_PAST - 1, False)],
)
def test_leak_must_start_after_the_switch(from_ms, leaked):
    hour = _hour(_leaked(), from_ms=from_ms)
    (event,) = hour.news
    assert event.effect == pytest.approx(0.02975 if leaked else 0.035, abs=1e-12)
    assert len(hour.effects) == (2 if leaked else 1)


@pytest.mark.parametrize("draws", [
    _news_draws("NBZM", 0.3),
    _news_draws("NBZM", 0.9),
    {("n2|energy", 0): 0.0, ("n2|energy", 3): 0.5},
    {("n2-false|NBZM", 0): 0.0, ("n2-false|NBZM", 3): 0.5},
])
def test_first_items_lie_after_from_and_up_to_until(draws):
    nothing = Hour(news=(), effects=())
    whole = _hour(draws)
    assert whole != nothing
    assert _hour(draws, from_ms=HALF_PAST - 1) == whole
    assert _hour(draws, from_ms=HALF_PAST) == nothing
    assert _hour(draws, until_ms=HALF_PAST) == whole
    assert _hour(draws, until_ms=HALF_PAST - 1) == nothing


def test_a_rumor_before_until_keeps_its_later_follow_up():
    hour = _hour(_news_draws("NBZM", 0.9), until_ms=HALF_PAST)
    assert [e.kind for e in hour.news] == ["rumor", "rumor_denied"]
    assert hour.news[1].time_ms > HALF_PAST


# --- Earnings ----------------------------------------------------------------------------


def test_earnings_effects():
    rng = ScriptedRng({}, normal=2.0)
    # Weeks count from Monday 1970-01-05; DRSU reports on Sunday, 06:00 UTC.
    (effect,) = earnings_effects(MODEL, U.company("DRSU"), rng, 2974)
    report_ms = 345_600_000 + 2974 * 7 * DAY_MS + 6 * DAY_MS + 6 * HOUR_MS
    assert rng.asked == [("earn|DRSU", report_ms, 0)]
    # surprise 0.15 x 2 = 0.30; 0.25 x 0.30 x 1.25 = 0.09375
    assert _plain([effect]) == [
        _run_on(report_ms, report_ms + 60 * MINUTE_MS, 0.009375, 0.0421875, "decay")
    ]
    assert effect.price_only is False


# --- Frozen inputs and templates ---------------------------------------------------------


def test_model_is_frozen_and_live_from_28_december():
    assert MODELS == {2: NewsModel(2)}
    # 2026-12-28T00:00:00Z. Published prices depend on this row: never change it.
    assert LIVE_SCHEDULE == ((2, 1798416000000),)
    with pytest.raises(FrozenInstanceError):
        MODEL.accuracy = 0.8


def test_the_committed_schedule_is_usable():
    # Unknown models, unaligned times and a wrong order would stop the first run after a merge.
    rows = news_v2._live_schedule()
    assert [(model.version, from_ms) for model, from_ms in rows] == list(LIVE_SCHEDULE)


def test_another_version_uses_its_own_streams_and_constants():
    draws = {(s.replace("n2", "n3"), k): u for (s, k), u in _news_draws("NBZM", 0.3).items()}
    assert _hour(draws).news == ()
    model = NewsModel(3, after_halflife_ms=600_000)
    ((_, effect),) = _hour(draws, model=model).effects
    assert effect.halflife_ms == 600_000
    ((_, effect),) = _hour(_news_draws("NBZM", 0.3)).effects
    assert effect.halflife_ms == 300_000


# Named one by one: a new field with a neutral default does not change version 2.
FROZEN_MODEL_FIELDS = (
    "version", "accuracy", "templates", "company_news_per_day", "sector_news_per_day",
    "kind_cuts", "fundamental_strength", "major_strength", "long_term_strength",
    "rumor_strength", "sector_strength", "class_factors", "after_ms", "after_halflife_ms",
    "after_mean", "after_sd", "long_term_ms", "long_term_mean", "long_term_sd", "rumor_jump",
    "confirmed_jump", "rumor_after_sd", "resolve_min_ms", "resolve_ratio", "leak_probability",
    "false_moves_per_day", "move_share", "move_strength", "move_min_ms", "move_max_ms",
    "earnings_share", "value_vol", "noise_std",
)
FROZEN_PARAMS = (
    "drift_per_day", "value_vol", "reversion", "price_vol", "rumor_halflife_days", "log_floor",
)


def _computed_inputs(c):
    """What the engine computes for a company from constants outside the model."""
    params = params_v2(c, MODEL.value_vol, MODEL.noise_std)
    surprise = earnings_surprise(c, ScriptedRng({}, normal=1.0), 0)
    # 12 digits: the last bits of log() may differ between platforms
    return [
        *(f"{getattr(params, name):.12g}" for name in FROZEN_PARAMS),
        earnings_time(c, 0),
        f"{surprise:.12g}",
    ]


def test_inputs_of_model_2_are_frozen():
    frozen = {
        "model": {name: getattr(MODELS[2], name) for name in FROZEN_MODEL_FIELDS},
        "templates": [
            [i, t.id, t.kind, t.direction]
            for i, t in enumerate(load_templates("news_templates_v2.json"))
        ],
        "universe": [[c.id, c.vol_class, c.sector_id, c.earnings_weekday] for c in U.companies],
        "computed": [[c.id, *_computed_inputs(c)] for c in U.companies],
    }
    data = json.dumps(frozen, sort_keys=True, separators=(",", ":")).encode()
    assert hashlib.sha256(data).hexdigest() == (
        "f84b203805faf2c0a3a0251915dea33f14a98d1dd4a23d34831ce91cc1e1963c"
    ), "inputs of a live model changed: open a new model version and a new switch time"


def test_config_accuracy_is_the_share_of_confirmed_rumors():
    version = LIVE_SCHEDULE[-1][0] if LIVE_SCHEDULE else max(MODELS)
    assert load_config().signal_accuracy == MODELS[version].accuracy == 0.7


NEW_TEMPLATES = [
    ("accounting_scandal", "major", "down",
     "{company} hesaplarında büyük bir usulsüzlük ortaya çıktı."),
    ("license_revoked", "major", "down", "{company} ana ürününün satış iznini kaybetti."),
    ("merger_offer", "major", "up", "{company} için resmi satın alma teklifi geldi."),
    ("breakthrough", "major", "up",
     "{company} sektörü değiştirecek bir buluşu resmen duyurdu."),
    ("new_factory", "long_term", "up",
     "{company} yeni bir fabrika kuruyor, üretim aylar içinde artacak."),
    ("research_program", "long_term", "up",
     "{company} uzun soluklu bir araştırma programı başlattı."),
    ("strong_rival", "long_term", "down",
     "{company} karşısında güçlü bir rakip pazara girdi."),
    ("aging_products", "long_term", "down",
     "{company} ürünleri eskiyor, müşteriler yavaş yavaş azalıyor."),
    ("rumor_confirmed_company", "rumor_confirmed", None, "{company} söylentiyi doğruladı."),
    ("rumor_confirmed_documents", "rumor_confirmed", None,
     "{company} hakkındaki söylenti belgelerle doğrulandı."),
    ("rumor_denied_company", "rumor_denied", None, "{company} söylentiyi yalanladı."),
    ("rumor_denied_source", "rumor_denied", None,
     "{company} hakkındaki söylentinin asılsız olduğu ortaya çıktı."),
]


def test_templates():
    templates = load_templates("news_templates_v2.json")
    assert len(templates) == 32
    assert len({t.id for t in templates}) == 32
    rows = [(t.id, t.kind, t.direction, t.text_tr) for t in templates]
    # The old ending "açıklama bekleniyor" promised a result; no rumor may hint at its follow-up.
    changed = {"rumor_record_sales": "İddiaya göre {company} rekor satış yaptı."}
    assert rows[:20] == [
        (t.id, t.kind, t.direction, changed.get(t.id, t.text_tr)) for t in load_old_templates()
    ]
    assert rows[20:] == NEW_TEMPLATES
    for t in templates:
        place = "{sector}" if t.kind == "sector" else "{company}"
        assert re.findall(r"\{[^}]*\}", t.text_tr) == [place]
        assert "{" not in t.text_tr.replace(place, "")
        assert "}" not in t.text_tr.replace(place, "")
