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

seen_groups = set()
seen_urls = set()
count = 0

for group in groups:
    key = (group.get("exam"), group.get("subject"), group.get("title"))
    if not all(key) or key in seen_groups:
        raise SystemExit(f"Missing or duplicate group: {key!r}")
    seen_groups.add(key)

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
        count += 1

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
