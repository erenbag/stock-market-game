"""The privacy page: what it says, what it must not load, and how it reaches the site."""

import os
import re
import stat
import sys
from html.parser import HTMLParser
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import privacy_page

ROOT = Path(__file__).resolve().parents[2]
PAGE = ROOT / "web" / "gizlilik.html"

FINISHED = b"<!doctype html>\n<p>finished</p>\n</html>\n"
UNFINISHED = b"<!doctype html>\n<p>[[Yay\xc4\xb1ndan \xc3\xb6nce doldurulacak]]</p>\n</html>\n"


class Outline(HTMLParser):
    """Headings, and the text below each of them; every tag and attribute."""

    def __init__(self, text):
        super().__init__()
        self.sections = {}
        self.tags = set()
        self.attributes = set()
        self._heading = None
        self._open = None
        self.feed(text)

    def handle_starttag(self, tag, attrs):
        self.tags.add(tag)
        self.attributes |= {name for name, _ in attrs}
        if tag in ("h1", "h2", "h3", "p"):
            self._open = tag
            if tag != "p":
                self._heading = ""

    def handle_endtag(self, tag):
        if tag == self._open:
            self._open = None
            if tag != "p":
                self.sections[self._heading] = ""

    def handle_data(self, data):
        if self._open == "p" and self._heading is not None:
            self.sections[self._heading] += data + " "
        elif self._open:
            self._heading += data


@pytest.fixture(scope="module")
def html():
    return PAGE.read_text(encoding="utf-8")


@pytest.fixture(scope="module")
def outline(html):
    return Outline(html)


# --- the text -----------------------------------------------------------------


def test_headings_in_order(outline):
    assert list(outline.sections) == [
        "Gizlilik politikası",
        "Kısaca",
        "Oyun kaydın",
        "Piyasa dosyaları",
        "Çökme bilgisi",
        "Testçiler",
        "Yaş",
        "KVKK aydınlatması",
        "Kim?",
        "Amaç",
        "Aktarım",
        "Yöntem ve hukuki sebep",
        "Haklar",
        "İletişim",
        "Bu metin webde",
        "Tarih",
    ]


@pytest.mark.parametrize(
    ("heading", "phrase"),
    [
        ("Gizlilik politikası", "borsa-oyunu"),
        ("Kısaca", "kişisel veri toplamaz"),
        ("Kısaca", "Hesap, reklam, izleme ve analiz aracı yok"),
        ("Oyun kaydın", "yalnız telefonunda durur"),
        ("Oyun kaydın", "Uygulamayı silersen kayıt da silinir"),
        ("Piyasa dosyaları", "GitHub Pages"),
        ("Piyasa dosyaları", "IP adresini görür"),
        ("Çökme bilgisi", "Google Play"),
        ("Testçiler", "Yalnız test için kullanılır. Test ve mağaza onayı bitince silinir."),
        ("Kim?", "Veri sorumlusu oyunun geliştiricisidir:"),
        ("Yaş", "13 yaş ve üstü"),
        ("Haklar", "30 gün"),
        ("Bu metin webde", "https://erenbag.github.io/stock-market-game/gizlilik.html"),
    ],
)
def test_what_a_section_says(outline, heading, phrase):
    assert phrase in outline.sections[heading]


def test_places_for_the_values_from_the_config(html):
    assert re.findall(r'data-config="([^"]+)"', html) == [
        "game_name", "privacy_controller", "privacy_contact", "privacy_date",
    ]


def test_the_page_does_not_send_the_reader_to_google_play_for_the_name(outline):
    # the page is public before the store listing is
    assert "Google Play" not in outline.sections["Kim?"]


def test_no_section_is_empty(outline):
    assert [h for h, text in outline.sections.items() if not text.strip()] == []


