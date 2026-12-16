"""Generate the production secrets and upload them to GitHub environment secrets.

Run by the maintainer in their own terminal (see docs/runbook.md section 6):
    engine/.venv/Scripts/python scripts/new_secrets.py

Secret values go to `gh secret set` on stdin only (never argv, child env or a
file). The public signing key is written to config/game.json only after all
three secrets were stored.
"""

from __future__ import annotations

import argparse
import base64
import json
import os
import re
import secrets
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "engine"))

import sync_config
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
from market_engine import signing
from market_engine.errors import UsageError

DEFAULT_REPO = "erenbag/stock-market-game"
ENVIRONMENT = "github-pages"
NAMES = ("MARKET_SEED", "STATE_KEY", "SIGNING_KEY")
_KEY_RE = re.compile(r'("data_public_key"\s*:\s*")([^"]*)(")')


def default_runner(argv: list[str], input: str | None = None) -> int:
    """Run a command; `input` goes to its stdin. The child env is inherited as-is."""
    return subprocess.run(
        argv, input=input, text=True, check=False, stdout=subprocess.DEVNULL
    ).returncode


def generate() -> dict[str, str]:
    private = Ed25519PrivateKey.generate()
    seed = private.private_bytes(
        serialization.Encoding.Raw,
        serialization.PrivateFormat.Raw,
        serialization.NoEncryption(),
    )
    values = {
        "MARKET_SEED": secrets.token_bytes(32).hex(),
        "STATE_KEY": base64.b64encode(secrets.token_bytes(32)).decode("ascii"),
        "SIGNING_KEY": base64.b64encode(seed).decode("ascii"),
    }
    values["PUBLIC_KEY"] = signing.public_key_text(signing.key_from_text(values["SIGNING_KEY"]))
    signing.parse_public_key(values["PUBLIC_KEY"])
    return values


def _is_real_key(text: str) -> bool:
    try:
        signing.parse_public_key(text)
    except UsageError:
        return False
    return True


def _write_public_key(config_path: Path, public: str) -> None:
    with config_path.open(encoding="utf-8", newline="") as f:
        raw = f.read()
    new, count = _KEY_RE.subn(lambda m: m.group(1) + public + m.group(3), raw, count=1)
    if count != 1:
        raise ValueError("data_public_key not found in config")
    fd, tmp = tempfile.mkstemp(dir=config_path.parent, suffix=".tmp")
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="") as f:
            f.write(new)
        os.replace(tmp, config_path)
    except BaseException:
        Path(tmp).unlink(missing_ok=True)
        raise


def _print_values(values: dict[str, str], names: tuple[str, ...]) -> None:
    print("=" * 60)
    print("BU DEGERLERI SIMDI PAROLA YONETICINE KAYDET; bir daha gosterilmeyecek.")
    if "STATE_KEY" in names:
        print("STATE_KEY ya da MARKET_SEED kaybolursa piyasa surdurulemez.")
    print("=" * 60)
    for name in names:
        print(f"{name}={values[name]}")
    print(f"\nAcik anahtar (gizli degil): {values['PUBLIC_KEY']}")


def _update_config(root: Path, config_path: Path, public: str) -> str | None:
    """Write the public key and sync the app. Return the failed step, or None."""
    step = "config yazma"
    try:
        _write_public_key(config_path, public)
        step = "config dogrulama"
        if json.loads(config_path.read_text(encoding="utf-8")).get("data_public_key") != public:
            return step
        step = "sync_config"
        if sync_config.main([], repo_root=root) != 0:
            return step
    except Exception as exc:  # noqa: BLE001 - never echo exception text (may hold secrets)
        print(f"hata turu: {type(exc).__name__}", file=sys.stderr)
        return step
    return None


