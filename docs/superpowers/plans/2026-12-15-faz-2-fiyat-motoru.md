# Phase 2 (Price Engine) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A seeded, deterministic Python engine that simulates 20 fictional companies, news, weekly earnings, dividends and 7 funds, produces one year of history, writes the public schema-v1 files, and can save its (encrypted) state and resume exactly where it stopped.

**Architecture:** Pure model functions (`model.py`) are driven by a `Simulator` that steps a `MarketState` on a fixed time grid. All randomness comes from a counter-based keyed RNG: every draw is a pure function of (seed, stream name, time), so results never depend on call order, a split run equals an uninterrupted run, and adding a company never changes another's prices. Events (news, earnings, dividends) are pure functions of time plus state, generated per hour, so resuming mid-hour neither duplicates nor drops them. A `PriceImpact` hook is called on every step (v1: zero) so phase-2-stage market impact can be added later. Output files are canonical JSON (sorted keys, fixed separators) and gzip with `mtime=0`, so the same inputs give byte-identical files.

**Tech Stack:** Python 3.12, stdlib (`hashlib`, `json`, `gzip`, `math`, `dataclasses`), `cryptography` (AES-GCM for state), pytest, ruff.

**Spec:** `docs/tasarim.md` ("Piyasa ve fiyat", "Geliştirme fazları" item 2) and `docs/plan.md` (Phase 2 table, output file table, Kararlar).

## Global Constraints

- Price math lives only in `engine/`; the app will only read the published files.
- Deterministic: same seed + same start time + same calls ⇒ byte-identical output files. No `random`, no `time.time()`/`datetime.now()` inside the engine library (the CLI passes "now" in explicitly).
- Seed comes from env `MARKET_SEED` (UTF-8 string, ≥ 16 chars); state key from env `STATE_KEY` (base64 of 32 bytes). Neither has a default in the CLI; missing ⇒ clear error exit 2. Tests use fixed literal seeds. Never commit a real seed or key.
- Config from `config/game.json` via `market_engine.config.load_config()`: `tick_seconds: 10`, `window_hours: 12`, `signal_accuracy: 0.7`, `starting_cash`, `commission_rate`.
- Time: UTC epoch milliseconds (`int`) everywhere. Model time unit: days (`float`). Tick grid: `t_ms % (tick_seconds*1000) == 0`.
- Money: stock prices and per-share amounts are integer kuruş; fund NAVs are integer 1/10000 TL (`nav_e4`).
- Companies never go bankrupt: price and fundamental value have a floor of 2% of the company's initial price.
- News text is never produced by the engine: events carry `template_id` + `params`. Turkish reference texts live in `engine/market_engine/news_templates.json` (copied into app ARB in Phase 4).
- Published files must not leak hidden values: no fundamental value, no rumor truth/effect, no RNG material.
- Signals are right `signal_accuracy` (0.7) of the time.
- Code/comments/commits in English. Commit trailer: `Co-Authored-By: <your model> <noreply@anthropic.com>`.
- Environment: Windows + Git Bash. Create the venv in this worktree: `python -m venv engine/.venv && engine/.venv/Scripts/python -m pip install -e "engine[dev]"`; run tests from repo root with `engine/.venv/Scripts/python -m pytest engine/tests -q`.

## Review Focus

1. **Resume at an arbitrary point** (mid-hour, right before an earnings or dividend ex-time): split run must equal uninterrupted run byte-for-byte, with no duplicated or missing events. Test in Task 8 (`test_resume_equals_uninterrupted` parametrized over split points incl. one 1 tick before a dividend ex-time).
2. **Extreme seeds:** over 50 seeds × 1 simulated year, no price below floor, no NaN/inf, no price above 100× initial. Test in Task 3/8.
3. **Information leak:** published JSON contains none of `log_value`, `value`, `effect`, `truth`, `rumor`. Test in Task 10.
4. **Byte determinism across OS:** gzip header (`mtime=0`), LF, `sort_keys`, `ensure_ascii=False` + UTF-8 — two runs produce identical SHA-256. Test in Task 10.
5. **Bad secrets:** missing `MARKET_SEED`/`STATE_KEY`, wrong `STATE_KEY`, corrupted state file ⇒ clear error message and non-zero exit, never a silently new market. Test in Task 8 and Task 10.

---

