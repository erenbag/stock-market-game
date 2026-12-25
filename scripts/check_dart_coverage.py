"""Check the line coverage of the app's money code.

Run `flutter test --coverage` in app/ first. Exit codes: 0 fine, 1 a directory is
below its threshold, 2 the report is missing, damaged or incomplete.
"""

import argparse
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

# Percent of lines, about 2 points below what was measured (2026-12-23: 98.97 and
# 97.93). Only raise them. Each directory counts alone, so one cannot hide the other.
THRESHOLDS = {"lib/domain/": 96, "lib/data/ledger/": 95}

# Suffixes; drift_dev writes the migration steps without ".g".
GENERATED = (".g.dart", "/ledger_steps.dart")


class ReportError(Exception):
    pass


def parse_lcov(text, app):
    """Return {path relative to app, with forward slashes: {line: hits}}."""
    app_prefix = app.resolve().as_posix() + "/"
    files = {}
    lines = None
    for number, entry in enumerate(text.splitlines(), 1):
        key, _, value = entry.partition(":")
        if key == "SF":
            path = value.replace("\\", "/").removeprefix(app_prefix)
            lines = files.setdefault(path, {})
        elif key == "DA":
            try:
                line, hits = (int(part) for part in value.split(",")[:2])
                lines[line] = lines.get(line, 0) + hits
            except (ValueError, AttributeError):
                raise ReportError(f"not a coverage report: line {number}: {entry}") from None
    return files


def covered(files, app, prefix):
    """Return (hit, total) lines below a directory, generated files left out."""
    counted = {
        path: lines
        for path, lines in files.items()
        if path.startswith(prefix) and not path.endswith(GENERATED)
    }
    total = sum(len(lines) for lines in counted.values())
    if total == 0:
        raise ReportError(f"no coverage data for {prefix}")
    # The report leaves out a file that no test loads.
    sources = {path.relative_to(app).as_posix() for path in (app / prefix).rglob("*.dart")}
    unloaded = sorted(s for s in sources - counted.keys() if not s.endswith(GENERATED))
    if unloaded:
        raise ReportError(f"no test loads these files, or they have no executable lines: {', '.join(unloaded)}")
    return sum(hits > 0 for lines in counted.values() for hits in lines.values()), total


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--app", type=Path, default=ROOT / "app", help="the Flutter project")
    app = parser.parse_args(argv).app
    report = app / "coverage" / "lcov.info"
    failed = False
    try:
        if not report.is_file():
            raise ReportError(f"{report} is missing; run `flutter test --coverage` in app/")
        files = parse_lcov(report.read_text(encoding="utf-8"), app)
        for prefix, threshold in THRESHOLDS.items():
            hit, total = covered(files, app, prefix)
            print(f"{prefix}: {100 * hit / total:.2f}% ({hit}/{total} lines), at least {threshold}%")
            if 100 * hit < threshold * total:
                print(f"{prefix} is below its threshold", file=sys.stderr)
                failed = True
    except ReportError as error:
        print(f"error: {error}", file=sys.stderr)
        return 2
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