def main(argv=None, runner=None, root: Path | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", default=DEFAULT_REPO)
    parser.add_argument("--signing-only", action="store_true",
                        help="rotate only SIGNING_KEY (safe over a real key)")
    parser.add_argument("--force", action="store_true",
                        help="with --reset-market: regenerate everything over a real key")
    parser.add_argument("--reset-market", action="store_true",
                        help="also replace MARKET_SEED and STATE_KEY (resets the live market)")
    parser.add_argument("--dry-run", action="store_true",
                        help="generate and validate only; print just the public key")
    args = parser.parse_args(argv)
    runner = runner or default_runner
    root = Path(root) if root is not None else Path(__file__).resolve().parents[1]
    config_path = root / "config" / "game.json"

    if args.signing_only and (args.reset_market or args.force):
        print("hata: --signing-only, --force/--reset-market ile birlikte kullanilmaz.",
              file=sys.stderr)
        return 2

    if args.dry_run:
        values = generate()
        print(f"dry-run: degerler uretildi ve dogrulandi. Acik anahtar: {values['PUBLIC_KEY']}")
        return 0

    current = json.loads(config_path.read_text(encoding="utf-8")).get("data_public_key", "")
    if _is_real_key(current) and not args.signing_only and not (args.force and args.reset_market):
        if args.force:
            msg = (
                "hata: --force tek basina yetmez; MARKET_SEED/STATE_KEY degisirse canli "
                "piyasa sifirlanir (docs/runbook.md). Gercekten istiyorsan "
                "--force --reset-market ver."
            )
        else:
            msg = "hata: config/game.json icinde zaten gercek bir data_public_key var."
        print(
            f"{msg}\nSadece imza anahtarini degistirmek icin --signing-only kullan "
            "(docs/runbook.md bolum 8, #63; yeni uygulama surumu gerekir).",
            file=sys.stderr,
        )
        return 2

    if runner(["gh", "api", "user"]) != 0:
        print("hata: gh oturumu yok. Once `gh auth login` calistir.", file=sys.stderr)
        return 2
    if runner(["gh", "api", f"repos/{args.repo}/environments/{ENVIRONMENT}"]) != 0:
        print(
            f"hata: '{ENVIRONMENT}' ortami yok ya da erisilemiyor (ortam yok). "
            "Pages kaynagini GitHub Actions yap (ortam main-only dal kuraliyla olusur), "
            "sonra yeniden calistir.",
            file=sys.stderr,
        )
        return 2

    values = generate()
    names = ("SIGNING_KEY",) if args.signing_only else NAMES
    done: list[str] = []
    for name in names:
        cmd = ["gh", "secret", "set", name, "--env", ENVIRONMENT, "--repo", args.repo]
        if runner(cmd, input=values[name]) != 0:
            print(
                f"hata: {name} yuklenemedi. Yuklenenler: {', '.join(done) or 'yok'}. "
                "config/game.json degismedi. Sorunu giderip yeniden calistir "
                "(yuklenenlerin uzerine yazilir).",
                file=sys.stderr,
            )
            return 3
        done.append(name)

    failed = None
    try:
        failed = _update_config(root, config_path, values["PUBLIC_KEY"])
    finally:
        _print_values(values, names)

    if failed:
        updated = failed == "sync_config"
        print(
            f"\nHATA: '{failed}' adimi basarisiz. Secret'lar GitHub'a YUKLENDI (yukaridaki "
            f"degerleri kaydet). config/game.json "
            f"{'GUNCELLENDI' if updated else 'guncellenmedi veya dogrulanamadi'}.\n"
            "Kurtarma: config/game.json > data_public_key alanina yukaridaki acik anahtari "
            "yaz, sonra: engine/.venv/Scripts/python scripts/sync_config.py",
            file=sys.stderr,
        )
        return 3

    print("\nSonraki adimlar:")
    if args.signing_only:
        print(
            "UYARI: publish simdi basarisiz olur; yeni acik anahtarli config PR'i merge "
            "edilene VE gecici `fetch --public-key <eski anahtar>` cozumu devrede olana "
            "kadar kirmizi kalir. Ayrinti: docs/runbook.md bolum 8."
        )
        print("1. config/game.json ve app/lib/config/game_config.g.dart icin PR ac.")
    else:
        print("1. config/game.json ve app/lib/config/game_config.g.dart dosyalarini commit'le.")
        print("2. PR ac ve main'e merge et.")
        print("3. Merge sonrasi genesis workflow'unu tetikle (docs/runbook.md bolum 3 ve 7).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