### Task 1: Counter-based keyed RNG

**Files:** Create `engine/market_engine/rng.py`; Test `engine/tests/test_rng.py`.

**Interfaces:**
- Produces: `class Rng(seed: bytes)` (raises `ValueError` if `len(seed) < 16`); `Rng.uniform(stream: str, t_ms: int, k: int = 0) -> float` in the open interval (0, 1); `Rng.normal(stream: str, t_ms: int, k: int = 0) -> float` (standard normal, Box–Muller from `uniform(stream, t_ms, 2k)` and `uniform(stream, t_ms, 2k+1)`); `seed_from_text(text: str) -> bytes` (UTF-8 encode, length check).
- Algorithm: `h = hashlib.blake2b(f"{stream}|{t_ms}|{k}".encode(), key=seed[:64], digest_size=8).digest()`; `n = int.from_bytes(h, "big") >> 11`; `u = (n + 0.5) / 2**53`.

- [ ] **Step 1: Failing tests:** `test_same_inputs_same_output` (two `Rng(b"0123456789abcdef")` give equal `uniform("a", 5)`), `test_streams_are_independent` (`uniform("a",5) != uniform("b",5)`), `test_seed_changes_output`, `test_uniform_range_and_mean` (10 000 draws: all in (0,1), mean within 0.5 ± 0.01), `test_normal_moments` (20 000 draws: |mean| < 0.03, |std − 1| < 0.03), `test_short_seed_rejected`, `test_golden_values` (for seed `b"golden-seed-0001"`: `uniform("p|BLKS", 0)` and `normal("p|BLKS", 10000)` equal values recorded in the test — record them from the first green run, rounded to 12 decimals; this guards the stream forever).
- [ ] **Step 2:** `engine/.venv/Scripts/python -m pytest engine/tests/test_rng.py -q` → FAIL (import error).
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Same command → 7 passed; `ruff check engine` clean.
- [ ] **Step 5:** Commit `feat(engine): add counter-based keyed RNG`.

### Task 2: Universe (companies, sectors, funds)

**Files:** Create `engine/market_engine/universe.py`; Test `engine/tests/test_universe.py`.

**Interfaces:**
- Produces frozen dataclasses: `Sector(id: str, name_key: str, risk: int)`; `Company(id: str, name: str, sector_id: str, initial_price_kurus: int, shares_outstanding: int, vol_class: int, dividend_yield: float, earnings_weekday: int)`; `Fund(id: str, name: str, kind: str, sector_id: str | None, risk: int, initial_nav_e4: int)` with `kind ∈ {"sector", "money_market", "balanced"}`; `Universe(sectors: tuple[Sector, ...], companies: tuple[Company, ...], funds: tuple[Fund, ...])` with helpers `company(id) -> Company`, `members(sector_id) -> tuple[Company, ...]`; `build_universe() -> Universe`.
- `id` = ticker. `vol_class ∈ {1, 2, 3}` (calm, normal, wild). `earnings_weekday ∈ 0..6` (Mon=0), spread so every weekday has 2-3 reports. `dividend_yield` is annual (0.0 = pays none).
- Names are proper nouns and are not translated; sector names are translated in the app via `name_key` (`sector_tech`, …).

Exact table (initial price TL, shares, vol_class, dividend_yield, earnings_weekday):

