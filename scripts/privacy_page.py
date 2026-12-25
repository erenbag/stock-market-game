"""Publish web/gizlilik.html next to the signed market files, or check that it is finished.

    python scripts/privacy_page.py --copy-to site   (publish and genesis workflows)
    python scripts/privacy_page.py --release        (before an upload to Google Play)

A page that still holds a placeholder ([[...]]) is not published: --copy-to says so
and exits 0, --release exits 1. Exit 1 also when the page is missing or broken or
cannot be copied; the site folder is then as it was. Uses only the standard library.
"""

import argparse
import os
import sys
from pathlib import Path

PAGE = Path(__file__).resolve().parents[1] / "web" / "gizlilik.html"
PLACEHOLDER = "[["


class Unfinished(Exception):
    """The page is whole, but a line in it is not filled in yet."""


def read_page(page: Path) -> bytes:
    """The bytes of a page that may be published."""
    data = page.read_bytes()
    text = data.decode("utf-8")
    if not text.rstrip().endswith("</html>"):
        raise ValueError("the page is cut off: </html> is missing")
    if PLACEHOLDER in text:
        raise Unfinished(
            "a placeholder is left; set privacy_controller, privacy_contact and "
            "privacy_date in config/game.json"
        )
    return data


def copy_page(data: bytes, site: Path) -> None:
    """Add the page to ``site`` in one step: it is there whole, or not at all."""
    if not site.is_dir():
        raise FileNotFoundError(f"no such folder: {site}")
    staged = site.with_name(f".{site.name}-{PAGE.name}")
    try:
        staged.write_bytes(data)
        # GitHub Pages refuses the whole deployment if a file is not readable by all
        staged.chmod(0o644)
        os.replace(staged, site / PAGE.name)
    finally:
        staged.unlink(missing_ok=True)


def main(argv: list[str] | None = None, page: Path = PAGE) -> int:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--copy-to", type=Path, metavar="SITE")
    action.add_argument("--release", action="store_true")
    args = parser.parse_args(argv)
    try:
        data = read_page(page)
        if args.copy_to:
            copy_page(data, args.copy_to)
    except (OSError, ValueError, Unfinished) as exc:
        if args.release:
            print(f"error: {page.name}: {exc}", file=sys.stderr)
            return 1
        unfinished = isinstance(exc, Unfinished)
        level = "notice" if unfinished else "warning"
        print(f"::{level} title=Privacy page not published::{exc}")
        return 0 if unfinished else 1
    print("privacy page: finished" if args.release else "privacy page: copied")
    return 0


if __name__ == "__main__":
    sys.exit(main())
