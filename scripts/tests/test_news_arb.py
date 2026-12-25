"""The app has a text for every news template of the engine."""

import json
import re
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2]
L10N = ROOT / "app" / "lib" / "l10n"


def load(path):
    return json.loads(path.read_text(encoding="utf-8"))


TEMPLATES = load(ROOT / "engine" / "market_engine" / "news_templates_v2.json")
TR = load(L10N / "app_tr.arb")
EN = load(L10N / "app_en.arb")


def arb_key(template_id):
    return "news" + "".join(word.capitalize() for word in template_id.split("_"))


def placeholders(text):
    return sorted(re.findall(r"{(\w+)}", text))


def test_arb_key():
    assert arb_key("rumor_ceo_leaving") == "newsRumorCeoLeaving"


def test_there_are_32_templates():
    assert len({t["id"] for t in TEMPLATES}) == 32


@pytest.mark.parametrize("template", TEMPLATES, ids=lambda t: t["id"])
def test_template_has_its_text_in_both_languages(template):
    key = arb_key(template["id"])
    assert TR.get(key) == template["text_tr"]
    assert key in EN, f"{key} is missing in app_en.arb"
    assert placeholders(EN[key]) == placeholders(template["text_tr"])
