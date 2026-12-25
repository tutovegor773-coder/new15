#!/usr/bin/env python3
from pathlib import Path
import re

source = Path("App/FeatureCenter150.swift").read_text(encoding="utf-8")
block = source.split("static let groups:", 1)[1].split("static let all:", 1)[0]
groups = re.findall(r'\("([^"]+)",\s*"[^"]+",\s*\[(.*?)\]\)', block, flags=re.DOTALL)
if len(groups) != 10:
    raise SystemExit(f"Expected 10 feature categories, found {len(groups)}")
titles = []
for group, body in groups:
    entries = re.findall(r'"([^"]+)"', body)
    if len(entries) != 15:
        raise SystemExit(f"Category {group!r} must contain 15 items, found {len(entries)}")
    titles.extend(entries)
if len(titles) != 150:
    raise SystemExit(f"Expected 150 feature titles, found {len(titles)}")
normalized = [re.sub(r"\s+", " ", title.strip().casefold()) for title in titles]
duplicates = sorted({title for title in normalized if normalized.count(title) > 1})
if duplicates:
    raise SystemExit("Duplicate feature titles: " + ", ".join(duplicates))
print(f"Feature catalog OK: {len(titles)} unique tools in {len(groups)} categories")


# The 150 tools must be reachable from the sections they belong to, not only from one hub.
integration_files = {
    "App/Study.swift": [
        'FeatureCategoryLink(group: "Учёба"',
        'FeatureCategoryLink(group: "Экзамены"',
        'FeatureCategoryLink(group: "Математика"',
        'FeatureCategoryLink(group: "Естественные науки"',
        'FeatureCategoryLink(group: "Языки"',
        'FeatureCategoryLink(group: "История и общество"',
    ],
    "App/Views.swift": [
        'FeatureCenter150View(initialGroup: "Планирование")',
        'FeatureCategoryLink(group: "Планирование"',
        'FeatureCategoryLink(group: "Память и концентрация"',
    ],
    "App/Notes.swift": ['FeatureCategoryLink(group: "Личное пространство"'],
    "App/Chess.swift": ['FeatureCategoryLink(group: "Шахматы"'],
}
for path, tokens in integration_files.items():
    content = Path(path).read_text(encoding="utf-8")
    missing_tokens = [token for token in tokens if token not in content]
    if missing_tokens:
        raise SystemExit(f"Feature tools are not integrated in {path}: " + ", ".join(missing_tokens))
more = Path("App/Views.swift").read_text(encoding="utf-8")
if "150 инструментов" in more:
    raise SystemExit("The standalone 150-tools tile must be removed from More")
print("Feature category entry points: OK across study, today, week, notes and chess; no central hub tile")