| Sector (id, name_key, risk) | Ticker — Name | Price | Shares | Vol | Div | Wd |
| --- | --- | --- | --- | --- | --- | --- |
| tech, sector_tech, 6 | BLKS — Bulutkuşu Yazılım | 84.50 | 120 000 000 | 3 | 0.00 | 0 |
| | PKSL — Pikselhane Oyun | 36.20 | 80 000 000 | 3 | 0.00 | 1 |
| | DVRE — Devre Dünyası Elektronik | 58.75 | 150 000 000 | 2 | 0.02 | 2 |
| | RBTK — Robotik Rüzgâr | 142.00 | 60 000 000 | 2 | 0.01 | 3 |
| energy, sector_energy, 6 | GNSK — Güneşköy Enerji | 22.40 | 400 000 000 | 2 | 0.03 | 4 |
| | RZGL — Rüzgârgülü Elektrik | 17.85 | 350 000 000 | 2 | 0.04 | 5 |
| | DRSU — Derinsu Petrol | 96.10 | 200 000 000 | 3 | 0.05 | 6 |
| | AKMH — Akımhane Enerji | 11.30 | 500 000 000 | 1 | 0.06 | 0 |
| food, sector_food, 4 | FNDK — Fındıkvadi Gıda | 47.60 | 90 000 000 | 1 | 0.04 | 1 |
| | CYBH — Çaybahçe İçecek | 29.90 | 110 000 000 | 1 | 0.05 | 2 |
| | EKTF — Ekmek Teknesi Fırınları | 18.25 | 140 000 000 | 1 | 0.03 | 3 |
| | ZYTD — Zeytindalı Yağ | 64.40 | 70 000 000 | 2 | 0.02 | 4 |
| transport, sector_transport, 5 | LYLK — Leylek Uçuş | 212.00 | 50 000 000 | 3 | 0.00 | 5 |
| | GVRC — Güvercin Kargo | 39.70 | 130 000 000 | 2 | 0.02 | 6 |
| | RYHZ — Rayhızı Demiryolu | 26.15 | 180 000 000 | 1 | 0.04 | 0 |
| | YNSG — Yunus Gemi Taşımacılığı | 73.30 | 95 000 000 | 2 | 0.03 | 1 |
| health, sector_health, 4 | NBZM — Nabız Medikal | 52.80 | 85 000 000 | 2 | 0.01 | 2 |
| | SFBT — Şifalı Bitki İlaç | 33.45 | 160 000 000 | 1 | 0.03 | 3 |
| | GLMS — Gülümse Diş Klinikleri | 19.60 | 75 000 000 | 2 | 0.00 | 4 |
| | HYTG — Hayatağacı Hastaneleri | 118.90 | 65 000 000 | 1 | 0.02 | 5 |

Funds (id — name, kind, sector, risk, initial NAV TL): `TKFN` — Teknoloji Sektör Fonu, sector, tech, 6, 10.0000; `ENFN` — Enerji Sektör Fonu, sector, energy, 6, 10.0000; `GDFN` — Gıda Sektör Fonu, sector, food, 4, 10.0000; `ULFN` — Ulaşım Sektör Fonu, sector, transport, 5, 10.0000; `SGFN` — Sağlık Sektör Fonu, sector, health, 4, 10.0000; `KMBR` — Kumbara Para Piyasası Fonu, money_market, None, 1, 1.0000; `DNGE` — Denge Karma Fon, balanced, None, 3, 5.0000. (Fund display names are rebuilt from keys in the app later; the Turkish name here is the reference.)

- [ ] **Step 1: Failing tests:** `test_twenty_companies_five_sectors_four_each`; `test_tickers_unique_and_four_uppercase_ascii`; `test_values_match_table` (spot-check BLKS 8450 kuruş / 120 000 000 / 3 / 0.0 / 0 and AKMH 1130 kuruş / dividend 0.06); `test_every_weekday_has_reports` (each of 0..6 has 2 or 3 companies); `test_seven_funds` (5 sector funds, one per sector, plus KMBR money_market risk 1 and DNGE balanced risk 3; NAV e4 values 100000/10000/50000); `test_risk_in_range` (1..7).
- [ ] **Step 2:** Run → FAIL. **Step 3:** Implement. **Step 4:** Run → 6 passed. **Step 5:** Commit `feat(engine): define fictional company and fund universe`.

### Task 3: Price model (pure functions)

**Files:** Create `engine/market_engine/model.py`; Test `engine/tests/test_model.py`.

**Interfaces:**
- Consumes: `Company` (Task 2).
- Produces: frozen `CompanyState(log_value: float, log_price: float, rumor: float)`; frozen `ModelParams(drift_per_day, value_vol, reversion, price_vol, rumor_halflife_days, log_floor)`; `params_for(company: Company) -> ModelParams`; `initial_state(company) -> CompanyState` (log_value = log_price = ln(initial TL), rumor 0); `step(state, params, dt_days: float, z_value: float, z_price: float, impact: float = 0.0) -> CompanyState`; `apply_fundamental(state, params, log_change) -> CompanyState`; `apply_rumor(state, log_change) -> CompanyState`; `apply_dividend(state, params, amount_tl: float) -> CompanyState` (both logs shift by `ln(1 − amount/price)`, floored); `price_kurus(state) -> int` (`round(exp(log_price) * 100)`).
- Values (vol multiplier m = {1: 0.6, 2: 1.0, 3: 1.6}[vol_class]): `drift_per_day = 0.06/365`; `value_vol = 0.25*m/sqrt(365)` per √day; `reversion = ln 2 / 2.0` (half-life 2 days); stationary price deviation std `s = 0.04*m`, `price_vol = s*sqrt(2*reversion)`; `rumor_halflife_days = 1.5`; `log_floor = ln(0.02 * initial TL)`.
- Step algorithm (exact, so the distribution does not depend on dt):

