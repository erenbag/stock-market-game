"""The new news model leaves no simple rule with a certain profit.

Eight fixed seeds x 46 days in steps of one minute, before commission (a round trip
costs 0.20 %). The first tick of an item is here the first full minute after it.

The upper bounds of the ten trading rules are about four standard errors wide: they
catch a big mistake, not a small edge. A return after a fall without news is caught
by the slope test. Change no bound because a test fails: look for the cause first.
"""

import math
from itertools import accumulate, pairwise
from statistics import fmean

import pytest
from edge_markets import (
    CLASS_OF,
    DAY,
    DAYS,
    END,
    HOUR,
    IDS,
    MEMBERS,
    simulate_all,
)

pytestmark = pytest.mark.slow  # ~30 s on 8 cores, ~105 s on 4

SEEDS = [f"news-edge-seed-{i:04d}".encode() for i in range(1, 9)]
NEWS = ("fundamental", "major", "long_term", "sector")
# What the noise of a class is multiplied by (vol_class 1, 2, 3).
NOISE = {1: 0.6, 2: 1.0, 3: 1.6}


@pytest.fixture(scope="module")
def markets():
    return simulate_all(SEEDS)


def _items(markets, kinds, last):
    """Items of these kinds whose trade, ``last`` minutes after the first one, fits in."""
    return [
        (m, x) for m in markets for x in m.items if x.kind in kinds and x.first + last <= END
    ]


def _signed(markets, kinds, buy, sell):
    """Mean log change in the direction of the news between two delays (minutes)."""
    return fmean(
        x.sign * m.change(x.company, x.first + buy, x.first + sell)
        for m, x in _items(markets, kinds, sell)
    )


def _jump(markets, kind):
    return fmean(
        x.sign * m.change(x.company, x.before, x.first) for m, x in _items(markets, (kind,), 0)
    )


# --- How the price takes in an item ------------------------------------------------------


def test_the_price_takes_in_most_of_the_news_at_once(markets):
    items = _items(markets, ("fundamental",), HOUR)
    assert len(items) > 1000
    first = fmean(x.sign * m.change(x.company, x.before, x.first) for m, x in items)
    hour = fmean(x.sign * m.change(x.company, x.before, x.first + HOUR) for m, x in items)
    assert 0.80 <= first / hour <= 1.00


def test_nothing_is_left_half_an_hour_after_the_news(markets):
    assert -0.0015 < _signed(markets, NEWS, 30, 30 + 3 * HOUR) < 0.0015


def test_one_minute_after_the_news_little_is_left(markets):
    assert 0.0 < _signed(markets, NEWS, 1, 1 + 3 * HOUR) < 0.0050


def test_a_rumor_is_worth_nothing_on_average(markets):
    assert -0.0040 < _signed(markets, ("rumor",), 0, DAY) < 0.0040


def test_the_first_minutes_do_not_tell_the_rest_of_the_hour(markets):
    # Directions of all items; sizes only without the few major items, which would decide it.
    def direction(m, x, a, b):
        move = m.change(x.company, x.first + a, x.first + b)
        return (move > 0) - (move < 0)

    pairs = [
        (direction(m, x, 0, 2), direction(m, x, 2, HOUR)) for m, x in _items(markets, NEWS, HOUR)
    ]
    assert -0.10 < _correlation(pairs) < 0.10
    sizes = [
        (m.change(x.company, x.first, x.first + 2), m.change(x.company, x.first + 2, x.first + HOUR))
        for m, x in _items(markets, ("fundamental", "long_term", "sector"), HOUR)
    ]
    assert -0.10 < _correlation(sizes) < 0.10


def test_mean_jump_of_rumors_and_major_news(markets):
    assert 0.028 < _jump(markets, "rumor") < 0.038
    assert 0.11 < _jump(markets, "major") < 0.17


def _moments(pairs):
    mx, my = fmean(x for x, _ in pairs), fmean(y for _, y in pairs)
    xx = fmean((x - mx) ** 2 for x, _ in pairs)
    yy = fmean((y - my) ** 2 for _, y in pairs)
    xy = fmean((x - mx) * (y - my) for x, y in pairs)
    return xx, yy, xy


def _correlation(pairs):
    xx, yy, xy = _moments(pairs)
    return xy / math.sqrt(xx * yy)


def test_yearly_volatility_of_the_risk_classes(markets):
    def volatility(k):
        days = [
            m.change(c, a, b) for m in markets for c in MEMBERS[k]
            for a, b in pairwise(range(0, END + 1, DAY))
        ]
        return math.sqrt(365 * fmean(r * r for r in days))

    calm, normal, wild = volatility(1), volatility(2), volatility(3)
    assert 0.50 < calm < 0.70
    assert 0.75 < normal < 1.00
    assert 0.95 < wild < 1.30
    assert calm < normal < wild


