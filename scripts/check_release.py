"""Inspect a release bundle before it is uploaded to Google Play.

    engine/.venv/Scripts/python scripts/check_release.py app/build/app/outputs/bundle/release/app-release.aab

Checks the signature, permissions, debuggable, API levels, version, 16 KB page
alignment and leaked secrets. Exit codes: 0 fine, 1 do not upload (each reason is
listed), 2 the check could not be done. Needs only the standard library, plus
`jarsigner` and `keytool` of a JDK for the signature (Android Studio brings one).
"""

import argparse
import base64
import os
import re
import shutil
import struct
import subprocess
import sys
import zipfile
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

MANIFEST = "base/manifest/AndroidManifest.xml"
CONFIG = "BundleConfig.pb"
PERMISSIONS = {
    "android.permission.INTERNET",
    # androidx.core adds it to every app; only the app itself can hold it
    "io.github.erenbag.stockgame.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION",
}
AD_ID = "com.google.android.gms.permission.AD_ID"
TARGET_SDK = "36"
MIN_SDK = "24"
PAGE = 16 * 1024
SECRETS = ("sb_secret_", "service_role", "MARKET_SEED", "PRIVATE KEY")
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


def module_problems(bundle):
    for name in bundle.namelist():
        if name.endswith("/manifest/AndroidManifest.xml") and name != MANIFEST:
            yield (
                f"beklenmeyen modul: {name}. Yalniz `base` denetlenir; "
                "modul gercekten gerekliyse once bu betigi genislet."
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
    """Return the version as Flutter writes it into the bundle: name+code."""
    try:
        found = re.search(
            r"""^version:\s*(["']?)([^\s"'#+]+)(?:\+([^\s"'#]+))?\1\s*(?:#.*)?$""",
            path.read_text(encoding="utf-8"), re.MULTILINE,
        )
    except OSError:
        found = None
    if not found:
        raise CheckError(f"{path} icinde `version: 1.2.3+4` bicimli bir satir okunamadi.")
    digits = re.sub(r"\D", "", found[3] or "")
    return f"{found[2]}+{max(int(digits or 1), 1)}"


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


def packing_problems(bundle):
    """Check the alignment that Play gives to the libraries inside the APKs."""
    try:
        config = fields(bundle.read(CONFIG))
        optimizations = [v for number, v in config if number == 2]
        libraries = [v for o in optimizations for number, v in fields(o) if number == 2]
        settings = dict(pair for library in libraries for pair in fields(library))
    except (KeyError, IndexError, ValueError, TypeError):
        raise CheckError(f"{CONFIG} yok ya da okunamadi. Paketi yeniden derle.") from None
    # UncompressNativeLibraries: 1 enabled, 2 alignment (0 not set, 1 4 KB, 2 16 KB, 3 64 KB)
    # Without the message bundletool stores the libraries uncompressed at 4 KB
    if not libraries or (settings.get(1) and settings.get(2, 0) < 2):
        yield (
            f"{CONFIG}: .so dosyalari APK icinde 16 KB'ye hizalanmayacak. "
            "Android Gradle Plugin'i guncelle (8.5.1 ya da yenisi)."
        )


# --- secrets ----------------------------------------------------------------


def written_forms(secret):
    """The ways a text can stand in a file: plain, inside base64, and both as UTF-16."""
    text = secret.encode()
    forms = [text]
    # A legacy Supabase key is a JWT: base64 of {"role":"service_role",...}. The text gives
    # other letters at each of the 3 positions; the outer ones also depend on its neighbours.
    for before in range(3):
        encoded = base64.urlsafe_b64encode(b"\0" * before + text)
        first = -(-before * 8 // 6)
        last = (before + len(text)) * 8 // 6
        forms.append(encoded[first:last])
    # Dart stores a text with a letter such as U+015F in two bytes per letter
    return forms + [form.decode().encode("utf-16-le") for form in forms]


def unpacked(data):
    """Return the text of a gzip file such as Flutter's NOTICES.Z, other data as it is."""
    if data.startswith(b"\x1f\x8b"):
        try:
            return zlib.decompress(data, wbits=31)
        except zlib.error:
            pass
    return data


def secret_problems(bundle):
    forms = {secret: written_forms(secret) for secret in SECRETS}
    for name in bundle.namelist():
        data = unpacked(bundle.read(name))
        for secret in SECRETS:
            if secret == "PRIVATE KEY" and ENGINE.fullmatch(name):
                continue
            if any(form in data for form in forms[secret]):
                yield (
                    f"gizli bilgi izi: {name} icinde `{secret}` geciyor. "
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
    # "will expire within six months" is only a warning
    if re.search(r"signer certificate (has expired|is not yet valid)", verified.stdout):
        problems.append(
            "imza sertifikasinin suresi gecmis ya da henuz baslamamis. Bilgisayarin saati "
            "dogruysa yeni bir yukleme anahtari gerekir (Play Console'dan sifirlama istenir)."
        )
    printed = run_tool("keytool", "-printcert", "-jarfile", str(path)).stdout
    signers = []
    for block in re.split(r"^Signer #\d+:", printed, flags=re.MULTILINE)[1:]:
        # the first certificate of a signer is its own, the others belong to its issuers
        owner = re.search(r"^Owner: (.+)$", block, re.MULTILINE)
        fingerprint = re.search(r"^\s*SHA256: (\S+)$", block, re.MULTILINE)
        if owner and fingerprint:
            signers.append((owner[1], fingerprint[1]))
    if len(signers) > 1:
        listed = "; ".join(f"{owner} ({fingerprint})" for owner, fingerprint in signers)
        problems.append(
            f"paketi {len(signers)} anahtar imzalamis: {listed}. "
            "Paketi yalniz yukleme anahtariyla yeniden derle."
        )
    if any("CN=Android Debug" in owner for owner, _ in signers):
        problems.append(
            "paket hata ayiklama anahtariyla imzali (Android Debug). STOCKGAME_KEY_PROPERTIES'i "
            "ayarla ve debugSigning vermeden yeniden derle."
        )
    if not problems and not signers:
        raise CheckError("imza sertifikasi okunamadi (keytool -printcert -jarfile).")
    return problems, *(signers[0] if signers else (None, None))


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
                    *module_problems(bundle),
                    *library_problems(bundle),
                    *packing_problems(bundle),
                    *secret_problems(bundle),
                ]
        # RuntimeError: an encrypted entry or an unknown compression method
        except (zipfile.BadZipFile, zlib.error, EOFError, OSError, RuntimeError):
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
