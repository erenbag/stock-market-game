"""Inspect a release bundle before it is uploaded to Google Play.

    engine/.venv/Scripts/python scripts/check_release.py app/build/app/outputs/bundle/release/app-release.aab

Checks the signature, permissions, debuggable, API levels, version, 16 KB page
alignment and leaked secrets. Exit codes: 0 fine, 1 do not upload (each reason is
listed), 2 the check could not be done. Needs only the standard library, plus
`jarsigner` and `keytool` of a JDK for the signature (Android Studio brings one).
"""

import argparse
import os
import re
import shutil
import struct
import subprocess
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

MANIFEST = "base/manifest/AndroidManifest.xml"
PERMISSIONS = {
    "android.permission.INTERNET",
    # androidx.core adds it to every app; only the app itself can hold it
    "io.github.erenbag.stockgame.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION",
}
AD_ID = "com.google.android.gms.permission.AD_ID"
TARGET_SDK = "36"
MIN_SDK = "24"
PAGE = 16 * 1024
SECRETS = (b"sb_secret_", b"service_role", b"MARKET_SEED", b"PRIVATE KEY")
# The TLS code inside the Flutter engine contains the PEM labels, not a key.
ENGINE = re.compile(r".*/libflutter\.so(\.sym)?")

# jarsigner -verify -strict: exit code bits
JAR_FAILED = 1
JAR_UNSIGNED_ENTRIES = 16


class CheckError(Exception):
    """The check could not be done."""


# --- manifest (a protobuf XmlNode, see Resources.proto of aapt2) ------------


def fields(data):
    """Return the fields of a protobuf message as [(number, int or bytes)]."""
    found = []
    pos = 0

    def varint():
        nonlocal pos
        number = shift = 0
        while True:
            byte = data[pos]
            pos += 1
            number |= (byte & 127) << shift
            shift += 7
            if byte < 128:
                return number

    while pos < len(data):
        key = varint()
        kind = key & 7
        if kind == 0:
            value = varint()
        elif kind in (1, 2, 5):
            size = {1: 8, 5: 4}.get(kind) or varint()
            value = data[pos : pos + size]
            pos += size
            if pos > len(data):
                raise ValueError("cut off")
        else:
            raise ValueError(f"unknown wire type {kind}")
        found.append((key >> 3, value))
    return found


def elements(node):
    """Yield (tag, {attribute: text}) of an XmlNode and everything below it."""
    for number, element in fields(node):
        if number != 1:  # text
            continue
        tag, attributes, children = "", {}, []
        for number, value in fields(element):
            if number == 3:
                tag = value.decode()
            elif number == 4:
                parts = dict(fields(value))
                attributes[parts[2].decode()] = parts.get(3, b"").decode()
            elif number == 5:
                children.append(value)
        yield tag, attributes
        for child in children:
            yield from elements(child)


def read_manifest(bundle):
    try:
        found = list(elements(bundle.read(MANIFEST)))
        if found and found[0][0] == "manifest":
            return found
    except (KeyError, IndexError, ValueError, AttributeError, TypeError):
        pass
    raise CheckError(
        f"{MANIFEST} yok ya da okunamadi. Dosya bir .aab mi? "
        "`flutter build appbundle --release` ile derle."
    )


def manifest_problems(manifest, version):
    def values(tag, name):
        return [attributes[name] for t, attributes in manifest if t == tag and name in attributes]

    permissions = values("uses-permission", "name") + values("uses-permission-sdk-23", "name")
    for permission in sorted(set(permissions) - PERMISSIONS):
        if permission == AD_ID:
            yield f"reklam kimligi izni var: {permission}. Bu izni ekleyen paketi bul ve kaldir."
        else:
            yield (
                f"beklenmeyen izin: {permission}. Ekleyen paketi kaldir; "
                "izin gercekten gerekliyse once docs/guvenlik.md'ye ve bu betige ekle."
            )

    if any(value != "false" for value in values("application", "debuggable")):
        yield "android:debuggable acik. Paketi `--release` ile yeniden derle."

    for name, expected in (("targetSdkVersion", TARGET_SDK), ("minSdkVersion", MIN_SDK)):
        actual = ", ".join(values("uses-sdk", name)) or "yok"
        if actual != expected:
            yield (
                f"{name} {actual}, beklenen {expected}. "
                "app/android/app/build.gradle.kts dosyasina ve Flutter surumune bak."
            )

    root = manifest[0][1]
    actual = f"{root.get('versionName')}+{root.get('versionCode')}"
    if actual != version:
        yield f"paketin surumu {actual}, pubspec.yaml {version}. Paketi yeniden derle."


def pubspec_version(path):
    try:
        found = re.search(r"^version:\s*(\S+)", path.read_text(encoding="utf-8"), re.MULTILINE)
    except OSError:
        found = None
    if not found:
        raise CheckError(f"{path} icinde `version:` satiri okunamadi.")
    return found.group(1)


# --- native libraries -------------------------------------------------------


def load_alignments(data):
    """Return p_align of each PT_LOAD header of a 64-bit little-endian ELF file."""
    if data[:6] != b"\x7fELF\x02\x01":
        raise ValueError("not a 64-bit ELF file")
    (offset,) = struct.unpack_from("<Q", data, 32)
    size, count = struct.unpack_from("<HH", data, 54)
    headers = [offset + i * size for i in range(count)]
    return [
        struct.unpack_from("<Q", data, header + 48)[0]
        for header in headers
        if struct.unpack_from("<I", data, header)[0] == 1
    ]