# --- Falls without news ------------------------------------------------------------------


def _without_news(market):
    """Running sum of the hourly log changes of each company, hours with news left out.

    A player can do the same: the hour of every published item and the next hour count as 0.
    """
    skipped = {
        (x.company, x.before // HOUR + i) for x in market.items for i in (0, 1)
    }
    sums = {}
    for c in IDS:
        hours = [
            0.0 if (c, h) in skipped else market.change(c, h * HOUR, (h + 1) * HOUR)
            for h in range(END // HOUR)
        ]
        sums[c] = list(accumulate(hours, initial=0.0))
    return sums


@pytest.fixture(scope="module")
def quiet(markets):
    return [_without_news(m) for m in markets]


def test_a_fall_without_news_does_not_come_back(quiet):
    pairs = [
        ((s[h] - s[h - 72]) / NOISE[CLASS_OF[c]], (s[h + 48] - s[h]) / NOISE[CLASS_OF[c]])
        for sums in quiet for c, s in sums.items() for h in range(72, len(s) - 48)
    ]
    xx, _, xy = _moments(pairs)
    assert -0.03 < xy / xx < 0.03


# --- Ten trading rules, above the mean of the risk class -----------------------------------


def _after_items(markets, kinds, hold, delay=0):
    """Buy every good item ``delay`` minutes after its first minute and hold it."""
    return fmean(
        m.excess(x.company, x.first + delay, x.first + delay + hold)
        for m, x in _items(markets, kinds, delay + hold) if x.sign > 0
    )


def _rotation(markets, first_day, choose):
    """Choose stocks every day and hold them for three days."""
    return fmean(
        m.excess(c, d * DAY, (d + 3) * DAY)
        for n, m in enumerate(markets)
        for d in range(first_day, DAYS - 2)
        for c in choose(n, m, d)
    )


def _highest(m, d, days, count=4):
    return sorted(IDS, key=lambda c: -m.change(c, (d - days) * DAY, d * DAY))[:count]


def _rsi(m, c, d, days=14):
    moves = [m.change(c, (i - 1) * DAY, i * DAY) for i in range(d - days + 1, d + 1)]
    up = sum(r for r in moves if r > 0)
    return up / sum(abs(r) for r in moves)


def test_rule_1_buy_good_news_and_hold_one_day(markets):
    kinds = ("fundamental", "major", "long_term")
    assert _after_items(markets, kinds, DAY) < 0.009


def test_rule_2_buy_all_good_news_and_reports_for_three_hours(markets):
    assert 0.0 < _after_items(markets, (*NEWS, "earnings"), 3 * HOUR) < 0.0055


def test_rule_3_buy_good_long_term_news_for_seven_days(markets):
    assert _after_items(markets, ("long_term",), 7 * DAY) < 0.045


def test_rule_4_hold_stocks_with_running_good_long_term_news(markets):
    def newest_five(n, m, d):
        now = d * DAY
        running = [x for x in m.items if x.kind == "long_term" and x.sign > 0
                   and x.first <= now < x.first + 21 * DAY]
        newest = sorted(running, key=lambda x: -x.first)
        return list(dict.fromkeys(x.company for x in newest))[:5]

    assert _rotation(markets, 1, newest_five) < 0.014


def test_rule_5_buy_wild_stocks_that_fell_without_news(markets, quiet):
    # Weak alone: 3 of only 4 stocks, against a mean with them in it; the slope test covers it.
    def lowest_three(n, m, d):
        s = quiet[n]
        return sorted(MEMBERS[3], key=lambda c: s[c][d * 24] - s[c][(d - 3) * 24])[:3]

    assert _rotation(markets, 3, lowest_three) < 0.011


def test_rule_6_buy_good_news_ten_minutes_later_for_three_days(markets):
    assert _after_items(markets, NEWS, 3 * DAY, delay=10) < 0.009


def test_rule_7_buy_the_highest_rsi(markets):
    def choose(n, m, d):
        return sorted(IDS, key=lambda c: -_rsi(m, c, d))[:4]

    assert _rotation(markets, 14, choose) < 0.009


def test_rule_8_buy_the_winners_of_seven_days(markets):
    assert _rotation(markets, 7, lambda n, m, d: _highest(m, d, 7)) < 0.009


def test_rule_9_buy_major_good_news_for_three_hours(markets):
    assert _after_items(markets, ("major",), 3 * HOUR) < 0.055


def test_rule_10_buy_the_winners_of_thirty_days(markets):
    assert _rotation(markets, 30, lambda n, m, d: _highest(m, d, 30)) < 0.016
