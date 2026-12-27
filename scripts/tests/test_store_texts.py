"""The store texts in docs/yayin.md: Play's limits, banned words, true facts."""

import json
import re
from pathlib import Path

import pytest
from market_engine.universe import build_universe

ROOT = Path(__file__).resolve().parents[2]

BANNED = ("kazan", "gerçek borsa", "sinyal", "en iyi", "ücretsiz")

# Large companies on the real exchange. The game has invented ones only.
REAL_COMPANIES = (
    "Akbank", "Arçelik", "Aselsan", "BİM", "Enka",
    "Ereğli", "Ford Otosan", "Garanti", "Halkbank", "İş Bankası",
    "Koç", "Migros", "Petkim", "Sabancı", "Şişecam",
    "Tofaş", "Turkcell", "Tüpraş", "Türk Hava Yolları", "Yapı Kredi",
)


def fold(text):
    """Lower case, with the four Turkish i's as one: SİNYAL, SINYAL and sinyal are equal."""
    return re.sub("[Iİı]", "i", text).lower()


def words_found(text, words):
    """Return the words that start a word of the text, so suffixes are found too."""
    return [word for word in words if re.search(rf"\b{re.escape(fold(word))}", fold(text))]


def block(markdown, name):
    """Return the text of the only ```text <name> block."""
    found = re.findall(rf"^```text {name}\n(.*?)\n```$", markdown, re.MULTILINE | re.DOTALL)
    assert len(found) == 1, f"{len(found)} blocks named {name}"
    return found[0]


@pytest.fixture(scope="module")
def texts():
    markdown = (ROOT / "docs" / "yayin.md").read_text(encoding="utf-8")
    return {name: block(markdown, name) for name in ("ad", "kisa-aciklama", "uzun-aciklama")}


@pytest.fixture(scope="module")
def config():
    return json.loads((ROOT / "config" / "game.json").read_text(encoding="utf-8"))


@pytest.mark.parametrize(
    ("name", "limit"), [("ad", 30), ("kisa-aciklama", 80), ("uzun-aciklama", 4000)]
)
def test_length(texts, name, limit):
    assert 0 < len(texts[name]) <= limit


def test_name_is_the_one_in_the_config(texts, config):
    assert texts["ad"] == config["game_name"]


def test_name_is_written_in_its_own_block_only(texts, config):
    name = fold(config["game_name"])
    assert name not in fold(texts["kisa-aciklama"])
    assert name not in fold(texts["uzun-aciklama"])


@pytest.mark.parametrize("name", ["ad", "kisa-aciklama", "uzun-aciklama"])
def test_no_banned_word(texts, name):
    assert words_found(texts[name], BANNED) == []


@pytest.mark.parametrize("name", ["ad", "kisa-aciklama", "uzun-aciklama"])
def test_no_real_company(texts, name):
    assert words_found(texts[name], REAL_COMPANIES) == []


@pytest.mark.parametrize(
    ("text", "word"),
    [
        ("Para kazanmanın yolu", "kazan"),
        ("GERÇEK BORSADA oyna", "gerçek borsa"),
        ("Al SİNYALİ", "sinyal"),
        ("EN İYİSİ bu", "en iyi"),
        ("ÜCRETSİZDİR", "ücretsiz"),
    ],
)
def test_banned_words_are_found_in_capitals_and_with_suffixes(text, word):
    assert words_found(text, BANNED) == [word]


def test_real_companies_are_found_in_capitals_and_with_suffixes():
    assert words_found("İŞ BANKASI'nın hissesi", REAL_COMPANIES) == ["İş Bankası"]


@pytest.mark.parametrize(
    "phrase",
    ["kurgusal şirket", "oyun parası", "gerçek para yok", "yatırım tavsiyesi değildir"],
)
def test_first_paragraph_says_what_the_game_is_not(texts, phrase):
    assert fold(phrase) in fold(texts["uzun-aciklama"].split("\n\n")[0])


def test_numbers_in_the_text_are_those_of_the_game(texts, config):
    text = texts["uzun-aciklama"]
    assert "100.000 TL" in text
    assert config["starting_cash"] == 100000
    assert "binde 1" in text
    assert config["commission_rate"] == 0.001
    assert "10 saniyede bir" in text
    assert config["tick_seconds"] == 10
    assert "5 sektörde 20 kurgusal şirket ve 7 yatırım fonu" in text
    universe = build_universe()
    counts = (len(universe.sectors), len(universe.companies), len(universe.funds))
    assert counts == (5, 20, 7)
    assert "17 kısa ders" in text
    assert len(list((ROOT / "app" / "assets" / "lessons" / "tr").glob("*.json"))) == 17


@pytest.mark.parametrize("section", ["## 7. Kapalı test", "## 8. Mağaza ve aşamalı dağıtım"])
def test_testers_and_the_rollout_watch_for_both_ledger_messages(section):
    """Play reports neither, so the words have to be those of the app."""
    markdown = (ROOT / "docs" / "yayin.md").read_text(encoding="utf-8")
    text = markdown.split(f"\n{section}\n")[1].split("\n## ")[0]
    arb = json.loads((ROOT / "app" / "lib" / "l10n" / "app_tr.arb").read_text(encoding="utf-8"))
    for key, sentence in [
        ("blockStorage", "Hesap kaydına ulaşılamıyor"),
        ("blockLedgerDamaged", "Hesap kaydın bozulmuş, açılamıyor"),
    ]:
        assert arb[key].startswith(f"{sentence}.")
        assert sentence in text
    assert arb["startOver"] == "Yeniden başla"
    assert "\"Yeniden başla\"ya dokunmadan önce ekran görüntüsü al" in text


def test_long_text_names_the_tour_and_the_summary(texts):
    text = texts["uzun-aciklama"]
    assert "kısa bir tur" in text
    assert "\"Sen yokken\" özeti" in text
    arb = json.loads((ROOT / "app" / "lib" / "l10n" / "app_tr.arb").read_text(encoding="utf-8"))
    assert arb["awayTitle"] == "Sen yokken"