def library_problems(bundle):
    libraries = [
        name
        for name in bundle.namelist()
        if re.fullmatch(r"[^/]+/lib/(arm64-v8a|x86_64)/.+\.so", name)
    ]
    if not any("/arm64-v8a/" in name for name in libraries):
        yield "arm64-v8a icin .so dosyasi yok; Play 64 bit ister. `--target-platform` verme."
    for name in libraries:
        try:
            alignments = load_alignments(bundle.read(name))
        except (ValueError, struct.error):
            alignments = []
        if not alignments:
            yield f"{name} okunamadi (64 bit ELF degil ya da bozuk). Paketi yeniden derle."
        elif min(alignments) < PAGE:
            yield (
                f"{name} 16 KB sayfaya hizali degil (en kucuk hiza {min(alignments)} bayt). "
                "Bu dosyayi getiren paketi guncelle."
            )


# --- secrets ----------------------------------------------------------------


def secret_problems(bundle):
    for name in bundle.namelist():
        data = bundle.read(name)
        for secret in SECRETS:
            if secret == b"PRIVATE KEY" and ENGINE.fullmatch(name):
                continue
            if secret in data:
                yield (
                    f"gizli bilgi izi: {name} icinde `{secret.decode()}` geciyor. "
                    "Kaynagini bul ve sil; gercek bir anahtarsa hemen iptal edip yenile."
                )


# --- signature --------------------------------------------------------------


def find_tool(name):
    """Find a JDK program: JAVA_HOME, then PATH, then the JDK inside Android Studio."""
    folders = [os.environ.get("PATH", "")]
    if home := os.environ.get("JAVA_HOME"):
        folders.insert(0, str(Path(home, "bin")))
    programs = os.environ.get("ProgramFiles", r"C:\Program Files")
    folders.append(str(Path(programs, "Android", "Android Studio", "jbr", "bin")))
    return shutil.which(name, path=os.pathsep.join(folders))


def run_tool(name, *arguments):
    tool = find_tool(name)
    if tool is None:
        raise CheckError(
            f"{name} bulunamadi. Android Studio'yu kur ya da JAVA_HOME'u bir JDK klasorune ayarla."
        )
    # the texts are translated on some computers
    return subprocess.run(
        [tool, "-J-Duser.language=en", *arguments],
        capture_output=True, text=True, errors="replace", check=False,
    )


def check_signature(path):
    """Return (problems, owner, SHA-256 fingerprint) of the certificate."""
    verified = run_tool("jarsigner", "-verify", "-strict", str(path))
    if "jar is unsigned" in verified.stdout:
        problem = (
            "paket imzasiz. STOCKGAME_KEY_PROPERTIES'i ayarlayip yeniden derle "
            "(docs/guvenlik.md > Yukleme anahtari)."
        )
        return [problem], None, None
    problems = []
    if "jar verified" not in verified.stdout or verified.returncode & (
        JAR_FAILED | JAR_UNSIGNED_ENTRIES
    ):
        problems.append(
            "imza paketle uyusmuyor: dosya imzalandiktan sonra degismis. Paketi yeniden derle."
        )
    printed = run_tool("keytool", "-printcert", "-jarfile", str(path)).stdout
    owners = re.findall(r"^Owner: (.+)$", printed, re.MULTILINE)
    fingerprints = re.findall(r"^\s*SHA256: (\S+)$", printed, re.MULTILINE)
    if any("CN=Android Debug" in owner for owner in owners):
        problems.append(
            "paket hata ayiklama anahtariyla imzali (Android Debug). STOCKGAME_KEY_PROPERTIES'i "
            "ayarla ve debugSigning vermeden yeniden derle."
        )
    if not problems and not (owners and fingerprints):
        raise CheckError("imza sertifikasi okunamadi (keytool -printcert -jarfile).")
    return problems, (owners or [None])[0], (fingerprints or [None])[0]


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("bundle", type=Path, help="the .aab file")
    parser.add_argument("--pubspec", type=Path, default=ROOT / "app" / "pubspec.yaml")
    arguments = parser.parse_args(argv)
    path = arguments.bundle
    try:
        if not path.is_file():
            raise CheckError(f"{path} yok. Once `flutter build appbundle --release` calistir.")
        version = pubspec_version(arguments.pubspec)
        try:
            with zipfile.ZipFile(path) as bundle:
                problems = [
                    *manifest_problems(read_manifest(bundle), version),
                    *library_problems(bundle),
                    *secret_problems(bundle),
                ]
        except zipfile.BadZipFile:
            raise CheckError(f"{path} bozuk ya da .aab degil. Paketi yeniden derle.") from None
        signature, owner, fingerprint = check_signature(path)
    except CheckError as error:
        print(f"hata: {error}", file=sys.stderr)
        return 2
    problems = signature + problems
    if problems:
        print(f"YUKLEME: {path.name} icin {len(problems)} sorun var:", file=sys.stderr)
        for problem in problems:
            print(f"- {problem}", file=sys.stderr)
        return 1
    print(f"tamam: {path.name} {version} yuklenebilir.")
    print(f"Imzalayan: {owner}")
    print(f"SHA-256: {fingerprint}")
    print("Bu parmak izi Play Console'daki yukleme sertifikasininkiyle ayni olmali.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