def test_the_page_loads_nothing_and_stores_nothing(html, outline):
    assert outline.tags <= {
        "html", "head", "meta", "title", "style", "body", "main", "h1", "h2", "h3", "p", "span",
    }
    assert outline.attributes <= {"lang", "charset", "name", "http-equiv", "content", "data-config"}
    assert "url(" not in html
    assert "@import" not in html
    # Even a mistake later on could not load anything.
    assert "content=\"default-src 'none'; style-src 'unsafe-inline'\"" in html
    assert re.findall(r"https?://[^\s<]+", html) == [
        "https://erenbag.github.io/stock-market-game/gizlilik.html"
    ]


# --- the check before a release -----------------------------------------------


@pytest.fixture
def page(tmp_path):
    path = tmp_path / "web" / "gizlilik.html"
    path.parent.mkdir()
    path.write_bytes(FINISHED)
    return path


@pytest.fixture
def site(tmp_path):
    path = tmp_path / "site"
    path.mkdir()
    (path / "manifest.json").write_bytes(b"signed")
    return path


def names(folder):
    return sorted(p.name for p in folder.iterdir())


def test_release_accepts_a_finished_page(page):
    assert privacy_page.main(["--release"], page) == 0


@pytest.mark.parametrize("content", [UNFINISHED, b"", b"<p>half of it", b"<p>\xff</p>"])
def test_release_refuses_a_page_that_is_not_ready(page, content, capsys):
    page.write_bytes(content)
    assert privacy_page.main(["--release"], page) == 1
    assert "gizlilik.html" in capsys.readouterr().err


def test_release_refuses_a_missing_page(tmp_path):
    assert privacy_page.main(["--release"], tmp_path / "gizlilik.html") == 1


def test_one_of_the_two_actions_is_needed(page):
    with pytest.raises(SystemExit) as stop:
        privacy_page.main([], page)
    assert stop.value.code == 2


# --- the copy -------------------------------------------------------------------


def test_copies_a_finished_page(page, site, tmp_path):
    assert privacy_page.main(["--copy-to", str(site)], page) == 0
    assert (site / "gizlilik.html").read_bytes() == FINISHED
    assert (site / "manifest.json").read_bytes() == b"signed"
    assert names(tmp_path) == ["site", "web"]


@pytest.mark.skipif(os.name == "nt", reason="POSIX permissions")
def test_pages_can_read_the_copy(page, site):
    # GitHub Pages refuses the whole deployment when a file is not world-readable
    page.chmod(0o600)
    old = os.umask(0o077)
    try:
        assert privacy_page.main(["--copy-to", str(site)], page) == 0
    finally:
        os.umask(old)
    assert stat.S_IMODE((site / "gizlilik.html").stat().st_mode) == 0o644


def test_an_unfinished_page_is_skipped_with_a_notice(page, site, capsys):
    page.write_bytes(UNFINISHED)
    assert privacy_page.main(["--copy-to", str(site)], page) == 0
    assert names(site) == ["manifest.json"]
    assert capsys.readouterr().out.startswith("::notice title=Privacy page not published::")


@pytest.mark.parametrize("content", [None, b"", b"<p>half of it", b"<p>\xff</p>"])
def test_a_broken_page_is_not_copied(page, site, capsys, content):
    if content is None:
        page.unlink()
    else:
        page.write_bytes(content)
    assert privacy_page.main(["--copy-to", str(site)], page) == 1
    assert names(site) == ["manifest.json"]
    assert "::warning title=Privacy page not published::" in capsys.readouterr().out


def test_a_copy_that_fails_leaves_the_site_as_it_was(page, site, tmp_path, monkeypatch):
    def refuse(*_):
        raise PermissionError("no")

    monkeypatch.setattr(privacy_page.os, "replace", refuse)
    assert privacy_page.main(["--copy-to", str(site)], page) == 1
    assert names(site) == ["manifest.json"]
    assert names(tmp_path) == ["site", "web"]


def test_no_site_folder_is_made(page, tmp_path):
    assert privacy_page.main(["--copy-to", str(tmp_path / "nowhere")], page) == 1
    assert names(tmp_path) == ["web"]
