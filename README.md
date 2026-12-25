# Stock Market Game (working title)

![health](https://github.com/erenbag/stock-market-game/actions/workflows/health.yml/badge.svg)

> The final game name will be chosen later and lives in one place: [`config/game.json`](config/game.json).

**Learn how the stock market works by playing in a fully fictional one.**
A portrait mobile game (Android first) where everyone trades in the same shared, simulated market:
20 fictional companies, news that moves prices, funds, dividends and lessons that unlock as you learn.

🇹🇷 *Kurgusal bir borsada oynayarak borsayı öğreten, dikey ekranlı mobil oyun. Gerçek para, gerçek şirket ve yatırım tavsiyesi yok.*

---

## Principles

- **Fully fictional.** No real money, no real company names, no real market data.
- **Teaches, does not advise.** No investment advice, no loot boxes; real money never buys an in-game advantage.
- **Honest signals.** News signals are right about 7 times out of 10, so players do not learn false confidence.
- **Minimal personal data.** Play without an account; sign-up is optional.
- **Warns, never blocks.** The game can scare you before a risky trade, but the decision is yours.

## Features (first release)

| | |
| --- | --- |
| 📈 Market | 20 fictional companies in 5 sectors, one shared market that runs 24/7, prices every 10 s |
| 💸 Trading | Buy and sell, small commission, stop-loss |
| 🧺 Funds | Sector funds plus two independent funds (money-market style and a more volatile one), risk scores 1-7, dividends |
| 📰 News | Template-based news; fundamental news moves a company's value, rumors move only its price |
| 🎓 Lessons | Short lessons with a mini task each, including common traps; levels 1-3 |
| 🏢 Office | Your office grows with your level, from a home desk to a big office |

Turkish first, built for localization from day one; English is planned.

Later: short selling, leverage, futures, IPOs, options, market impact and "whale" players, a prediction puzzle and friend leagues.

## How it works

```mermaid
flowchart LR
    A[GitHub Actions<br/>every 6 h] --> B[Python engine<br/>seeded, deterministic]
    B --> C[Static files<br/>next 12 h of prices + news]
    C --> D[GitHub Pages]
    D --> E[Flutter app<br/>plays files back by clock]
    B -. encrypted state .-> F[(repo)]
```

- All prices are computed by the **engine**; the phone only downloads and displays them, so every player sees the same market.
- The engine is **seeded and deterministic**: the same seed produces the same market (used for tests and lesson scenarios). The seed is kept in GitHub Secrets.
- No always-on server in the first release: a scheduled workflow generates the next 12 hours of data and publishes it as static files.

## Repository layout

| Folder | What |
| --- | --- |
| [`engine/`](engine/) | Python price engine |
| [`app/`](app/) | Flutter (Dart) mobile app |
| [`config/`](config/) | Shared settings: game name, starting cash, commission, ... |
| [`docs/`](docs/) | Design, plan, requirements, architecture (see [Documentation](#documentation)) |

## Documentation

All in Turkish except this file. Start with the design, then the process.

| Doc | Question it answers |
| --- | --- |
| [`docs/tasarim.md`](docs/tasarim.md) | What is the game? (approved design) |
| [`docs/plan.md`](docs/plan.md) | In which phases, with which gates and risks? |
| [`docs/gereksinimler.md`](docs/gereksinimler.md) | What must it do, and how is that accepted? (FR/NFR) |
| [`docs/mimari.md`](docs/mimari.md), [`docs/adr/`](docs/adr/) | How is it built, and why? |
| [`docs/veri-modeli.md`](docs/veri-modeli.md) | Which on-device and Supabase data? |
| [`docs/test-stratejisi.md`](docs/test-stratejisi.md) | What is tested, where, when? |
| [`docs/guvenlik.md`](docs/guvenlik.md), [`SECURITY.md`](SECURITY.md) | Threats, controls, how to report |
| [`docs/surec.md`](docs/surec.md) | How do we work? (Ready/Done) |
| [`docs/runbook.md`](docs/runbook.md) | The publish pipeline broke: what do I do? |
| [`docs/yayin.md`](docs/yayin.md) | How does the app get into Google Play, and how is a bad release stopped? |
| [`CHANGELOG.md`](CHANGELOG.md) | What changed per release? |

## Roadmap

| Phase | | Status |
| --- | --- | --- |
| 1 | Setup: repo, tooling, CI, empty engine and app | ✅ done ([PR #1](https://github.com/erenbag/stock-market-game/pull/1)) |
| 2 | Price engine: companies, fundamental value, news, funds, dividends, history | ✅ done ([PR #2](https://github.com/erenbag/stock-market-game/pull/2)) |
| 2b | Process, quality and security docs | ✅ done ([PR #58](https://github.com/erenbag/stock-market-game/pull/58)) |
| 3 | Publishing pipeline: scheduled GitHub Actions → GitHub Pages | ✅ done ([PR #67](https://github.com/erenbag/stock-market-game/pull/67)) |
| 4 | Flutter skeleton: office, monitor, market, news, portfolio | ✅ done ([PR #77](https://github.com/erenbag/stock-market-game/pull/77)) |
| 5 | Trading: buy/sell, commission, stop-loss, funds, dividends | code finished, waiting for measurements on a phone ([PR #80](https://github.com/erenbag/stock-market-game/pull/80)) |
| 6 | News and lessons: levels 1-3, level-ups, changing office | code finished, in testing |
| 7 | Accounts and release: Supabase sign-in, onboarding tour, closed test, Play Store | |

## Development

```sh
python -m venv engine/.venv && engine/.venv/Scripts/python -m pip install -e "engine[dev]"
engine/.venv/Scripts/python -m pytest engine/tests scripts/tests -n 6 --dist loadfile
engine/.venv/Scripts/python -m ruff check engine scripts
engine/.venv/Scripts/python scripts/sync_config.py --check   # app files match config/*.json
MARKET_SEED=local-dev-seed-0001 engine/.venv/Scripts/python -m market_engine genesis --dev --no-encrypt --out engine/out --state engine/state/state.json --launch 2027-01-01T00:00:00Z   # local test market
cd app && flutter pub get && flutter analyze && flutter test  # Flutter 3.50.3
```

On Linux/macOS use `engine/.venv/bin/python`. CI runs the same checks on every push and pull request.

## Tech stack

Python 3.12 · pytest · Flutter / Dart · GitHub Actions · GitHub Pages · Supabase Auth (phase 7; see ADR-0008)

## License

[MIT](LICENSE)
