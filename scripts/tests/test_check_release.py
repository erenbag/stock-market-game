import shutil
import struct
import subprocess
import sys
import zipfile
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import check_release

ANDROID = "http://schemas.android.com/apk/res/android"
MANIFEST = "base/manifest/AndroidManifest.xml"
ARM = "base/lib/arm64-v8a/libsqlite3.so"
KEY_PASSWORD = "only-for-this-test"


# --- a bundle built by hand -------------------------------------------------


def varint(number):
    out = b""
    while number > 127:
        out += bytes([number & 127 | 128])
        number >>= 7
    return out + bytes([number])


def field(number, value):
    """One protobuf field: an int as a varint, text or bytes with a length."""
    if isinstance(value, int):
        return varint(number << 3) + varint(value)
    data = value.encode() if isinstance(value, str) else value
    return varint(number << 3 | 2) + varint(len(data)) + data


def attribute(name, value):
    """android:name="value" as aapt2 writes it (XmlAttribute in Resources.proto)."""
    out = field(1, ANDROID) + field(2, name)
    if isinstance(value, bool):
        return out + field(3, str(value).lower()) + field(6, field(7, field(8, int(value))))
    if isinstance(value, int):
        return out + field(3, str(value)) + field(6, field(7, field(6, value)))
    return out + field(3, value)


def element(name, *attributes, children=()):
    body = field(3, name)
    body += b"".join(field(4, a) for a in attributes)
    body += b"".join(field(5, c) for c in children)
    return field(1, body)


def manifest(
    permissions=("android.permission.INTERNET",),
    permission_tag="uses-permission",
    application=(),
    target=36,
    minimum=24,
    code=3,
    name="0.3.0",
):
    sdk = [attribute("minSdkVersion", minimum), attribute("targetSdkVersion", target)]
    return element(
        "manifest",
        attribute("versionCode", code),
        attribute("versionName", name),
        children=[
            element("uses-sdk", *sdk),
            *(element(permission_tag, attribute("name", p)) for p in permissions),
            element("application", *application),
        ],
    )


def elf(*alignments, bits=64):
    """An ELF file with a PT_NOTE header (never counted) and one PT_LOAD per alignment."""
    headers = [(4, 4), *((1, a) for a in alignments)]
    ident = b"\x7fELF" + bytes([2 if bits == 64 else 1, 1, 1]) + bytes(9)
    head = ident + struct.pack(
        "<HHIQQQIHHHHHH", 3, 183, 1, 0, 64, 0, 0, 64, 56, len(headers), 0, 0, 0
    )
    return head + b"".join(struct.pack("<IIQQQQQQ", k, 5, 0, 0, 0, 0, 0, a) for k, a in headers)


def write_bundle(path, changes=None):
    """Write a clean bundle; `changes` adds or replaces entries, None removes one."""
    entries = {
        MANIFEST: manifest(),
        ARM: elf(2**14, 2**14),
        "base/lib/x86_64/libsqlite3.so": elf(2**16),
        "base/assets/flutter_assets/config.txt": b"hello",
        **(changes or {}),
    }
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as bundle:
        for name, data in entries.items():
            if data is not None:
                bundle.writestr(name, data)
    return path


@pytest.fixture
def pubspec(tmp_path):
    path = tmp_path / "pubspec.yaml"
    path.write_text("name: stockgame\n# version: 9.9.9+9\nversion: 0.3.0+3\n", encoding="utf-8")
    return path


@pytest.fixture
def run(tmp_path, pubspec, capsys, monkeypatch):
    """Check a hand-built bundle; its signature is taken as good."""
    monkeypatch.setattr(
        check_release, "check_signature", lambda path: ([], "CN=Upload", "AA:BB")
    )

    def check(changes=None):
        path = write_bundle(tmp_path / "app.aab", changes)
        code = check_release.main([str(path), "--pubspec", str(pubspec)])
        captured = capsys.readouterr()
        return code, captured.out, captured.err

    return check


def problems(err):
    return [line for line in err.splitlines() if line.startswith("- ")]


# --- contents ---------------------------------------------------------------


def test_clean_bundle(run):
    code, out, err = run()
    assert (code, err) == (0, "")
    assert "0.3.0+3" in out
    assert "AA:BB" in out  # to compare with the certificate in Play Console


def only_problem(result):
    code, _, err = result
    assert code == 1
    assert len(problems(err)) == 1, err
    return problems(err)[0]


