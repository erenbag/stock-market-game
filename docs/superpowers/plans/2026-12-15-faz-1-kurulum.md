# Phase 1 (Setup) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Empty Python engine and empty Flutter app that build, with tests running locally and in CI; the app opens in portrait and shows the game name read from `config/game.json`.

**Architecture:** `engine/` is an installable Python package `market_engine`. `scripts/sync_config.py` is the single bridge from `config/game.json` to the app: it generates a Dart constants file plus the Android/iOS display names, and has a `--check` mode for CI. The app uses Flutter's gen-l10n with Turkish as template locale and an empty English skeleton.

**Tech Stack:** Python 3.12, pytest, ruff; Flutter 3.50.3 stable (Dart 3.14), flutter_localizations, intl; GitHub Actions.

**Spec:** `docs/tasarim.md` (phase list "Geliştirme fazları" item 1) and `docs/plan.md` (master plan, Phase 1 and Global Constraints).

## Global Constraints

- Code, comments, commit messages in English; UI text in Turkish (via ARB, never hard-coded in widgets except the game name constant).
- Game name lives only in `config/game.json` (`"game_name": "borsa-oyunu"`); every other place is generated from it.
- Android/iOS package id: `io.github.erenbag.stockgame` (`flutter create --org io.github.erenbag --project-name stockgame`).
- Portrait only (`DeviceOrientation.portraitUp`).
- No secrets in the repo; nothing in this phase needs one.
- Line endings LF (`.gitattributes` already enforces `* text=auto eol=lf`).
- Python `requires-python = ">=3.12"`.
- Environment (Windows, Git Bash): Flutter is at `/c/dev/flutter/bin/flutter` (not on this shell's PATH — call it by full path). Python 3.12 is `python`. Create the engine venv at `engine/.venv` (git-ignored) and use `engine/.venv/Scripts/python`.
- Commit messages end with the line `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. **Generated files drift from config:** someone edits `config/game.json` but forgets to regenerate. Expect: `python scripts/sync_config.py --check` exits 1 and names the stale file. Test in Task 2.
2. **Config missing a key or wrong type:** expect `ValueError` naming the key, not a `KeyError`/`TypeError` deep inside. Test in Task 1.
3. **Game name with characters that break XML/Dart/plist** (e.g. `&`, `'`, `"`): expect proper escaping in all three generated files. Test in Task 2.
4. **Missing English translation key:** app must still render (falls back to Turkish template). Covered by gen-l10n behaviour; smoke test asserts default locale `tr`. Task 2.
5. **CI on a clean machine:** generated files are committed, so `flutter test` works without running the script first; `--check` guards drift. Task 3.

---

### Task 1: Engine package and config loader

**Files:**
- Create: `engine/pyproject.toml`, `engine/market_engine/__init__.py`, `engine/market_engine/config.py`, `engine/tests/test_config.py`
- Delete: `engine/.gitkeep`
- Modify: `.gitignore` (add `.claude/worktrees/` and `.superpowers/`)

**Interfaces:**
- Produces: `market_engine.__version__ = "0.1.0"`; `market_engine.config.GameConfig` frozen dataclass with fields `game_name: str`, `currency: str`, `starting_cash: int`, `commission_rate: float`, `tick_seconds: int`, `window_hours: int`, `signal_accuracy: float`; `market_engine.config.load_config(path: Path | None = None) -> GameConfig`. Default path = `<repo root>/config/game.json`, located relative to `config.py` (`Path(__file__).resolve().parents[2] / "config" / "game.json"`). Keys starting with `_` are ignored; unknown other keys raise `ValueError`; missing key raises `ValueError` whose message contains the key name; wrong type (e.g. string for `starting_cash`; `bool` is not an int) raises `ValueError` containing the key name. `int` is accepted where `float` is expected.

- [ ] **Step 1: Write failing tests** in `engine/tests/test_config.py`:

```python
def test_load_config_reads_repo_defaults():
    cfg = load_config()
    assert cfg.game_name == "borsa-oyunu"
    assert cfg.currency == "TRY"
    assert cfg.starting_cash == 100000
    assert cfg.commission_rate == 0.001
    assert cfg.tick_seconds == 10
    assert cfg.window_hours == 12
    assert cfg.signal_accuracy == 0.7

def test_load_config_rejects_missing_key(tmp_path):   # only game_name present
    ...  # pytest.raises(ValueError, match="starting_cash")

def test_load_config_rejects_wrong_type(tmp_path):    # full valid dict but "starting_cash": "100000"
    ...  # pytest.raises(ValueError, match="starting_cash")

def test_load_config_ignores_comment_keys(tmp_path):  # valid dict + "_comment": "x" loads fine

def test_load_config_rejects_unknown_key(tmp_path):   # valid dict + "foo": 1
    ...  # pytest.raises(ValueError, match="foo")

def test_config_is_frozen():
    ...  # assigning cfg.starting_cash raises dataclasses.FrozenInstanceError
```

- [ ] **Step 2:** `python -m venv engine/.venv && engine/.venv/Scripts/python -m pip install -e "engine[dev]"` will fail (no pyproject) — create `pyproject.toml` first (setuptools backend, name `market-engine`, version `0.1.0`, `requires-python = ">=3.12"`, no runtime deps, optional `dev = ["pytest>=8", "ruff>=0.6"]`, `[tool.pytest.ini_options] testpaths = ["tests"]`, `[tool.ruff] line-length = 100, target-version = "py312"`), install, then run `cd engine && .venv/Scripts/python -m pytest -v` → FAIL (import error).
- [ ] **Step 3:** Implement `config.py` and `__init__.py`.
- [ ] **Step 4:** `cd engine && .venv/Scripts/python -m pytest -v` → 6 passed; `.venv/Scripts/python -m ruff check .` → `All checks passed!`
- [ ] **Step 5:** Commit `chore(engine): scaffold package and config loader`.

### Task 2: Flutter app, portrait lock, l10n, config-driven name

**Files:**
- Create: `app/` via `/c/dev/flutter/bin/flutter create --org io.github.erenbag --project-name stockgame --platforms android,ios app` (remove `app/.gitkeep` first)
- Create: `scripts/sync_config.py`, `scripts/tests/test_sync_config.py`, `app/lib/config/game_config.g.dart` (generated, committed), `app/l10n.yaml`, `app/lib/l10n/app_tr.arb`, `app/lib/l10n/app_en.arb`
- Modify: `app/lib/main.dart` (replace counter demo), `app/test/widget_test.dart` → rename to `app/test/smoke_test.dart`, `app/pubspec.yaml`, `app/android/app/src/main/AndroidManifest.xml`, `app/android/app/src/main/res/values/strings.xml` (create if missing), `app/ios/Runner/Info.plist`

**Interfaces:**
- Consumes: `config/game.json` keys from Task 1 (read with plain `json`; the script must not import `market_engine`, so it runs without the engine installed).
- Produces:
  - `scripts/sync_config.py` CLI: `python scripts/sync_config.py` writes the generated files; `python scripts/sync_config.py --check` writes nothing, exits 0 if all are up to date, else exits 1 and prints each stale path. Functions: `render_outputs(config: dict, repo_root: Path) -> dict[Path, str]` (pure; path → full expected file content) and `main(argv: list[str] | None = None, repo_root: Path | None = None) -> int`.
  - Generated targets: (a) `app/lib/config/game_config.g.dart` — header comment `// GENERATED by scripts/sync_config.py from config/game.json. Do not edit.` then `abstract final class GameConfig` with `static const` fields `gameName` (String), `currency` (String), `startingCash` (int), `commissionRate` (double), `tickSeconds` (int), `windowHours` (int), `signalAccuracy` (double); strings emitted as Dart single-quoted literals with `\`, `'`, `$` escaped. (b) `app/android/app/src/main/res/values/strings.xml` — whole file owned by the script: `<?xml version="1.0" encoding="utf-8"?>` + `<resources><string name="app_name">…</string></resources>`, XML-escaped (`&`, `<`, `>`, `'` → `\'`, `"` → `\"` per Android string rules). (c) In `app/ios/Runner/Info.plist`, only the `<string>` value following `<key>CFBundleDisplayName</key>` is replaced (XML-escaped); the rest of the file is preserved byte-for-byte.
  - `AndroidManifest.xml` `android:label="@string/app_name"`.
  - ARB: `app_tr.arb` (template, `"@@locale": "tr"`) with at least `"appTagline": "Kurgusal borsada oynayarak öğren"`; `app_en.arb` with only `"@@locale": "en"`. `l10n.yaml`: `arb-dir: lib/l10n`, `template-arb-file: app_tr.arb`, `output-localization-file: app_localizations.dart`, `untranslated-messages-file: build/untranslated.txt` (use `synthetic-package: false` only if the Flutter version requires an explicit output dir — follow what `flutter gen-l10n` accepts on 3.50.3).
  - `main.dart`: `void main()` sets `SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp])` after `WidgetsFlutterBinding.ensureInitialized()`, then `runApp(const StockGameApp())`. `StockGameApp` is a `MaterialApp` with `title: GameConfig.gameName`, `locale: const Locale('tr')`, `supportedLocales: AppLocalizations.supportedLocales`, localization delegates, and a home `Scaffold` showing `GameConfig.gameName` (headline) and `AppLocalizations.of(context)!.appTagline` centered.

- [ ] **Step 1: Write failing tests.**
  Python (`scripts/tests/test_sync_config.py`, run from repo root with `engine/.venv/Scripts/python -m pytest scripts/tests -v`), each using a temp repo root containing a copied `config/game.json` and a minimal `app/ios/Runner/Info.plist` fixture with `CFBundleDisplayName`:
  - `test_writes_android_label` — after `main([], tmp)`, strings.xml contains `<string name="app_name">borsa-oyunu</string>`.
  - `test_writes_dart_constants` — generated Dart contains `static const String gameName = 'borsa-oyunu';` and `static const int startingCash = 100000;` and `static const double commissionRate = 0.001;`.
  - `test_updates_ios_display_name_only` — Info.plist display name replaced; every other line unchanged.
  - `test_escapes_special_characters` — `game_name` = `Tom's & "Co" $x` → Dart literal `'Tom\'s & "Co" \$x'`, Android `Tom\'s &amp; \"Co\" $x`, plist `Tom's &amp; "Co" $x` (plist: escape `&`, `<`, `>` only).
  - `test_check_passes_when_up_to_date` — `main([], tmp)` then `main(["--check"], tmp) == 0`.
  - `test_check_fails_and_names_stale_file` — then change `game_name` in tmp config; `main(["--check"], tmp) == 1` and stdout contains `strings.xml`.
  - `test_repo_is_in_sync` — `main(["--check"], <real repo root>) == 0`.
  Dart (`app/test/smoke_test.dart`): pumping `StockGameApp` then `pumpAndSettle` → `find.text('borsa-oyunu')` finds one widget; `find.text('Kurgusal borsada oynayarak öğren')` finds one; `Localizations.localeOf(context)` is `Locale('tr')`.
- [ ] **Step 2:** Run both → FAIL.
- [ ] **Step 3:** `flutter create`, add `flutter_localizations` (sdk) and `intl` (`flutter pub add intl` — the version `flutter_localizations` pins) and `flutter: generate: true` to pubspec, write ARB/l10n.yaml, implement `sync_config.py`, run it, write `main.dart`.
- [ ] **Step 4:** `engine/.venv/Scripts/python -m pytest scripts/tests -v` → 7 passed; `cd app && /c/dev/flutter/bin/flutter analyze` → `No issues found!`; `/c/dev/flutter/bin/flutter test` → `All tests passed!`; `/c/dev/flutter/bin/flutter build apk --debug` → `Built build/app/outputs/flutter-apk/app-debug.apk`.
- [ ] **Step 5:** Commit `chore(app): scaffold flutter app with portrait lock, l10n and config-driven name`.

### Task 3: CI workflow and documented commands

**Files:**
- Create: `.github/workflows/ci.yml`
- Modify: `CLAUDE.md` (fill the "Komutlar" section — Turkish prose, commands verbatim), `README.md` (short "Development" section, English)

**Interfaces:**
- Consumes: commands from Tasks 1-2.
- Produces: workflow `CI` triggered on `push` and `pull_request`, two jobs:
  - `engine` (ubuntu-latest): `actions/checkout@v4`, `actions/setup-python@v5` with `python-version: "3.12"`, `pip install -e "engine[dev]"`, `ruff check engine scripts`, `pytest engine/tests scripts/tests`.
  - `app` (ubuntu-latest): checkout, setup-python 3.12, `python scripts/sync_config.py --check`, `subosito/flutter-action@v2` with `channel: stable` and `flutter-version: 3.50.3`, then in `app/`: `flutter pub get`, `flutter analyze`, `flutter test`.

- [ ] **Step 1:** Write `ci.yml`. Validate it parses: `engine/.venv/Scripts/python -c "import yaml,sys; yaml.safe_load(open('.github/workflows/ci.yml'))"` (install `pyyaml` into the venv only for this check; do not add it to pyproject) → no output, exit 0.
- [ ] **Step 2:** Run every command the workflow runs, locally, from the repo root (using the venv python and full flutter path) → all pass. Ruff must also be clean on `scripts/`.
- [ ] **Step 3:** Fill CLAUDE.md "Komutlar" and README "Development".
- [ ] **Step 4:** Commit `ci: run engine and app checks on push`.
- Note: the workflow is verified green on GitHub when the branch is pushed during branch finishing, not inside this task.
