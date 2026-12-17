# Changelog

All notable changes to this project are documented in this file.
The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and the project follows [Semantic Versioning](https://semver.org/) (`0.x` until the first release).

## [Unreleased]

### Changed
- Daily candles (`candles/1d`) now start at the market day boundary, 21:00 UTC (00:00 Istanbul), set by the new `market_day_start_utc_hour` in `config/game.json`; fund NAV time derives from the same value (unchanged, 21:00 UTC). 1m and 1h candles stay UTC-aligned. Changing the value needs a new genesis (market reset; see runbook 13.1). `GameConfig.marketDayStartUtcHour` is generated for the app.

- App: profile screen (level, language, data note, version) and an education placeholder; the version comes from one `AppVersion` that also feeds the `User-Agent`. App version is now `0.2.0+2`.
- App: the monitor header wraps instead of overflowing at 200% text scale; accessibility tests (tap target, labels, contrast, large text) cover every screen. Manual TalkBack list in `docs/erisilebilirlik-kontrol.md`.

### Fixed
- Publish and genesis retry the Pages deploy once after a 20 s pause; deploy-pages can miss an artifact uploaded moments earlier in the same job (actions/deploy-pages#451). Seen on the first live genesis.

Phase 2b: process, quality and security docs.

### Added
- Process doc (Kanban, test-first, Definition of Ready/Done), requirements, architecture with ADRs, data model draft.
- Test strategy, property tests (hypothesis) and a coverage gate of 96%.
- Security policy, threat model and MASVS checklist; Dependabot.
- Issue and pull request templates.

### Changed
- GitHub Actions pinned to commit SHAs, with least-privilege permissions and concurrency groups.
- Repository settings: branch protection on `main`, CodeQL and private vulnerability reporting enabled.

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

[Unreleased]: https://github.com/erenbag/stock-market-game/compare/engine-v0.2.0...HEAD
[engine-v0.2.0]: https://github.com/erenbag/stock-market-game/compare/engine-v0.1.0...engine-v0.2.0
[engine-v0.1.0, app-v0.1.0]: https://github.com/erenbag/stock-market-game/releases/tag/engine-v0.1.0