```
log_value' = max(log_floor, log_value + drift_per_day*dt + value_vol*sqrt(dt)*z_value)
rumor'     = rumor * 0.5 ** (dt / rumor_halflife_days)
target     = log_value' + rumor' + impact
a          = exp(-reversion*dt)
log_price' = max(log_floor, target + (log_price - target)*a + price_vol*sqrt((1 - a*a)/(2*reversion))*z_price)
```

- [ ] **Step 1: Failing tests:** `test_zero_noise_converges_to_value` (price starts 10% above value, z=0, after 10 days within 0.5% of value); `test_floor_holds` (z_value = −50 on one step ⇒ log_value == log_floor; price ≥ floor); `test_rumor_decays_by_half` (rumor 0.1 → 0.05 after 1.5 days with z=0); `test_fundamental_is_permanent_rumor_is_not` (after 20 days z=0: +10% fundamental leaves price ≈ +10%; +10% rumor leaves price < +1%); `test_dt_invariance` (with z drawn fresh per step, 2000 independent paths of 1 day: dt=10 s and dt=1 h give std of log_price change within 5% of each other — use `random.Random(1)` *in the test only* for z); `test_dividend_lowers_price_by_amount` (price 100 TL, dividend 2 TL ⇒ `price_kurus` 9800); `test_impact_shifts_target`; `test_price_kurus_rounding`.
- [ ] **Steps 2-4:** Run → FAIL; implement; run → 8 passed, ruff clean.
- [ ] **Step 5:** Commit `feat(engine): add price and fundamental value model`.

### Task 4: News templates and event generation

**Files:** Create `engine/market_engine/news_templates.json`, `engine/market_engine/news.py`; Test `engine/tests/test_news.py`.

**Interfaces:**
- Consumes: `Rng` (Task 1), `Universe` (Task 2).
- Produces:
  - Template JSON: list of `{"id", "kind", "direction", "strength": [min, max], "text_tr"}` with `kind ∈ {"fundamental", "rumor", "sector"}`, `direction ∈ {"up", "down"}`, strength = log change range. `text_tr` may use only `{company}` and `{sector}` placeholders. At least 8 fundamental (4 up/4 down: e.g. `contract_win`, `factory_fire`, `new_product`, `lawsuit_lost`), 8 rumor (4/4: e.g. `rumor_takeover`, `rumor_ceo_leaving`), 4 sector (2/2) templates. Strengths: fundamental [0.03, 0.10], rumor [0.04, 0.12], sector [0.02, 0.06].
  - frozen `NewsEvent(id: str, time_ms: int, kind: str, template_id: str, company_id: str | None, sector_id: str | None, params: dict[str, str], effect: float)`. `effect` is the actual signed log change; it is internal and is never published.
  - `load_templates() -> tuple[Template, ...]`; `news_for_hour(universe, rng, hour_start_ms: int, signal_accuracy: float) -> list[NewsEvent]` — pure.
- Generation per hour h (all draws keyed by `hour_start_ms`): for each company, `uniform(f"news|{id}", h) < 0.5/24` ⇒ one event (company rate 0.5/day); kind fundamental if `uniform(f"news-kind|{id}", h) < 0.4` else rumor; template chosen by `uniform(..., k=1)` among templates of that kind; strength by `uniform(..., k=2)` within range; time = `h + floor(uniform(..., k=3) * 360) * 10_000` (on the 10 s grid). Sector events: per sector rate 0.2/day, same scheme with stream prefix `sector-news|`. Effect: fundamental and sector ⇒ `effect = ±strength` per template direction; rumor ⇒ headline direction with probability `signal_accuracy`, else the opposite (`uniform(f"truth|{id}", h) < signal_accuracy`). `params` = `{"company": id}` or `{"sector": sector_id}`. `id = f"{time_ms}-{company_id or sector_id}-{template_id}"`.

