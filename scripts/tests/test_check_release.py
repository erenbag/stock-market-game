import base64
import gzip
import json
import shutil
import struct
import subprocess
import sys
import zipfile
import zlib
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import check_release

ANDROID = "http://schemas.android.com/apk/res/android"
MANIFEST = "base/manifest/AndroidManifest.xml"
CONFIG = "BundleConfig.pb"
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


def bundle_config(*uncompressed):
    """optimizations.uncompress_native_libraries of bundletool's config.proto."""
    return field(2, field(2, b"".join(uncompressed)))


ENABLED = field(1, 1)
PAGES_4K, PAGES_16K = field(2, 1), field(2, 2)


def write_bundle(path, changes=None):
    """Write a clean bundle; `changes` adds or replaces entries, None removes one."""
    entries = {
        MANIFEST: manifest(),
        CONFIG: bundle_config(ENABLED, PAGES_16K),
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


def jwt(role):
    def part(value):
        return base64.urlsafe_b64encode(json.dumps(value).encode()).rstrip(b"=")

    # the key that Supabase made until 2026; the signature is not a real one
    payload = {"iss": "supabase", "ref": "abcdefghijklmnopqrst", "role": role, "iat": 1}
    return part({"alg": "HS256", "typ": "JWT"}) + b"." + part(payload) + b".c2lnbmF0dXJl"


def test_legacy_service_key(run):
    # the word itself is not there: the key is base64
    assert b"service_role" not in jwt("service_role")
    entry = "base/lib/arm64-v8a/libapp.so"
    problem = only_problem(run({entry: elf(2**14) + jwt("service_role")}))
    assert "service_role" in problem and entry in problem


# hand-made: base64 of xservice_rolex behind 0, 1 and 2 more letters
@pytest.mark.parametrize(
    "text", [b"eHNlcnZpY2Vfcm9sZXg=", b"eHhzZXJ2aWNlX3JvbGV4", b"eHh4c2VydmljZV9yb2xleA=="]
)
def test_service_role_in_base64_at_every_position(run, text):
    assert "service_role" in only_problem(run({"base/dex/classes.dex": text}))


def test_the_anon_key_is_no_secret(run):
    code, _, _ = run({"base/lib/arm64-v8a/libapp.so": elf(2**14) + jwt("anon")})
    assert code == 0


@pytest.mark.parametrize("text", ["ş sb_secret_abc", "ş " + jwt("service_role").decode()])
def test_secret_in_a_two_byte_dart_string(run, text):
    entry = "base/lib/arm64-v8a/libapp.so"
    changes = {entry: elf(2**14) + b"\x01" + text.encode("utf-16-le")}
    assert entry in only_problem(run(changes))


def test_secret_in_a_compressed_asset(run):
    entry = "base/assets/flutter_assets/NOTICES.Z"
    assert entry in only_problem(run({entry: gzip.compress(b"key: sb_secret_abc")}))


def test_an_asset_that_only_looks_compressed(run):
    code, _, _ = run({"base/assets/flutter_assets/a.bin": b"\x1f\x8bno gzip data"})
    assert code == 0


def test_a_second_module_is_refused(run):
    extra = {"extra/manifest/AndroidManifest.xml": manifest(("android.permission.CAMERA",))}
    assert "extra" in only_problem(run(extra))


@pytest.mark.parametrize(
    ("config", "expected"),
    [
        (bundle_config(ENABLED, PAGES_16K), 0),
        (bundle_config(ENABLED, PAGES_4K), 1),
        (bundle_config(ENABLED), 1),
        (bundle_config(), 0),  # libraries are compressed and unpacked at install
        (b"", 1),  # says nothing: bundletool then takes 4 KB
        (field(2, b""), 1),
    ],
)
def test_alignment_of_the_libraries_inside_the_apk(run, config, expected):
    code, _, err = run({CONFIG: config})
    assert code == expected
    assert ("BundleConfig.pb" in err) == bool(expected)


@pytest.mark.parametrize("config", [None, b"\xff\xff"])
def test_no_readable_bundle_config(run, config):
    code, _, err = run({CONFIG: config})
    assert code == 2
    assert "BundleConfig.pb" in err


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


def test_damaged_entry(tmp_path, pubspec, capsys):
    path = tmp_path / "app.aab"
    write_bundle(path)
    with zipfile.ZipFile(path) as bundle:
        info = bundle.getinfo(ARM)
    data = bytearray(path.read_bytes())
    start = info.header_offset + 30 + len(ARM)
    data[start] = 0xFF  # no such deflate block type
    path.write_bytes(data)
    with zipfile.ZipFile(path) as bundle, pytest.raises(zlib.error):
        bundle.read(ARM)
    assert check_release.main([str(path), "--pubspec", str(pubspec)]) == 2
    assert "bozuk" in capsys.readouterr().err


@pytest.mark.parametrize(
    ("line", "expected"),
    [
        ('version: "0.3.0+3"', 0),
        ("version: '0.3.0+3'  # note", 0),
        ("version: 0.3.0+3 # note", 0),
        ("version: 0.3.0", 1),
    ],
)
def test_pubspec_forms(run, pubspec, line, expected):
    pubspec.write_text(f"name: stockgame\n{line}\n", encoding="utf-8")
    code, _, err = run()
    assert code == expected
    # Flutter writes version code 1 when there is no build number
    assert ("0.3.0+1" in err) == bool(expected)


def test_pubspec_without_a_build_number(run, pubspec):
    pubspec.write_text("version: 0.3.0\n", encoding="utf-8")
    assert run({MANIFEST: manifest(code=1)})[0] == 0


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
    for alias, owner, start in (
        ("upload", "CN=Test Upload", "-1d"),
        ("second", "CN=Second Upload", "-1d"),
        ("debug", "C=US, O=Android, CN=Android Debug", "-1d"),
        ("expired", "CN=Old Upload", "-40d"),
        ("future", "CN=New Upload", "+5d"),
    ):
        subprocess.run(
            [tool("keytool"), "-genkeypair", "-keystore", str(path), "-storetype", "PKCS12",
             "-storepass", KEY_PASSWORD, "-alias", alias, "-dname", owner,
             "-keyalg", "RSA", "-keysize", "2048", "-validity", "30",
             "-startdate", start],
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


def test_two_signers(check_signed):
    problem = only_problem(check_signed("upload", "second"))
    assert "CN=Test Upload" in problem and "CN=Second Upload" in problem


def test_the_debug_key_is_found_behind_another_signature(check_signed):
    _, _, err = check_signed("upload", "debug")
    assert len(problems(err)) == 2
    assert "CN=Test Upload" in err and "CN=Android Debug" in err


@pytest.mark.parametrize("alias", ["expired", "future"])
def test_certificate_out_of_its_dates(check_signed, alias):
    assert "suresi" in only_problem(check_signed(alias))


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
