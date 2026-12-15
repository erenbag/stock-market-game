import re

from market_engine.universe import build_universe


def test_twenty_companies_five_sectors_four_each():
    u = build_universe()
    assert len(u.companies) == 20
    assert len(u.sectors) == 5
    for s in u.sectors:
        assert len(u.members(s.id)) == 4


def test_tickers_unique_and_four_uppercase_ascii():
    u = build_universe()
    ids = [c.id for c in u.companies]
    assert len(set(ids)) == 20
    assert all(re.fullmatch(r"[A-Z]{4}", i) for i in ids)


def test_values_match_table():
    u = build_universe()
    b = u.company("BLKS")
    assert (b.initial_price_kurus, b.shares_outstanding, b.vol_class) == (8450, 120_000_000, 3)
    assert (b.dividend_yield, b.earnings_weekday, b.name) == (0.0, 0, "Bulutkuşu Yazılım")
    a = u.company("AKMH")
    assert a.initial_price_kurus == 1130
    assert a.dividend_yield == 0.06
    assert u.company("RBTK").name == "Robotik Rüzgâr"


def test_unknown_company_raises():
    import pytest

    with pytest.raises(KeyError):
        build_universe().company("NOPE")


def test_every_weekday_has_reports():
    u = build_universe()
    for wd in range(7):
        n = sum(1 for c in u.companies if c.earnings_weekday == wd)
        assert n in (2, 3), wd


def test_seven_funds():
    u = build_universe()
    assert len(u.funds) == 7
    sector_funds = [f for f in u.funds if f.kind == "sector"]
    assert sorted(f.sector_id for f in sector_funds) == sorted(s.id for s in u.sectors)
    by = {f.id: f for f in u.funds}
    assert (by["KMBR"].kind, by["KMBR"].risk, by["KMBR"].initial_nav_e4) == ("money_market", 1, 10000)
    assert (by["DNGE"].kind, by["DNGE"].risk, by["DNGE"].initial_nav_e4) == ("balanced", 3, 50000)
    assert by["TKFN"].initial_nav_e4 == 100000


def test_risk_in_range():
    u = build_universe()
    for x in (*u.sectors, *u.funds):
        assert 1 <= x.risk <= 7
    for c in u.companies:
        assert c.vol_class in (1, 2, 3)
