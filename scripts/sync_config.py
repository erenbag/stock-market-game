"""Propagate config/game.json and config/levels.json into the Flutter app's generated files
and the privacy page.

Uses only the standard library (no market_engine import).
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from collections.abc import Callable
from datetime import date
from decimal import Decimal
from fractions import Fraction
from pathlib import Path

DART_REL = "app/lib/config/game_config.g.dart"
STRINGS_REL = "app/android/app/src/main/res/values/strings.xml"
PLIST_REL = "app/ios/Runner/Info.plist"
LEVELS_DART_REL = "app/lib/config/level_rules.g.dart"
LEVELS_REL = "config/levels.json"
PAGE_REL = "web/gizlilik.html"

# Must equal the field names of market_engine.config.GameConfig (tested).
CONFIG_KEYS = (
    "game_name",
    "currency",
    "starting_cash",
    "commission_rate",
    "tick_seconds",
    "window_hours",
    "signal_accuracy",
    "concentration_warn_share",
    "market_day_start_utc_hour",
    "data_base_url",
    "data_public_key",
    "privacy_controller",
    "privacy_contact",
    "privacy_date",
)

# scripts/privacy_page.py does not publish a page with [[...]] in it.
PLACEHOLDER = "[[Yayından önce doldurulacak]]"
MONTHS = (
    "Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran",
    "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık",
)

_EMAIL_RE = re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}")
_PLIST_RE = re.compile(
    r"(<key>CFBundleDisplayName</key>\s*<string>)(.*?)(</string>)", re.DOTALL
)


def _dart_str(value: str) -> str:
    escaped = value.replace("\\", "\\\\").replace("'", "\\'").replace("$", "\\$")
    escaped = escaped.replace("\n", "\\n").replace("\r", "\\r")
    return f"'{escaped}'"


def _xml_text(value: str) -> str:
    return value.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


def _android_str(value: str) -> str:
    escaped = _xml_text(value.replace("\\", "\\\\"))
    escaped = escaped.replace("'", "\\'").replace('"', '\\"')
    if escaped[:1] in ("@", "?"):
        escaped = "\\" + escaped
    return escaped


def _scaled_int(value: object, name: str, scale: int) -> int:
    """``value * scale`` as an exact integer (no float rounding)."""
    # JSON decimals are parsed as Decimal; a float here is NaN or Infinity
    if isinstance(value, bool) or not isinstance(value, int | Decimal):
        raise ValueError(f"{name} must be a number")  # noqa: TRY004
    scaled = Fraction(value) * scale
    if scaled.denominator != 1:
        raise ValueError(f"{name} must be a whole multiple of 1/{scale}")
    return int(scaled)


def _commission_ppm(config: dict) -> int:
    ppm = _scaled_int(config["commission_rate"], "config key commission_rate", 1_000_000)
    if not 0 <= ppm < 1_000_000:
        raise ValueError("config key commission_rate must be at least 0 and below 1")
    return ppm


def _basis_points(value: object, name: str, most: int) -> int:
    """A share above 0 and at most ``most``, in basis points."""
    bp = _scaled_int(value, name, 10_000)
    if not 0 < bp <= most * 10_000:
        raise ValueError(f"{name} must be above 0 and at most {most}")
    return bp


def _concentration_bp(config: dict) -> int:
    return _basis_points(
        config["concentration_warn_share"], "config key concentration_warn_share", 1
    )


def _target_bp(value: object, name: str) -> int:
    return _basis_points(value, name, 10)


def _share_bp(value: object, name: str) -> int:
    return _basis_points(value, name, 1)


def _days(value: object, name: str) -> int:
    if isinstance(value, bool) or not isinstance(value, int) or not 1 <= value <= 365:
        raise ValueError(f"{name} must be a whole number from 1 to 365")
    return value


# Condition type in config/levels.json -> class in app/lib/domain/level_condition.dart
# and its fields: JSON key -> (Dart name, check that returns the integer to write).
CONDITION_TYPES: dict[str, tuple[str, dict[str, tuple[str, Callable[[object, str], int]]]]] = {
    "portfolio_hold": (
        "PortfolioHold",
        {
            "target_return": ("targetBp", _target_bp),
            "hold_days": ("holdDays", _days),
            "max_stock_share": ("maxStockBp", _share_bp),
        },
    ),
    "lessons_done": ("LessonsDone", {}),
}


def _privacy_controller(config: dict) -> str:
    """The name of the data controller, or "" while it is not given."""
    value = config["privacy_controller"]
    if value != "" and not (
        isinstance(value, str) and value.strip() == value and value.isprintable()
        and "[" not in value
    ):
        raise ValueError("config key privacy_controller must be a name on one line or empty")
    return value


def _privacy_contact(config: dict) -> str:
    """An e-mail address, or "" while none is chosen."""
    value = config["privacy_contact"]
    if value != "" and not (isinstance(value, str) and _EMAIL_RE.fullmatch(value)):
        raise ValueError("config key privacy_contact must be an e-mail address or empty")
    return value


def _privacy_date(config: dict) -> date | None:
    """The day from which the privacy text applies; None while it is empty."""
    value = config["privacy_date"]
    if value == "":
        return None
    try:
        day = date.fromisoformat(value)
    except (TypeError, ValueError):
        day = None
    if day is None or day.isoformat() != value:
        raise ValueError("config key privacy_date must be a day like 2027-01-04 or empty")
    return day


def _no_duplicate_keys(pairs: list[tuple[str, object]]) -> dict:
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"key {key} is given twice")
        result[key] = value
    return result


def _read_levels(path: Path) -> object:
    try:
        text = path.read_text(encoding="utf-8")
    except OSError as exc:
        raise ValueError(f"cannot be read: {exc}") from exc
    try:
        return json.loads(text, parse_float=Decimal, object_pairs_hook=_no_duplicate_keys)
    except json.JSONDecodeError as exc:
        raise ValueError(f"not valid JSON: {exc}") from exc


def _checked_object(value: object, keys: set[str], prefix: str = "") -> dict:
    """``value`` if it is a JSON object with exactly these keys."""
    if not isinstance(value, dict):
        raise ValueError(f"{prefix}must be a JSON object")  # noqa: TRY004
    parts = []
    if unknown := sorted(value.keys() - keys):
        parts.append(f"unknown key(s): {', '.join(unknown)}")
    if missing := sorted(keys - value.keys()):
        parts.append(f"missing key(s): {', '.join(missing)}")
    if parts:
        raise ValueError(prefix + "; ".join(parts))
    return value


def _checked_list(value: object, name: str) -> list:
    if not isinstance(value, list) or not value:
        raise ValueError(f"{name} must be a non-empty list")
    return value


def _render_condition(condition: object, where: str, seen: set[str]) -> str:
    """The Dart constructor call of one condition; adds its type to ``seen``."""
    if not isinstance(condition, dict):
        raise ValueError(f"{where}a condition must be a JSON object")  # noqa: TRY004
    kind = condition.get("type")
    if not isinstance(kind, str):
        raise ValueError(f"{where}a condition has no type")  # noqa: TRY004
    if kind not in CONDITION_TYPES:
        raise ValueError(f"{where}unknown condition type {json.dumps(kind)}")
    if kind in seen:
        raise ValueError(f"{where}condition {kind} is given twice")
    seen.add(kind)
    dart_class, fields = CONDITION_TYPES[kind]
    where = f"{where}{kind}: "
    _checked_object(condition, {"type", *fields}, where)
    args = [
        f"{dart_name}: {check(condition[key], where + key)}"
        for key, (dart_name, check) in fields.items()
    ]
    return f"{dart_class}({', '.join(args)})"


def _render_levels(config: object) -> str:
    out = [
        f"// GENERATED by scripts/sync_config.py from {LEVELS_REL}. Do not edit.\n",
        "\n",
        "import '../domain/level_condition.dart';\n",
        "\n",
        "const List<LevelRule> levelRules = [\n",
    ]
    levels = _checked_list(_checked_object(config, {"levels"})["levels"], "levels")
    # Level 1 is where everybody starts, so the first rule is for level 2.
    for number, rule in enumerate(levels, start=2):
        where = f"level {number}: "
        _checked_object(rule, {"level", "conditions"}, where)
        level = rule["level"]
        if type(level) is not int or level != number:
            shown = json.dumps(level) if isinstance(level, str) else level
            raise ValueError(f"expected level {number}, found {shown}")
        seen: set[str] = set()
        conditions = [
            _render_condition(c, where, seen)
            for c in _checked_list(rule["conditions"], f"{where}conditions")
        ]
        out.append(f"  LevelRule(\n    level: {number},\n    conditions: [\n")
        out.extend(f"      {c},\n" for c in conditions)
        out.append("    ],\n  ),\n")
    out.append("];\n")
    return "".join(out)


def _render_dart(config: dict) -> str:
    day = _privacy_date(config)
    return (
        "// GENERATED by scripts/sync_config.py from config/game.json. Do not edit.\n"
        "\n"
        "abstract final class GameConfig {\n"
        f"  static const String gameName = {_dart_str(config['game_name'])};\n"
        f"  static const String currency = {_dart_str(config['currency'])};\n"
        "  /// Starting cash in whole TL (as written in config/game.json).\n"
        f"  static const int startingCash = {int(config['starting_cash'])};\n"
        "  /// Starting cash in kuru\u015f (1 TL = 100 kuru\u015f); the unit the app's money formatting expects.\n"
        f"  static const int startingCashKurus = {int(config['starting_cash']) * 100};\n"
        "  /// Commission in parts per million of the trade amount.\n"
        f"  static const int commissionPpm = {_commission_ppm(config)};\n"
        f"  static const int tickSeconds = {int(config['tick_seconds'])};\n"
        f"  static const int windowHours = {int(config['window_hours'])};\n"
        f"  static const double signalAccuracy = {float(config['signal_accuracy'])!r};\n"
        "  /// Portfolio share, in basis points, that triggers a concentration warning.\n"
        f"  static const int concentrationWarnBp = {_concentration_bp(config)};\n"
        f"  static const int marketDayStartUtcHour = {int(config['market_day_start_utc_hour'])};\n"
        f"  static const String dataBaseUrl = {_dart_str(config['data_base_url'])};\n"
        f"  static const String dataPublicKey = {_dart_str(config['data_public_key'])};\n"
        "  /// Name of the data controller in the privacy text; empty until it is given.\n"
        f"  static const String privacyController = {_dart_str(_privacy_controller(config))};\n"
        "  /// E-mail address for questions about privacy; empty until it is chosen.\n"
        f"  static const String privacyContact = {_dart_str(_privacy_contact(config))};\n"
        "  /// First day of the privacy text, `2027-01-04`; empty until it is published.\n"
        f"  static const String privacyDate = {_dart_str(day.isoformat() if day else '')};\n"
        "}\n"
    )


def _render_strings(config: dict) -> str:
    return (
        '<?xml version="1.0" encoding="utf-8"?>\n'
        "<resources>\n"
        f'    <string name="app_name">{_android_str(config["game_name"])}</string>\n'
        "</resources>\n"
    )


def _read_raw(path: Path) -> str:
    with path.open(encoding="utf-8", newline="") as f:
        return f.read()


def _render_plist(config: dict, plist_path: Path) -> str:
    text = _read_raw(plist_path)
    name = _xml_text(config["game_name"])
    new, count = _PLIST_RE.subn(lambda m: m.group(1) + name + m.group(3), text, count=1)
    if count != 1:
        raise ValueError(f"CFBundleDisplayName not found in {plist_path}")
    return new


def _render_page(config: dict, page_path: Path) -> str:
    """The privacy page with the values from the config in their places."""
    day = _privacy_date(config)
    values = {
        "game_name": config["game_name"],
        "privacy_controller": _privacy_controller(config) or PLACEHOLDER,
        "privacy_contact": _privacy_contact(config) or PLACEHOLDER,
        "privacy_date": f"{day.day} {MONTHS[day.month - 1]} {day.year}" if day else PLACEHOLDER,
    }
    text = _read_raw(page_path)
    for key, value in values.items():
        text, count = re.subn(
            rf'(<span data-config="{key}">)[^<]*(</span>)',
            lambda m, value=value: m.group(1) + _xml_text(value) + m.group(2),
            text,
        )
        if count != 1:
            raise ValueError(f"{page_path} must have one place for {key}, found {count}")
    return text


def render_outputs(config: dict, repo_root: Path) -> dict[Path, str]:
    """Return path -> full expected file content."""
    repo_root = Path(repo_root)
    try:
        levels = _render_levels(_read_levels(repo_root / LEVELS_REL))
    except ValueError as exc:
        raise ValueError(f"{LEVELS_REL}: {exc}") from exc
    return {
        repo_root / DART_REL: _render_dart(config),
        repo_root / STRINGS_REL: _render_strings(config),
        repo_root / PLIST_REL: _render_plist(config, repo_root / PLIST_REL),
        repo_root / LEVELS_DART_REL: levels,
        repo_root / PAGE_REL: _render_page(config, repo_root / PAGE_REL),
    }


def _config_problems(config: object) -> str:
    if not isinstance(config, dict):
        return "config must be a JSON object"
    keys = {k for k in config if not k.startswith("_")}
    unknown = sorted(keys - set(CONFIG_KEYS))
    missing = [k for k in CONFIG_KEYS if k not in keys]
    parts = []
    if unknown:
        parts.append(f"unknown config key(s): {', '.join(unknown)}")
    if missing:
        parts.append(f"missing config key(s): {', '.join(missing)}")
    return "; ".join(parts)


def main(argv: list[str] | None = None, repo_root: Path | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--check", action="store_true", help="write nothing; exit 1 if files are stale"
    )
    args = parser.parse_args(argv)
    root = (
        Path(repo_root)
        if repo_root is not None
        else Path(__file__).resolve().parents[1]
    )
    config = json.loads(
        (root / "config" / "game.json").read_text(encoding="utf-8"), parse_float=Decimal
    )
    problems = _config_problems(config)
    if problems:
        print(f"error: {problems}", file=sys.stderr)
        return 2
    try:
        outputs = render_outputs(config, root)
    except ValueError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2

    stale = [
        p for p, content in outputs.items() if not p.exists() or _read_raw(p) != content
    ]
    if args.check:
        for p in stale:
            print(f"stale: {p}")
        return 1 if stale else 0

    for p in stale:
        p.parent.mkdir(parents=True, exist_ok=True)
        with p.open("w", encoding="utf-8", newline="") as f:
            f.write(outputs[p])
        print(f"wrote: {p}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