- [ ] **Step 1: Failing tests:** `test_templates_valid` (ids unique; counts per kind/direction as above; placeholders only `{company}`/`{sector}` and match kind; strengths in range); `test_news_is_pure` (same hour twice ⇒ equal lists); `test_rate_roughly_half_per_day` (over 60 days, per-company count 30 ± 12); `test_signal_accuracy` (over 3 years of rumors for all companies, share where sign(effect) matches headline direction in 0.65–0.75); `test_fundamental_effect_matches_direction`; `test_times_on_grid_and_inside_hour`.
- [ ] **Steps 2-4:** FAIL → implement → 6 passed.
- [ ] **Step 5:** Commit `feat(engine): add news templates and deterministic news generation`.

### Task 5: Weekly earnings and dividends

**Files:** Create `engine/market_engine/corporate.py`; Test `engine/tests/test_corporate.py`.

**Interfaces:**
- Consumes: `Rng`, `Company`, `CompanyState`, `ModelParams`, `price_kurus`.
- Produces:
  - frozen `EarningsReport(company_id, time_ms, week_index: int, net_income_kurus: int, eps_kurus: int, book_value_per_share_kurus: int, surprise: float)`; `surprise` internal (not published).
  - frozen `DividendEvent(company_id, announce_ms, ex_ms, amount_per_share_kurus: int)`.
  - `earnings_time(company, week_index) -> int` = `EPOCH_MONDAY_MS + week_index*7d + earnings_weekday*1d + 6h` where `EPOCH_MONDAY_MS = 345_600_000` (1970-01-05 00:00 UTC, a Monday).
  - `make_earnings(company, state, rng, week_index) -> tuple[EarningsReport, float]` returning the report and the permanent log change to apply: `surprise = 0.15 * rng.normal(f"earn|{id}", t)`; fundamental TL value `V = exp(log_value)`; `net_income = V*shares*0.08/52*(1+surprise)`; `eps = net_income/shares`; `book_value_per_share = 0.6*V`; log change `0.25*surprise`.
  - `make_dividend(company, state, report) -> DividendEvent | None`: only if `dividend_yield > 0` and `week_index % 4 == 0`; amount = `round(price_kurus(state) * dividend_yield / 13)` (13 payouts a year: the game compresses quarterly to every 4 weeks), `ex_ms = announce_ms + 2 days`.

- [ ] **Step 1: Failing tests:** `test_earnings_time_weekday` (BLKS week 0 is a Monday 06:00 UTC; AKMH too; LYLK week 0 is Saturday); `test_earnings_deterministic`; `test_eps_consistent` (eps × shares ≈ net income within 1 kuruş × shares); `test_surprise_moves_value_permanently` (sign of log change == sign of surprise); `test_dividend_only_every_fourth_week_and_payers` (BLKS never; AKMH weeks 0,4,8); `test_dividend_amount` (price 100.00 TL, yield 0.065 ⇒ 50 kuruş); `test_ex_two_days_after_announce`.
- [ ] **Steps 2-4:** FAIL → implement → 7 passed.
- [ ] **Step 5:** Commit `feat(engine): add weekly earnings and dividend events`.

### Task 6: Funds (daily NAV)

**Files:** Create `engine/market_engine/funds.py`; Test `engine/tests/test_funds.py`.

**Interfaces:**
- Consumes: `Universe`, `Rng`, company prices in kuruş.
- Produces: `NAV_TIME_OF_DAY_MS = 21*3600*1000` (00:00 Istanbul); `sector_nav_e4(fund, universe, prices_kurus: dict[str, int]) -> int` = `round(initial_nav_e4 * mean(price/initial_price for members))`; `next_money_market_nav_e4(prev: int, rng, t_ms) -> int` = `round(prev * (1 + 0.10/365 + 0.00002*abs(z)))` (never decreases); `next_balanced_nav_e4(prev, rng, t_ms) -> int` = `round(prev * exp(0.08/365 + 0.08/sqrt(365)*z))`; `FundNav(fund_id, day_ms, nav_e4)` frozen.

