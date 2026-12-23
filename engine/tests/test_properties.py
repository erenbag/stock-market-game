"""Property-based tests (hypothesis): candles, state serialisation and split production."""

from hypothesis import given, settings
from hypothesis import strategies as st

from market_engine.corporate import DividendEvent
from market_engine.history import Candle, aggregate, merge_candles
from market_engine.model import CompanyState
from market_engine.news_v2 import NewsModel
from market_engine.rng import Rng
from market_engine.simulator import MarketState, Simulator, initial_market_state
from market_engine.state import state_from_bytes, state_to_bytes
from market_engine.universe import Universe, build_universe

INTERVAL = 60_000
SETTINGS = settings(max_examples=100, deadline=None)

_prices = st.lists(
    st.tuples(st.integers(0, 10 * INTERVAL), st.integers(1, 10_000_000)),
    min_size=1,
    max_size=60,
).map(sorted)


@SETTINGS
@given(_prices)
def test_aggregate_ohlc_bounds(prices):
    candles = aggregate(prices, INTERVAL)
    assert candles
    for k in candles:
        assert k.l <= k.o <= k.h
        assert k.l <= k.c <= k.h
    assert [k.t_ms for k in candles] == sorted({k.t_ms for k in candles})
    for k in candles:
        in_bucket = [p for t, p in prices if t - t % INTERVAL == k.t_ms]
        assert k.o == in_bucket[0]
        assert k.c == in_bucket[-1]


def _candle(bucket: int, vals: list[int]) -> Candle:
    return Candle(bucket, vals[0], max(vals), min(vals), vals[-1])


_chunk = st.lists(st.integers(1, 10_000_000), min_size=1, max_size=8).map(
    lambda vals: _candle(0, vals)
)


@SETTINGS
@given(st.lists(_chunk, min_size=3, max_size=3))
def test_merge_candles_associative_in_one_bucket(parts):
    """Merging consecutive chunks of one bucket gives the same candle however grouped."""
    a, b, c = parts
    left = merge_candles(merge_candles([a], [b]), [c])
    right = merge_candles([a], merge_candles([b], [c]))
    assert left == right
    assert len(left) == 1
    assert left[0].o == a.o and left[0].c == c.c


@SETTINGS
@given(_prices, st.integers(0, 60))
def test_merge_of_split_equals_whole(prices, cut):
    """Aggregating a split price series then merging equals aggregating it whole."""
    cut = min(cut, len(prices))
    whole = aggregate(prices, INTERVAL)
    merged = merge_candles(aggregate(prices[:cut], INTERVAL), aggregate(prices[cut:], INTERVAL))
    assert merged == whole


_ids = st.text(alphabet="ABCDEFGHJKLMNPRSTUVYZ", min_size=2, max_size=5)
_f = st.floats(-50, 50, allow_nan=False, allow_infinity=False)
_state = st.builds(
    MarketState,
    t_ms=st.integers(0, 2**50),
    companies=st.dictionaries(_ids, st.builds(CompanyState, _f, _f, _f), max_size=6),
    fund_nav_e4=st.dictionaries(_ids, st.integers(1, 10**9), max_size=4),
    pending_dividends=st.lists(
        st.builds(DividendEvent, _ids, st.integers(0, 2**50), st.integers(0, 2**50),
                  st.integers(1, 10**6)),
        max_size=3,
    ).map(tuple),
)


@SETTINGS
@given(_state, st.text(alphabet="0123456789abcdef", min_size=8, max_size=16))
def test_state_roundtrip_exact(state, fingerprint):
    saved = state_from_bytes(state_to_bytes(state, fingerprint, ()))
    assert saved.seed_fingerprint == fingerprint
    assert saved.state == state
    # serialisation itself is canonical
    assert state_to_bytes(saved.state, fingerprint, ()) == state_to_bytes(state, fingerprint, ())


START = 1_798_761_600_000
GRID = 600_000  # production step of the property below
STEPS = 2 * 144  # two days
_u = build_universe()
_energy = Universe(
    tuple(s for s in _u.sectors if s.id == "energy"),
    _u.members("energy"),
    tuple(f for f in _u.funds if f.sector_id == "energy"),
)
_models = (NewsModel(2), NewsModel(3, after_ms=7_200_000, rumor_jump=0.5, confirmed_jump=0.5))


@settings(max_examples=30, deadline=None)
@given(
    seed=st.integers(0, 10**6),
    # 10 s grid: a switch may lie inside a production step
    switches=st.lists(st.integers(0, STEPS * 60), min_size=0, max_size=2, unique=True),
    cuts=st.sets(st.integers(1, STEPS - 1), max_size=4),
)
def test_split_production_equals_whole_for_any_switch_times(seed, switches, cuts):
    schedule = tuple(
        (m, START + s * 10_000) for m, s in zip(_models, sorted(switches), strict=False)
    )

    def run(ends):
        state = initial_market_state(_energy, START)
        prices, news = [], []
        for end in ends:
            sim = Simulator(_energy, Rng(f"property-seed-{seed:07d}".encode()), 0.7,
                            schedule=schedule)
            state, out = sim.advance(state, START + end * GRID, GRID)
            prices += out.prices
            news += out.news
        return state, prices, news

    assert run([*sorted(cuts), STEPS]) == run([STEPS])
