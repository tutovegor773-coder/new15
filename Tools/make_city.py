#!/usr/bin/env python3
"""Строит city.html по файлам проекта и логу сборки: python3 Tools/make_city.py [build.log]"""
import json, os, re, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DESC = {"AppModel": "Запуск приложения и общее состояние", "Views": "Главные экраны и вкладки",
        "Models": "Модели данных и сохранение", "ScheduleEngine": "Вычисляет текущий урок",
        "Chess": "Шахматы", "Notes": "Заметки", "Importer": "Импорт расписания",
        "PlannerWidget": "Виджет расписания", "FormulaWidget": "Виджет формул"}

files = [p for d in ("App", "Shared", "Widget") for p in sorted((ROOT / d).rglob("*.swift"))]
files += [p for p in [ROOT / "worker/index.js"] if p.exists()]
text = [p.read_text(encoding="utf-8", errors="replace") for p in files]
F = [{"p": p.relative_to(ROOT).as_posix(), "n": len(t.splitlines()), "d": DESC.get(p.stem, ""), "err": []}
     for p, t in zip(files, text)]

# Связи: файл использует тип, объявленный в другом файле
decl = [set(re.findall(r"^(?:public |final )*(?:struct|class|enum|protocol|actor) (\w+)", t, re.M)) for t in text]
words = [set(re.findall(r"\w+", t)) for t in text]
links = []
for i in range(len(files)):
    for j in range(i + 1, len(files)):
        w = len(decl[i] & words[j]) + len(decl[j] & words[i])
        if w:
            links.append((w, i, j))
E = [[i, j, w] for w, i, j in sorted(links, reverse=True)[:45]]

log_path = Path(sys.argv[1]) if len(sys.argv) > 1 else None
log = log_path.read_text(encoding="utf-8", errors="replace").splitlines() if log_path and log_path.exists() else []
failed = os.environ.get("JOB_STATUS", "success") != "success"
general = []
for line in log:
    m = re.match(r"(.+?):(\d+):(?:\d+:)? (?:fatal )?error: (.*)", line)
    hit = None
    if m:
        path = m[1].replace("\\", "/")
        hit = next((f for f in F if path == f["p"] or path.endswith("/" + f["p"])), None)
    if hit:
        msg = f"строка {m[2]}: {m[3]}"
        if msg not in hit["err"]:
            hit["err"].append(msg)
    elif failed and re.search(r"error:|Error:|Missing required|failed", line) and line not in general:
        general.append(line.strip())
if failed and not general and not any(f["err"] for f in F):
    general = [l for l in log[-15:] if l.strip()] or ["Сборка не прошла. Откройте лог в GitHub Actions."]

status = "Сборка не прошла" if failed else ("Сборка прошла" if log else "Карта проекта без данных сборки")
if os.environ.get("GITHUB_RUN_NUMBER"):
    status += f" (запуск {os.environ['GITHUB_RUN_NUMBER']})"
data = json.dumps({"F": F, "E": E, "general": general[:20], "status": status}, ensure_ascii=False).replace("</", "<\\/")
html = (ROOT / "Tools/city_template.html").read_text(encoding="utf-8").replace("__DATA__", data)
(ROOT / "city.html").write_text(html, encoding="utf-8")
print(f"city.html: файлов {len(F)}, с ошибками {sum(bool(f['err']) for f in F)}")