- [ ] **Step 1: Failing tests:** `test_sector_nav_tracks_members` (all members +10% ⇒ NAV 110000); `test_money_market_never_falls_and_grows_about_10pct` (365 days ⇒ growth 10.0–10.8%); `test_balanced_is_deterministic_and_volatile` (365-day daily log-return std 0.003–0.006); `test_nav_time_is_midnight_istanbul`.
- [ ] **Steps 2-4:** FAIL → implement → 4 passed.
- [ ] **Step 5:** Commit `feat(engine): add sector and independent fund NAVs`.

### Task 7: Simulator with price-impact hook

**Files:** Create `engine/market_engine/impact.py`, `engine/market_engine/simulator.py`; Test `engine/tests/test_simulator.py`.

**Interfaces:**
- Consumes: Tasks 1-6.
- Produces:
  - `impact.py`: `class PriceImpact(Protocol): def shock(self, company_id: str, t_ms: int) -> float` (log offset added to the price target); `class NoImpact` returns `0.0`.
  - `simulator.py`: frozen `MarketState(t_ms: int, companies: dict[str, CompanyState], fund_nav_e4: dict[str, int], pending_dividends: tuple[DividendEvent, ...])`; `initial_market_state(universe, t_ms) -> MarketState`; frozen `StepOutput(prices: list[tuple[int, dict[str, int]]], news: list[NewsEvent], earnings: list[EarningsReport], dividends: list[DividendEvent], fund_navs: list[FundNav])`; `class Simulator(universe, rng, signal_accuracy: float, impact: PriceImpact = NoImpact())` with `advance(state, until_ms: int, step_ms: int) -> tuple[MarketState, StepOutput]`.
- Algorithm for each grid time `t` in `(state.t_ms, until_ms]` (`t % step_ms == 0`; `until_ms` must be on the grid, else `ValueError`), in this order:
  1. Collect events with time in `(t_prev, t]`, sorted by `(time_ms, id)`: news (`news_for_hour` for every hour overlapped), earnings (every company/week whose `earnings_time` falls in the interval), dividend ex-times from `pending_dividends`. Apply: fundamental/sector news → `apply_fundamental` (sector events to every member), rumor → `apply_rumor`, earnings → `apply_fundamental(log change)` and maybe a new `DividendEvent` appended to pending, ex-time → `apply_dividend` and remove from pending.
  2. For each company in universe order: `step(state, params, dt_days=(t - t_prev)/86_400_000, z_value=rng.normal(f"v|{id}", t), z_price=rng.normal(f"p|{id}", t), impact=impact.shock(id, t))`.
  3. Record `(t, {id: price_kurus})`.
  4. If a NAV time (`t % 86_400_000 == NAV_TIME_OF_DAY_MS`, after step) lies in `(t_prev, t]`: compute all 7 NAVs from current prices / previous independent NAVs (draws keyed by the NAV day), record `FundNav`s.
  - Grid alignment: steps of different sizes may mix across calls (history uses 1 h then 60 s then live 10 s), so `dt` is always `t - t_prev`.

- [ ] **Step 1: Failing tests:** `test_same_seed_same_market` (two simulators, 2 days at 60 s ⇒ equal outputs); `test_different_seed_different_market`; `test_adding_company_does_not_change_others` (universe with one extra synthetic company: BLKS prices identical); `test_no_impact_equals_default` and `test_constant_impact_raises_prices` (impact 0.05 ⇒ mean BLKS price over 2 days higher); `test_events_applied_once` (count of news in output over 3 days equals sum of `news_for_hour` for those hours); `test_dividend_paid_and_price_drops` (find first AKMH ex-time; price right after ≈ price right before − amount, allowing for one step of noise ≤ 2%); `test_until_off_grid_rejected`; `test_one_year_sanity` (seed fixed, 1 year at 1 h: all prices ≥ floor, ≤ 100× initial, finite).
- [ ] **Steps 2-4:** FAIL → implement → 8 passed.
- [ ] **Step 5:** Commit `feat(engine): add market simulator with price impact hook`.

### Task 8: State save/load with encryption, exact resume

**Files:** Create `engine/market_engine/state.py`; Modify `engine/pyproject.toml` (add runtime dependency `cryptography>=42`); Test `engine/tests/test_state.py`.

