# Changelog

All notable changes to this project are documented in this file.
The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and the project follows [Semantic Versioning](https://semver.org/) (`0.x` until the first release).

## [Unreleased]

### Added
- Privacy text (Turkish law KVKK included) in the app under Profile, readable without internet, and as `web/gizlilik.html` next to the market files. `privacy_controller`, `privacy_contact` and `privacy_date` in `config/game.json` fill it in; until then the page is not published and `scripts/privacy_page.py --release` fails. A problem with the page never stops the publication of the market (#46, #55).
- `scripts/check_release.py` inspects a release bundle before an upload: signature, permissions, debuggable, API levels, version, 16 KB page alignment, traces of secrets, legacy Supabase keys included (#71).
- `docs/yayin.md`: store texts, answers to the Play forms, upload key, internal and closed test, staged rollout and stopping a bad release; a test checks the texts (#56).

### Changed
- App: release builds are signed with an upload key kept outside the repository (`STOCKGAME_KEY_PROPERTIES`) and stop without it; `-PdebugSigning=true` signs a build for measurements with the debug key (#71).
- App: `minSdk` is fixed at 24 instead of following Flutter (NFR-12).
- Engine test suite runs in parallel (`pytest-xdist`, one worker per test file); same tests and coverage gate.
- Engine: daily candles (`candles/1d`) now start at the market day boundary, 21:00 UTC (00:00 Istanbul), set by the new `market_day_start_utc_hour` in `config/game.json`; fund NAV time derives from the same value (unchanged, 21:00 UTC). 1m and 1h candles stay UTC-aligned. Changing the value needs a new genesis (market reset; see runbook 13.1). `GameConfig.marketDayStartUtcHour` is generated for the app.
- Engine: `corporate.json` keeps dividends for 400 days after the announcement (news and earnings stay at 30 days), so a player returning after a long absence can still collect them.

### Fixed
- Engine: a dividend whose amount rounds to 0 kuruş is no longer emitted (#47).
- Config: the engine and `sync_config` reject a `commission_rate` outside 0 <= rate < 1.
- Publish and genesis retry the Pages deploy once after a 20 s pause; deploy-pages can miss an artifact uploaded moments earlier in the same job (actions/deploy-pages#451). Seen on the first live genesis.

Phase 6a: new news model, to be tagged `engine-v0.4.0`. It goes live at 2026-12-28T00:00:00Z (`LIVE_SCHEDULE`); prices before that moment do not change (ADR-0012).

### Added
- Engine: news model 2. About 90 % of the effect of an item is in its first tick; the hour after it is uncertain. New kinds `major` and `long_term` (effect runs 21 days); every rumour is confirmed (7 in 10) or denied after 10 minutes to 24 hours (`rumor_confirmed`, `rumor_denied`). Some news leaks a little beforehand, and moves of the same size happen without news.
- Engine: `news.json` rows of follow-ups carry an optional `follow_up_of`; `schema_version` stays 1.
- Engine: versioned models with switch times. Prices up to a switch stay byte for byte the same, and the market is not reset (runbook 15).
- Tests: statistical checks that no simple trading rule leaves a certain profit (`test_news_edge.py`).

### Changed
- Engine: state file version 3 records the switches that were passed (`news_models`); version 2 is still read. Older code cannot read version 3.
- Engine: `advance` makes published windows again and stops with exit code 3, before writing, if prices, candles, news, earnings, dividends or fund NAVs would differ from the publication, or if a listed window is missing. A run aimed before the published end continues to that end.
- Engine: `advance --now` with a time before the last publication stops with exit code 2. Runs without `--now` are not affected.

Phase 2b: process, quality and security docs.

### Added
- Process doc (Kanban, test-first, Definition of Ready/Done), requirements, architecture with ADRs, data model draft.
- Test strategy, property tests (hypothesis) and a coverage gate of 96%.
- Security policy, threat model and MASVS checklist; Dependabot.
- Issue and pull request templates.

### Changed
- GitHub Actions pinned to commit SHAs, with least-privilege permissions and concurrency groups.
- Repository settings: branch protection on `main`, CodeQL and private vulnerability reporting enabled.

## [app-v0.4.0] - unreleased

Phase 6: news, lessons, levels and chart tools. The code is finished; the measurements on a phone and the final review are open. The pictures of the small and the big office are not in the app yet: levels 2 and 3 show the home desk.

### Added
- App: the News tab and the news of a stock (#38): company, sector, earnings and dividend news in one list by day, with the kind of news but no hint whether it is good or bad. A rumour gets its result only once that is published. News is listed for 7 days, long-term news for 21. "New" and a dot mark what the player has not seen; news the app does not know gets a general text.
- App: 17 lessons in Turkish for levels 1 to 3 (#39), each with an example and a mini task with three answers, and a note on real life where the game differs from it. All of them can be read at every level. The first time a player meets a topic a pop-up offers its lesson, at most one each time a screen is opened; "Not now" is for good.
- App: levels (#40): the level is raised when its conditions were met at the daily closes, also those during an absence, and is never taken back. A window shows every condition and how far the player is; another one announces the new title, office and tools.
- App: tools open by level (#41): new stop-loss orders, buying sector funds and candles at level 2, indicators and the value table at level 3. Locked tools say so and lead to the conditions. Orders and holdings that are there already keep working.
- App: candle chart, moving average and RSI on the stock screen, and a table of all stocks with price, P/E and P/B in the Market tab (#42). They are calculated from published values; nothing is traded at them.
- Config: the conditions for reaching a level are in the new `config/levels.json`; `sync_config` validates the file strictly and generates `app/lib/config/level_rules.g.dart` (#20).
- App: ledger schema v2 stores earned levels and shown lesson pop-ups. An existing ledger is migrated in one transaction after a backup, which is removed only when the audit of the migrated ledger is clean (#40).

### Changed
- App: market data is verified and parsed off the UI isolate; a refresh that finds the same manifest and signature reads no data files again, and the timer stops in the background (#72).
- App: the office chip and the profile show the real level, and a dash while the account is not open.
- App: the stop-loss sheet says that major news can make the sale happen at a lower price.

### Fixed
- App: a stop-loss that is worked out from candles after a long absence no longer gets a better price than one that fires while the prices are still there: it also counts the close of the candle. Sales that are booked already do not change.
- App: after a resume the news stands still until the first refresh has ended, so a phone clock set ahead shows no future news in that time.

## [app-v0.3.0] - 2026-12-23

Phase 5: trading (stocks, funds, stop-loss, dividends, portfolio; [PR #80](https://github.com/erenbag/stock-market-game/pull/80)).

### Added
- App: the Portfolio tab (#35, #36, #37): total value and return since the start, cash and what is set aside, allocation as a bar and as text, holdings with average cost, value, profit and share, waiting fund orders with cancel, and the last 20 movements, dividends and stop-loss sales made while away included. Values follow the live price; one unknown price makes the total a dash, never a partial sum. The monitor header shows the return above the cash.
- App: stop-loss sheet (#33), opened from a stock in the portfolio: price level and quantity, what the order does and does not do, and cancelling the active order. Selling a whole holding says that its stop-loss is cancelled too.
- App: when the saved account cannot be reached, a "Try again" button opens it again without restarting the app (#37).
- App: funds (#34): a Stocks | Funds choice above the market list, seven funds with risk, daily price and last change, a fund screen with chart and waiting orders, and an order sheet that takes an amount to buy or units to sell. It says that the order is filled at the next daily price and when that is in the phone's time zone; a waiting order can be cancelled. A sale that would leave less than half a kuruş becomes a sale of everything, and the sheet says so.
- App: buy and sell sheet on the stock screen (#31, #32): quantity with "max"/"all", amount, commission, total and cash afterwards at the live price, the share of the portfolio after a buy and an "Are you sure?" question above the limit. The result shows the trade as it was booked; a closed market or a refused order says why, in Turkish and English. The monitor header shows the real balance.
- App: the ledger is connected to the running app: it opens after the first frame, dividends, fund orders and stop-losses are applied as the market moves, and a failure closes trading with a reason instead of touching the file (#37).
- App: a schema migration of the ledger first writes a checked backup next to the file and does not start without it (#37). There is only schema v1 so far, so no migration runs yet. A backup whose ledger is gone is kept under another name and never deleted.
- Tests: the ledger survives a writer process killed at 20 moments and 1,000 random operations with injected failures (#37). CI checks the line coverage of `lib/domain/` (96%) and `lib/data/ledger/` (95%) with `scripts/check_dart_coverage.py`.
- App: stop-loss orders, fund orders filled at the next NAV, and their cancellation (#33, #34); dividends, fund fills and stop-losses that came due while the app was closed are applied in time order in one transaction (#35).
- App: buying and selling a stock as one atomic ledger transaction, with rejections returned as codes; repeated orders apply once and selling a whole holding cancels its stop order (#31).
- App: on-device ledger database (SQLite via drift): append-only tables, triggers, audits A-1 to A-13 and first-run setup (#37). CI checks that the generated drift code and the v1 schema dump are current.

### Changed
- App version is now `0.3.0+3`.
- App: with large text the tab names of the monitor shrink instead of being cut.
- App: the Learn tab says that you can trade while the lessons are being made.
- App: Android cloud backup and device-to-device transfer of game data are turned off until the Phase 7 account sync.
- Data model for the on-device database is final (`docs/veri-modeli.md`); fund orders fill at the next daily NAV (ADR-0011).
- App: added `drift`, `sqlite3` and `path` (dev: `drift_dev`, `build_runner`).
- App: integer money math for trading and the account model, with rounding vectors shared with the engine tests in `engine/tests/vectors/`.
- Config: new `concentration_warn_share` in `config/game.json`. The app's generated config now holds integers, `GameConfig.commissionPpm` and `GameConfig.concentrationWarnBp`; `GameConfig.commissionRate` is removed. `sync_config` rejects values with no exact integer form.

### Fixed
- App: a pause before the ledger has started no longer lets events be applied with an unchecked clock on resume.
- App: prices and the stale-data banner follow new market data as soon as a refresh has replaced the cache; until now they kept using the old data until the app was restarted.

## [app-v0.2.0] - 2026-12-18

Phase 4: Flutter skeleton (live market on the phone).

### Added
- App: signed data verification (Ed25519 manifest signature, per-file SHA-256, path allowlist, `schema_version` 1, small-order key rejection) and an atomic on-disk cache; unverified data never enters the cache (#26, #48).
- App: `ServerClock` from the HTTP `Date` header, so prices follow server time even when the device clock is wrong (#26).
- App: `MarketPlayback` and chart series built from ticks and candles up to "now" (no future data shown), 10 s ticker, money formatting in kuruş (#27).
- App: office, bottom tabs (Office, Education, Profile) and the monitor with Market, News and Portfolio tabs (#28).
- App: offline continuation with the last verified data and a "data is not current" banner (#30).
- App: stock screen with price, change, 1D/1W/1M/All chart and passive Buy/Sell buttons (#29).
- App: profile screen (level, language, data note, version) and an education placeholder; the version comes from one `AppVersion` that also feeds the `User-Agent` (#57).
- App: accessibility tests (tap target, labels, contrast, 200% text) over every screen and a manual TalkBack list in `docs/erisilebilirlik-kontrol.md` (#52).
- App: monitor transition integration test (NFR-01).
- ADR-0010: crash reporting through Google Play Console vitals only, no third-party SDK (#53).

### Changed
- App version is now `0.2.0+2`.
- App: the monitor header wraps instead of overflowing at 200% text scale.

### Fixed
- App: starting cash is shown in kuruş with the lira sign (the config value is whole TL; the generator now emits `startingCashKurus`).
- App: Buy and Sell are exposed to screen readers as disabled buttons.
- App: prices keep moving after server time jumps back (device clock corrected or set back); an older signed manifest no longer replaces a newer cache; the first cache load no longer races a resume refresh; the office monitor has a screen-reader tap action.

### Security
- App: HTTPS only, redirects refused, files capped at 50 MiB, `INTERNET` is the only permission and cleartext traffic is off; requests carry only `User-Agent: stockgame/<version>`.

## [engine-v0.3.0] - 2026-12-17

Phase 3: signed publish pipeline.

### Added
- Ed25519 signing of the manifest, per-file sha256 hashes (`manifest.files`) and a `verify` command.
- Hardened `fetch` of the live site, `check` (freshness and signature) and automatic `incident` issues.
- Restore drill (`drill`) that proves the `engine-state` backup restores byte for byte.
- `publish`, `genesis`, `health` and `restore-drill` workflows.
- `scripts/new_secrets.py` to generate and upload the secrets.
- Operations runbook for the publish pipeline (`docs/runbook.md`), including the go-live procedure.
- Config keys `data_base_url` and `data_public_key`.

### Changed
- CI carry-overs #11 and #15-#18 done.

### Security
- Small-order (weak) public keys are rejected.

## [engine-v0.2.0] - 2026-12-15

Phase 2: price engine ([PR #2](https://github.com/erenbag/stock-market-game/pull/2)).

### Added
- Seeded, deterministic price engine with a counter-based RNG.
- 20 fictional companies in 5 sectors and 7 funds, with fund NAVs.
- Exact Ornstein-Uhlenbeck price model, news (`template_id` + `params`), earnings and dividends.
- Simulator with a price-impact hook, so price impact can be added in stage 2.
- AES-GCM encrypted state with exact, seamless resume.
- One-year genesis history and candles.
- Schema v1 output files and the `genesis` / `advance` CLI.

## [engine-v0.1.0, app-v0.1.0] - 2026-12-15

Phase 1: setup ([PR #1](https://github.com/erenbag/stock-market-game/pull/1)).

### Added
- Repository layout, engine package and config loader.
- Flutter app skeleton with portrait lock and config-driven game name.
- i18n via ARB files.
- `scripts/sync_config.py` (generates app config from `config/game.json`, `--check` mode).
- CI workflow (`.github/workflows/ci.yml`).

[Unreleased]: https://github.com/erenbag/stock-market-game/compare/app-v0.3.0...HEAD
[app-v0.3.0]: https://github.com/erenbag/stock-market-game/compare/app-v0.2.0...app-v0.3.0
[app-v0.2.0]: https://github.com/erenbag/stock-market-game/compare/app-v0.1.0...app-v0.2.0
[engine-v0.3.0]: https://github.com/erenbag/stock-market-game/compare/engine-v0.2.0...engine-v0.3.0
[engine-v0.2.0]: https://github.com/erenbag/stock-market-game/compare/engine-v0.1.0...engine-v0.2.0
[engine-v0.1.0, app-v0.1.0]: https://github.com/erenbag/stock-market-game/releases/tag/engine-v0.1.0
