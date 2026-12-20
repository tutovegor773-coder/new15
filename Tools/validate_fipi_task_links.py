#!/usr/bin/env python3
"""Validate curated direct FIPI bank links against official navigator PDFs."""
import json
from pathlib import Path
from urllib.parse import parse_qs, urlparse

ROOT = Path(__file__).resolve().parents[1]
catalog_path = ROOT / "App/Resources/fipi_task_links_2026.json"
source_path = ROOT / "App/Resources/fipi_sources.json"

catalog = json.loads(catalog_path.read_text(encoding="utf-8"))
sources = json.loads(source_path.read_text(encoding="utf-8"))

if catalog.get("catalog_year") != 2026:
    raise SystemExit("Direct-link catalog must explicitly identify source year 2026.")

groups = catalog.get("groups")
if not isinstance(groups, list) or len(groups) != 11:
    raise SystemExit(f"Expected 11 verified FIPI groups, found {len(groups) if isinstance(groups, list) else 'invalid'}.")


EXPECTED_BY_GROUP = {
    "Английский язык · чтение · понимание основного содержания": ["F719D4","A22095","72c51A","4928F1","A76eD2"],
    "Английский язык · чтение · структурно-смысловые связи": ["5B4eD1","AAF849","6c0102","6191c2","D8D31A"],
    "Английский язык · чтение · полное понимание": ["7B862D","A5c700","88ec68","4DA94c","D71294"],
    "Английский язык · говорение · чтение вслух": ["78cB6D","e1B917","cc18D3","F7D901","349eF5"],
    "Английский язык · говорение · диалог-расспрос": ["DBF000","cD7A9e","c752e8","4D2F68","8316A8"],
    "Английский язык · говорение · интервью": ["1F217B","1c4657","c368eB","F4cFBe","17eFc6"],
    "Английский язык · говорение · монолог": ["29DB9B","28DDA8","7D5A5c","11DDFE","c95ABF"],
    "Математика ЕГЭ · базовый уровень · задание 6": ["2E93F0","F39F45","5E7248","8E364E","5CA40A","9FC941","E67546","B606F6","F0A770","FD7B20","4E9D55","8CD647","F2AB01","1E7105"],
    "Математика ЕГЭ · базовый уровень · задание 21": ["740DFA","16ADFA","E532F1","9A0DB6","26BEB3","AF6EB8","DC1540","C6C2F5","3C3441","0C46FB","38B0FE","A06570","019ABF","2F4C1A","A2F525","7A5A50","83DCE6","4FC2F9","688BFE","64F608","863405","37677A","3D0CBD","9BCE1D"],
    "Математика ЕГЭ · профильный уровень · задание 9": ["338D5A","0B62CD","2E36C3","934EC9","8476CC","72B193","D888F6","3EDEF2","8027FE","344B7E","FD43B9","1803B0","DCF8B1","D6F31D","0C4928","4A46D4"],
    "Математика ЕГЭ · профильный уровень · задание 10": ["1E4FB8","6D55BD","BB421B","641D12"],
}
EXPECTED_SOURCE_BY_GROUP = {
    "Английский язык · чтение · понимание основного содержания": "https://doc.fipi.ru/navigator-podgotovki/navigator-ege/2026/aja-2-chtenie.pdf",
    "Английский язык · чтение · структурно-смысловые связи": "https://doc.fipi.ru/navigator-podgotovki/navigator-ege/2026/aja-2-chtenie.pdf",
    "Английский язык · чтение · полное понимание": "https://doc.fipi.ru/navigator-podgotovki/navigator-ege/2026/aja-2-chtenie.pdf",
    "Английский язык · говорение · чтение вслух": "https://doc.fipi.ru/navigator-podgotovki/navigator-ege/2026/aja-5-govorenie.pdf",
    "Английский язык · говорение · диалог-расспрос": "https://doc.fipi.ru/navigator-podgotovki/navigator-ege/2026/aja-5-govorenie.pdf",
    "Английский язык · говорение · интервью": "https://doc.fipi.ru/navigator-podgotovki/navigator-ege/2026/aja-5-govorenie.pdf",
    "Английский язык · говорение · монолог": "https://doc.fipi.ru/navigator-podgotovki/navigator-ege/2026/aja-5-govorenie.pdf",
    "Математика ЕГЭ · базовый уровень · задание 6": "https://doc.fipi.ru/navigator-podgotovki/navigator-ege/2026/Mat_baz_3_algebra.pdf",
    "Математика ЕГЭ · базовый уровень · задание 21": "https://doc.fipi.ru/navigator-podgotovki/navigator-ege/2026/Mat_baz_3_algebra.pdf",
    "Математика ЕГЭ · профильный уровень · задание 9": "https://doc.fipi.ru/navigator-podgotovki/navigator-ege/2026/Mat_prof_3%20uravnenia.pdf",
    "Математика ЕГЭ · профильный уровень · задание 10": "https://doc.fipi.ru/navigator-podgotovki/navigator-ege/2026/Mat_prof_3%20uravnenia.pdf",
}