**Interfaces:**
- Consumes: `MarketState`, `DividendEvent`, `Simulator`.
- Produces: `state_to_bytes(state) -> bytes` (canonical JSON: `sort_keys=True`, `separators=(",", ":")`, floats via `repr` round-trip); `state_from_bytes(data) -> MarketState`; `encrypt(data: bytes, key: bytes) -> bytes` = `b"SMG1" + nonce(12) + AESGCM(key).encrypt(nonce, data, b"SMG1")`; `decrypt(blob, key) -> bytes` raising `StateError` (subclass of `ValueError`) on wrong magic, wrong key or tampering; `save_state(path, state, key: bytes | None)`; `load_state(path, key: bytes | None) -> MarketState`; `key_from_text(b64: str) -> bytes` (must decode to 32 bytes else `StateError`). The nonce comes from `os.urandom` (ciphertext differs per save; the decrypted state is what must be deterministic).

- [ ] **Step 1: Failing tests:** `test_roundtrip_exact` (state after 1 day equals loaded state, floats bit-equal); `test_encrypted_file_hides_plaintext` (no `log_value` bytes in file); `test_wrong_key_rejected`; `test_tampered_file_rejected`; `test_bad_key_text_rejected`; `test_resume_equals_uninterrupted` parametrized over split points {mid-hour, exactly on an hour, 1 tick before the first AKMH dividend ex-time}: run A = advance(T0→T0+10d, 10 s); run B = advance to split, save (encrypted), load, advance to T0+10d; prices, news ids, earnings, dividends and fund NAVs identical.
- [ ] **Steps 2-4:** FAIL → implement (`pip install -e "engine[dev]"` again after the pyproject change) → 8 passed (6 tests, one parametrized ×3).
- [ ] **Step 5:** Commit `feat(engine): add encrypted state persistence with exact resume`.

### Task 9: History generation and candles

**Files:** Create `engine/market_engine/history.py`; Test `engine/tests/test_history.py`.

**Interfaces:**
- Consumes: `Simulator`, `MarketState`, `StepOutput`.
- Produces: frozen `Candle(t_ms: int, o: int, h: int, l: int, c: int)`; `aggregate(prices: Iterable[tuple[int, int]], interval_ms: int) -> list[Candle]` (bucket = `t - t % interval`; ordered; one price ⇒ o=h=l=c); `merge_candles(old: list[Candle], new: list[Candle]) -> list[Candle]` (same bucket ⇒ combine o of old, c of new, max/min); `trim(candles, keep_from_ms)`; frozen `Genesis(state: MarketState, candles_1m: dict[str, list[Candle]], candles_1h: ..., candles_1d: ..., news: list[NewsEvent], earnings, dividends, fund_navs)`; `generate_genesis(sim, launch_ms: int, days: int = 365) -> Genesis`: from `launch_ms − days` to `launch_ms − min(days, 31) d` with 1 h steps (skipped when empty), then to `launch_ms` with 60 s steps (tests use small `days` for speed); 1d candles for the whole year, 1h for the last 31 days, 1m for the last 24 h; news/earnings/dividends of the last 30 days; all fund NAVs. `launch_ms` must be a multiple of 1 h.

- [ ] **Step 1: Failing tests:** `test_aggregate_ohlc` (prices [(0,100),(30s,120),(59s,90),(60s,95)] at 1 min ⇒ two candles (100,120,90,90) and (95,95,95,95)); `test_ohlc_invariant` (property over a generated day: l ≤ o,c ≤ h); `test_merge_candles_same_bucket`; `test_genesis_shapes` (seed fixed, launch 2027-01-01T00:00Z: 365 daily candles per company (±1 for the boundary bucket), 31×24 hourly, 1440 minute candles; state.t_ms == launch); `test_genesis_is_deterministic`; `test_genesis_runtime` (completes in < 90 s; mark `@pytest.mark.slow` and register the marker in pyproject).
- [ ] **Steps 2-4:** FAIL → implement → 6 passed.
- [ ] **Step 5:** Commit `feat(engine): generate one year of history and candles`.

### Task 10: Public files (schema v1) and CLI

**Files:** Create `engine/market_engine/publish.py`, `engine/market_engine/cli.py`, `engine/market_engine/__main__.py`; Modify `CLAUDE.md` (Komutlar: genesis/advance usage), `README.md` (one line under Development); Test `engine/tests/test_publish.py`, `engine/tests/test_cli.py`.

