# Changelog

All notable changes to this project are documented in this file.
The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and the project follows [Semantic Versioning](https://semver.org/) (`0.x` until the first release).

## [Unreleased]

Phase 2b: process, quality and security docs.

### Added
- Operations runbook for the publish pipeline (`docs/runbook.md`).
- Process doc (Kanban, test-first, Definition of Ready/Done), requirements, architecture with ADRs, data model draft.
- Test strategy, property tests (hypothesis) and a coverage gate of 96%.
- Security policy, threat model and MASVS checklist; Dependabot.
- Issue and pull request templates.

### Changed
- GitHub Actions pinned to commit SHAs, with least-privilege permissions and concurrency groups.
- Repository settings: branch protection on `main`, CodeQL and private vulnerability reporting enabled.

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
