"""Shared money rounding vectors (T-19).

The engine does not compute money: the app does (app/lib/domain/trade_math.dart),
and its test reads the same file. Here the hand-written expected values are
checked against the ADR-0005 rules in exact rational arithmetic.
"""

import json
import math
from fractions import Fraction
from pathlib import Path

import pytest

VECTORS = json.loads(
    (Path(__file__).parent / "vectors" / "rounding.json").read_text(encoding="utf-8")
)
INT64_MAX = 2**63 - 1


def _half_up(value: Fraction) -> int:
    return math.floor(value + Fraction(1, 2))


RULES = {
    "commission": lambda c: _half_up(Fraction(c["gross_kurus"] * c["ppm"], 1_000_000)),
    "stock_gross": lambda c: c["qty"] * c["price_kurus"],
    "fund_units": lambda c: math.floor(Fraction(c["amount_kurus"] * 10**8, c["nav_e4"])),
    "fund_gross": lambda c: _half_up(Fraction(c["units"] * c["nav_e4"], 10**8)),
    "removed_cost": lambda c: _half_up(
        Fraction(c["cost_basis_kurus"] * c["sell_qty"], c["qty"])
    ),
}


def test_every_function_has_vectors():
    assert set(VECTORS) - {"_comment"} == set(RULES)
    assert all(VECTORS[name] for name in RULES)


@pytest.mark.parametrize(
    "name, case", [(name, case) for name in RULES for case in VECTORS[name]]
)
def test_vector_follows_the_rounding_rule(name, case):
    inputs = [value for key, value in case.items() if key != "expected"]
    assert all(0 <= value <= INT64_MAX for value in inputs)
    exact = RULES[name](case)
    assert case["expected"] == (exact if exact <= INT64_MAX else None)