**Interfaces:**
- Consumes: everything above.
- Produces, under an output dir (all JSON canonical: `sort_keys=True`, `separators=(",", ":")`, `ensure_ascii=False`, UTF-8; `.gz` via `gzip.GzipFile(mtime=0)`):
  - `manifest.json`: `{"schema_version": 1, "generated_at_ms", "tick_seconds", "windows": [{"start_ms", "end_ms", "path"}]}` (windows sorted, last 2 days kept).
  - `universe.json`: sectors (`id`, `name_key`, `risk`), companies (`id`, `name`, `sector_id`, `shares_outstanding`, `dividend_yield`), funds (`id`, `name`, `kind`, `sector_id`, `risk`).
  - `ticks/<start_ms>.json.gz`: one file per aligned 6-hour window (00/06/12/18 UTC): `{"start_ms", "step_ms", "companies": [ids], "prices": {id: [kuruş ints]}}`, length = 6 h / 10 s = 2160 per company.
  - `candles/1m.json.gz` (last 24 h), `candles/1h.json.gz` (last 31 d), `candles/1d.json.gz` (all): `{id: [[t_ms, o, h, l, c], ...]}`.
  - `news.json`: last 30 days + future events inside published windows: `[{"id", "time_ms", "kind", "template_id", "company_id", "sector_id", "params"}]` — no `effect`.
  - `corporate.json`: `{"earnings": [{company_id, time_ms, week_index, net_income_kurus, eps_kurus, book_value_per_share_kurus}], "dividends": [{company_id, announce_ms, ex_ms, amount_per_share_kurus}]}` — no `surprise`.
  - `funds.json`: `{fund_id: [[day_ms, nav_e4], ...]}`.
  - `publish.write_outputs(out_dir: Path, universe, genesis_or_previous..., now_ms)`; `publish.read_previous(out_dir) -> Previous` (candles, news, corporate, funds, manifest) used by `advance`.
- CLI (`python -m market_engine`), seed from env `MARKET_SEED`, key from env `STATE_KEY`; `--no-encrypt` allowed only together with `--dev` (prints a warning) for local experiments:
  - `genesis --out DIR --state FILE --launch ISO8601` → history + first windows up to launch + 12 h; writes state at the end of the last generated window.
  - `advance --out DIR --state FILE --now ISO8601` (default: current UTC time, read only in `cli.py`) → generates every missing 6-hour window until `ceil6h(now + window_hours)`, merges candles/news/corporate/funds with the previous files, trims, rewrites manifest, saves state.
  - Exit codes: 0 ok; 2 missing/invalid env or args (message names the variable); 3 state cannot be decrypted/parsed.

- [ ] **Step 1: Failing tests:**
  - `test_publish_bytes_deterministic` (two genesis runs into two temp dirs ⇒ every file's SHA-256 equal; uses a short genesis: monkeypatch history length via a `days` parameter on `generate_genesis`, default 365).
  - `test_published_files_hide_internal_values` (no file text contains `log_value`, `effect`, `surprise`, `rumor`, `truth`).
  - `test_tick_window_shape` (2160 prices per company, start aligned to 6 h).
  - `test_news_has_template_ids_only` (every published news `template_id` exists in templates; no `text` field).
  - `test_cli_genesis_then_advance` (env seed+key; genesis then advance with `--now` 13 h later ⇒ new window files exist, manifest lists them, previous windows unchanged byte-for-byte).
  - `test_cli_advance_twice_same_now_is_idempotent`.
  - `test_cli_missing_seed_exits_2` / `test_cli_wrong_key_exits_3`.
- [ ] **Steps 2-4:** FAIL → implement → all pass; then a manual smoke run: `MARKET_SEED=local-dev-seed-0001 engine/.venv/Scripts/python -m market_engine genesis --dev --no-encrypt --out engine/out --state engine/out/state.json --launch 2027-01-01T00:00:00Z` → prints file list, finishes in < 90 s, `engine/out` stays git-ignored.
- [ ] **Step 5:** Update CLAUDE.md/README, commit `feat(engine): write schema v1 files and add genesis/advance CLI`.

---

## Out of scope for Phase 2

GitHub Actions scheduling and hosting (Phase 3), any app code (Phase 4), price impact and whales beyond the hook (stage 2), lesson scenarios.