seen_groups = set()
seen_urls = set()
count = 0

for group in groups:
    key = (group.get("exam"), group.get("subject"), group.get("title"))
    if not all(key) or key in seen_groups:
        raise SystemExit(f"Missing or duplicate group: {key!r}")
    seen_groups.add(key)

    expected_ids = EXPECTED_BY_GROUP.get(group.get("title"))
    expected_source = EXPECTED_SOURCE_BY_GROUP.get(group.get("title"))
    if expected_ids is None or expected_source is None:
        raise SystemExit(f"Unexpected navigator group: {group.get('title')!r}")
    if group.get("source_url") != expected_source:
        raise SystemExit(f"Wrong PDF source for group: {group.get('title')!r}")

    source_url = urlparse(group.get("source_url", ""))
    if (
        source_url.scheme != "https"
        or source_url.hostname != "doc.fipi.ru"
        or "/navigator-ege/2026/" not in source_url.path
        or not source_url.path.lower().endswith(".pdf")
    ):
        raise SystemExit(f"Navigator source is not an official FIPI 2026 PDF: {group.get('source_url')!r}")

    items = group.get("links")
    if not isinstance(items, list) or not items:
        raise SystemExit(f"Group has no direct links: {key!r}")

    actual_ids = []
    for item in items:
        url = item.get("url", "")
        parsed = urlparse(url)
        query = parse_qs(parsed.query)
        if (
            parsed.scheme != "https"
            or parsed.hostname != "ege.fipi.ru"
            or parsed.path != "/bank/index.php"
            or not query.get("proj")
            or not (query.get("qid") or query.get("zid"))
        ):
            raise SystemExit(f"Direct link must use official FIPI bank with proj and qid/zid: {url!r}")
        if url in seen_urls:
            raise SystemExit(f"Duplicate direct bank URL: {url}")
        seen_urls.add(url)
        actual_ids.append((query.get("qid") or query.get("zid"))[0])
        count += 1

    if actual_ids != expected_ids:
        raise SystemExit(f"QID/ZID list differs from official navigator for {key[2]!r}")

if count != 93:
    raise SystemExit(f"Expected 93 direct FIPI links, found {count}.")

required_sources = {
    "ege_english_reading",
    "ege_english_speaking",
    "ege_math_basic_algebra",
    "ege_math_profile_equations",
}
available_sources = sources.get("official_navigators_2026", {})
missing = sorted(required_sources - set(available_sources))
if missing:
    raise SystemExit(f"Missing official navigator references: {missing}")

for key in required_sources:
    value = urlparse(available_sources[key])
    if value.scheme != "https" or value.hostname != "doc.fipi.ru" or "/navigator-ege/2026/" not in value.path:
        raise SystemExit(f"Invalid official navigator URL in source registry: {key}")

print(f"FIPI direct links OK: {count} links in {len(groups)} groups.")
print(f"Source registry date: {sources.get('checked')}")
