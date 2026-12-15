"""Fictional universe: sectors, companies and funds (static reference data)."""

from __future__ import annotations

from dataclasses import dataclass


@dataclass(frozen=True)
class Sector:
    id: str
    name_key: str
    risk: int


@dataclass(frozen=True)
class Company:
    id: str
    name: str
    sector_id: str
    initial_price_kurus: int
    shares_outstanding: int
    vol_class: int  # 1 calm, 2 normal, 3 wild
    dividend_yield: float  # annual; 0.0 pays none
    earnings_weekday: int  # Monday = 0


@dataclass(frozen=True)
class Fund:
    id: str
    name: str
    kind: str  # "sector" | "money_market" | "balanced"
    sector_id: str | None
    risk: int
    initial_nav_e4: int  # NAV in 1/10000 TL


@dataclass(frozen=True)
class Universe:
    sectors: tuple[Sector, ...]
    companies: tuple[Company, ...]
    funds: tuple[Fund, ...]

    def company(self, company_id: str) -> Company:
        for c in self.companies:
            if c.id == company_id:
                return c
        raise KeyError(company_id)

    def members(self, sector_id: str) -> tuple[Company, ...]:
        return tuple(c for c in self.companies if c.sector_id == sector_id)


_SECTORS = (
    Sector("tech", "sector_tech", 6),
    Sector("energy", "sector_energy", 6),
    Sector("food", "sector_food", 4),
    Sector("transport", "sector_transport", 5),
    Sector("health", "sector_health", 4),
)

# (id, name, sector, price kurus, shares, vol_class, dividend_yield, earnings_weekday)
_COMPANIES = (
    ("BLKS", "Bulutkuşu Yazılım", "tech", 8450, 120_000_000, 3, 0.00, 0),
    ("PKSL", "Pikselhane Oyun", "tech", 3620, 80_000_000, 3, 0.00, 1),
    ("DVRE", "Devre Dünyası Elektronik", "tech", 5875, 150_000_000, 2, 0.02, 2),
    ("RBTK", "Robotik Rüzgâr", "tech", 14200, 60_000_000, 2, 0.01, 3),
    ("GNSK", "Güneşköy Enerji", "energy", 2240, 400_000_000, 2, 0.03, 4),
    ("RZGL", "Rüzgârgülü Elektrik", "energy", 1785, 350_000_000, 2, 0.04, 5),
    ("DRSU", "Derinsu Petrol", "energy", 9610, 200_000_000, 3, 0.05, 6),
    ("AKMH", "Akımhane Enerji", "energy", 1130, 500_000_000, 1, 0.06, 0),
    ("FNDK", "Fındıkvadi Gıda", "food", 4760, 90_000_000, 1, 0.04, 1),
    ("CYBH", "Çaybahçe İçecek", "food", 2990, 110_000_000, 1, 0.05, 2),
    ("EKTF", "Ekmek Teknesi Fırınları", "food", 1825, 140_000_000, 1, 0.03, 3),
    ("ZYTD", "Zeytindalı Yağ", "food", 6440, 70_000_000, 2, 0.02, 4),
    ("LYLK", "Leylek Uçuş", "transport", 21200, 50_000_000, 3, 0.00, 5),
    ("GVRC", "Güvercin Kargo", "transport", 3970, 130_000_000, 2, 0.02, 6),
    ("RYHZ", "Rayhızı Demiryolu", "transport", 2615, 180_000_000, 1, 0.04, 0),
    ("YNSG", "Yunus Gemi Taşımacılığı", "transport", 7330, 95_000_000, 2, 0.03, 1),
    ("NBZM", "Nabız Medikal", "health", 5280, 85_000_000, 2, 0.01, 2),
    ("SFBT", "Şifalı Bitki İlaç", "health", 3345, 160_000_000, 1, 0.03, 3),
    ("GLMS", "Gülümse Diş Klinikleri", "health", 1960, 75_000_000, 2, 0.00, 4),
    ("HYTG", "Hayatağacı Hastaneleri", "health", 11890, 65_000_000, 1, 0.02, 5),
)

# (id, name, kind, sector, risk, initial NAV e4)
_FUNDS = (
    ("TKFN", "Teknoloji Sektör Fonu", "sector", "tech", 6, 100_000),
    ("ENFN", "Enerji Sektör Fonu", "sector", "energy", 6, 100_000),
    ("GDFN", "Gıda Sektör Fonu", "sector", "food", 4, 100_000),
    ("ULFN", "Ulaşım Sektör Fonu", "sector", "transport", 5, 100_000),
    ("SGFN", "Sağlık Sektör Fonu", "sector", "health", 4, 100_000),
    ("KMBR", "Kumbara Para Piyasası Fonu", "money_market", None, 1, 10_000),
    ("DNGE", "Denge Karma Fon", "balanced", None, 3, 50_000),
)


def build_universe() -> Universe:
    return Universe(
        sectors=_SECTORS,
        companies=tuple(Company(*row) for row in _COMPANIES),
        funds=tuple(Fund(*row) for row in _FUNDS),
    )
