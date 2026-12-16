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
    return subprocess.run(argv, input=input, text=True, check=False).returncode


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


def main(argv=None, runner=None, root: Path | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", default=DEFAULT_REPO)
    parser.add_argument("--force", action="store_true",
                        help="replace an existing real public key (see runbook / #63)")
    parser.add_argument("--dry-run", action="store_true",
                        help="generate and validate only; print just the public key")
    args = parser.parse_args(argv)
    runner = runner or default_runner
    root = Path(root) if root is not None else Path(__file__).resolve().parents[1]
    config_path = root / "config" / "game.json"

    import json

    current = json.loads(config_path.read_text(encoding="utf-8")).get("data_public_key", "")
    if _is_real_key(current) and not args.force:
        print(
            "hata: config/game.json icinde zaten gercek bir data_public_key var. "
            "Anahtar degistirmek uygulama surumu gerektirir; docs/runbook.md bolum 8 ve "
            "#63'e bak, bilincli isen --force ver.",
            file=sys.stderr,
        )
        return 2

    values = generate()
    if args.dry_run:
        print(f"dry-run: degerler uretildi ve dogrulandi. Acik anahtar: {values['PUBLIC_KEY']}")
        return 0

    if runner(["gh", "auth", "status"]) != 0:
        print("hata: gh oturumu yok. Once `gh auth login` calistir.", file=sys.stderr)
        return 2

    done: list[str] = []
    for name in NAMES:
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

    _write_public_key(config_path, values["PUBLIC_KEY"])
    sync_config.main([], repo_root=root)

    print("=" * 60)
    print("BU DEGERLERI SIMDI PAROLA YONETICINE KAYDET; bir daha gosterilmeyecek.")
    print("STATE_KEY ya da MARKET_SEED kaybolursa piyasa surdurulemez.")
    print("=" * 60)
    for name in NAMES:
        print(f"{name}={values[name]}")
    print(f"\nAcik anahtar (gizli degil, config'e yazildi): {values['PUBLIC_KEY']}")
    print("\nSonraki adimlar:")
    print("1. config/game.json ve app/lib/config/game_config.g.dart dosyalarini commit'le (PR ile main'e).")
    print("2. Pages kaynagini 'GitHub Actions' yap, sonra genesis workflow'unu tetikle.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