@pytest.mark.parametrize("tag", ["uses-permission", "uses-permission-sdk-23"])
def test_unexpected_permission(run, tag):
    permissions = ("android.permission.INTERNET", "android.permission.CAMERA")
    changes = {MANIFEST: manifest(permissions, permission_tag=tag)}
    assert "android.permission.CAMERA" in only_problem(run(changes))


def test_advertising_id(run):
    ad_id = "com.google.android.gms.permission.AD_ID"
    problem = only_problem(run({MANIFEST: manifest(("android.permission.INTERNET", ad_id))}))
    assert ad_id in problem
    assert "reklam" in problem


def test_the_apps_own_receiver_permission_is_expected(run):
    own = "io.github.erenbag.stockgame.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION"
    code, _, _ = run({MANIFEST: manifest(("android.permission.INTERNET", own))})
    assert code == 0


@pytest.mark.parametrize(
    ("value", "expected"),
    [(True, 1), (False, 0), ("true", 1), ("@bool/debug", 1)],
)
def test_debuggable(run, value, expected):
    changes = {MANIFEST: manifest(application=[attribute("debuggable", value)])}
    code, _, err = run(changes)
    assert code == expected
    assert ("debuggable" in err) == bool(expected)


@pytest.mark.parametrize("target", [35, 37])
def test_target_api(run, target):
    problem = only_problem(run({MANIFEST: manifest(target=target)}))
    assert "targetSdk" in problem and str(target) in problem and "36" in problem


@pytest.mark.parametrize("minimum", [23, 26])
def test_oldest_api(run, minimum):
    problem = only_problem(run({MANIFEST: manifest(minimum=minimum)}))
    assert "minSdk" in problem and str(minimum) in problem and "24" in problem


@pytest.mark.parametrize(("name", "code"), [("0.2.0", 3), ("0.3.0", 2)])
def test_version_differs_from_pubspec(run, name, code):
    problem = only_problem(run({MANIFEST: manifest(name=name, code=code)}))
    assert f"{name}+{code}" in problem and "0.3.0+3" in problem


@pytest.mark.parametrize(
    ("alignments", "expected"),
    [((2**14,), 0), ((2**16,), 0), ((2**12,), 1), ((2**14, 2**12), 1), ((), 1)],
)
def test_page_alignment(run, alignments, expected):
    code, _, err = run({ARM: elf(*alignments)})
    assert code == expected
    assert (ARM in err) == bool(expected)


def test_every_64_bit_library_is_named(run):
    changes = {ARM: elf(2**12), "base/lib/x86_64/libapp.so": elf(2**12)}
    _, _, err = run(changes)
    assert ARM in err and "base/lib/x86_64/libapp.so" in err


def test_32_bit_libraries_may_have_small_pages(run):
    code, _, _ = run({"base/lib/armeabi-v7a/libsqlite3.so": elf(2**12, bits=32)})
    assert code == 0


@pytest.mark.parametrize("data", [b"", b"not an elf file" * 9, elf(2**14)[:80], elf(bits=32)])
def test_a_library_that_cannot_be_read_is_a_problem(run, data):
    assert ARM in only_problem(run({ARM: data}))


def test_a_bundle_without_64_bit_libraries_is_a_problem(run):
    problem = only_problem(run({ARM: None, "base/lib/x86_64/libsqlite3.so": None}))
    assert "arm64-v8a" in problem


@pytest.mark.parametrize("secret", ["sb_secret_", "service_role", "MARKET_SEED", "PRIVATE KEY"])
@pytest.mark.parametrize(
    "entry",
    ["base/assets/flutter_assets/config.txt", "base/dex/classes.dex", "base/root/a.properties"],
)
def test_secrets(run, secret, entry):
    problem = only_problem(run({entry: b"\x00\x01key=" + secret.encode() + b"abc123\xff"}))
    assert secret in problem and entry in problem
    assert "abc123" not in problem


def test_secret_in_the_compiled_dart_code(run):
    entry = "base/lib/arm64-v8a/libapp.so"
    problem = only_problem(run({entry: elf(2**14) + b"sb_secret_abc"}))
    assert "sb_secret_" in problem and entry in problem


@pytest.mark.parametrize(
    ("library", "text", "expected"),
    [
        ("libflutter.so", b"ENCRYPTED PRIVATE KEY", 0),
        ("libflutter.so", b"sb_secret_", 1),
        ("libapp.so", b"PRIVATE KEY", 1),
    ],
)
def test_the_engine_may_name_key_formats(run, library, text, expected):
    # the TLS code inside the Flutter engine contains the PEM labels
    code, _, _ = run({f"base/lib/arm64-v8a/{library}": elf(2**14) + text})
    assert code == expected


