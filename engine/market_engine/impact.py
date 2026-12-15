"""Price-impact hook: a log offset added to a company's price target."""

from typing import Protocol


class PriceImpact(Protocol):
    def shock(self, company_id: str, t_ms: int) -> float:
        """Log offset added to the price target of ``company_id`` at ``t_ms``."""
        ...


class NoImpact:
    """Phase-1 impact: players do not move prices."""

    def shock(self, company_id: str, t_ms: int) -> float:
        return 0.0