def test_all_problems_are_listed(run):
    changes = {MANIFEST: manifest(target=35, minimum=23), ARM: elf(2**12)}
    code, _, err = run(changes)
    assert code == 1
    assert len(problems(err)) == 3


# --- the check itself cannot be done ----------------------------------------


def test_missing_file(tmp_path, pubspec, capsys):
    assert check_release.main([str(tmp_path / "no.aab"), "--pubspec", str(pubspec)]) == 2
    assert "no.aab" in capsys.readouterr().err


def test_not_a_zip(tmp_path, pubspec, capsys):
    path = tmp_path / "app.aab"
    path.write_bytes(b"text")
    assert check_release.main([str(path), "--pubspec", str(pubspec)]) == 2
    assert "app.aab" in capsys.readouterr().err


@pytest.mark.parametrize("data", [None, b"\xff\xff\xff", b""])
def test_no_readable_manifest(run, data):
    code, _, err = run({MANIFEST: data})
    assert code == 2
    assert "AndroidManifest.xml" in err


def test_pubspec_without_a_version(run, pubspec):
    pubspec.write_text("name: stockgame\n", encoding="utf-8")
    code, _, err = run()
    assert code == 2
    assert "pubspec.yaml" in err


def test_no_jdk(tmp_path, pubspec, capsys, monkeypatch):
    path = write_bundle(tmp_path / "app.aab")
    monkeypatch.setattr(check_release, "find_tool", lambda name: None)
    assert check_release.main([str(path), "--pubspec", str(pubspec)]) == 2
    assert "JAVA_HOME" in capsys.readouterr().err


# --- the signature, with real throwaway keys and the JDK --------------------


def tool(name):
    path = check_release.find_tool(name)
    assert path, f"{name} not found: these tests need a JDK (JAVA_HOME, PATH or Android Studio)"
    return str(path)


@pytest.fixture(scope="module")
def keystore(tmp_path_factory):
    path = tmp_path_factory.mktemp("keys") / "throwaway.p12"
    for alias, owner in (
        ("upload", "CN=Test Upload"),
        ("debug", "C=US, O=Android, CN=Android Debug"),
    ):
        subprocess.run(
            [tool("keytool"), "-genkeypair", "-keystore", str(path), "-storetype", "PKCS12",
             "-storepass", KEY_PASSWORD, "-alias", alias, "-dname", owner,
             "-keyalg", "RSA", "-keysize", "2048", "-validity", "30"],
            check=True, capture_output=True,
        )
    yield path
    shutil.rmtree(path.parent, ignore_errors=True)


def sign(bundle, keystore, alias):
    subprocess.run(
        [tool("jarsigner"), "-keystore", str(keystore), "-storepass", KEY_PASSWORD,
         str(bundle), alias],
        check=True, capture_output=True,
    )


@pytest.fixture
def check_signed(tmp_path, pubspec, keystore, capsys):
    def check(*aliases, after=None):
        path = write_bundle(tmp_path / "app.aab")
        for alias in aliases:
            sign(path, keystore, alias)
        if after:
            after(path)
        code = check_release.main([str(path), "--pubspec", str(pubspec)])
        captured = capsys.readouterr()
        return code, captured.out, captured.err

    return check


def test_signed_with_an_upload_key(check_signed):
    code, out, err = check_signed("upload")
    assert (code, err) == (0, "")
    assert "CN=Test Upload" in out


def test_unsigned(check_signed):
    assert "imzasiz" in only_problem(check_signed())


def test_signed_with_the_debug_key(check_signed):
    problem = only_problem(check_signed("debug"))
    assert "Android Debug" in problem and "STOCKGAME_KEY_PROPERTIES" in problem


def test_the_debug_key_is_found_behind_another_signature(check_signed):
    assert "Android Debug" in check_signed("upload", "debug")[2]


def test_changed_after_signing(check_signed):
    def change(path):
        with zipfile.ZipFile(path) as old:
            entries = {name: old.read(name) for name in old.namelist()}
        entries["base/assets/flutter_assets/config.txt"] = b"changed"
        with zipfile.ZipFile(path, "w") as new:
            for name, data in entries.items():
                new.writestr(name, data)

    assert "imza" in only_problem(check_signed("upload", after=change))


def test_added_after_signing(check_signed):
    def add(path):
        with zipfile.ZipFile(path, "a") as bundle:
            bundle.writestr("base/assets/extra.txt", b"extra")

    assert "imza" in only_problem(check_signed("upload", after=add))
