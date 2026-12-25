#!/usr/bin/env python3
"""Verify FIPI QID/ZID links against official navigator PDF tables."""
import json
from pathlib import Path
from urllib.parse import parse_qs, urlparse

ROOT = Path(__file__).resolve().parents[1]
catalog = json.loads((ROOT / "App/Resources/fipi_task_links_2026.json").read_text(encoding="utf-8"))
sources = json.loads((ROOT / "App/Resources/fipi_sources.json").read_text(encoding="utf-8"))

if catalog.get("catalog_year") != 2026:
    raise SystemExit("Direct-link catalog must identify source year 2026.")

EXPECTED = {
    "Английский язык · чтение · понимание основного содержания": {
        "exam": "ЕГЭ",
        "subject": "english",
        "project": "4B53A6CB75B0B5E1427E596EB4931A2A",
        "parameter": "qid",
        "ids": ["F719D4","A22095","72c51A","4928F1","A76eD2"],
        "source": "https://doc.fipi.ru/navigator-podgotovki/navigator-ege/2026/aja-2-chtenie.pdf",
    },
    "Английский язык · чтение · структурно-смысловые связи": {
        "exam": "ЕГЭ",
        "subject": "english",
        "project": "4B53A6CB75B0B5E1427E596EB4931A2A",
        "parameter": "qid",
        "ids": ["5B4eD1","AAF849","6c0102","6191c2","D8D31A"],
        "source": "https://doc.fipi.ru/navigator-podgotovki/navigator-ege/2026/aja-2-chtenie.pdf",
    },
    "Английский язык · чтение · полное понимание": {
        "exam": "ЕГЭ",
        "subject": "english",
        "project": "4B53A6CB75B0B5E1427E596EB4931A2A",
        "parameter": "zid",
        "ids": ["7B862D","A5c700","88ec68","4DA94c","D71294"],
        "source": "https://doc.fipi.ru/navigator-podgotovki/navigator-ege/2026/aja-2-chtenie.pdf",
    },
    "Английский язык · говорение · чтение вслух": {
        "exam": "ЕГЭ",
        "subject": "english",
        "project": "4B53A6CB75B0B5E1427E596EB4931A2A",
        "parameter": "qid",
        "ids": ["78cB6D","e1B917","cc18D3","F7D901","349eF5"],
        "source": "https://doc.fipi.ru/navigator-podgotovki/navigator-ege/2026/aja-5-govorenie.pdf",
    },
    "Английский язык · говорение · диалог-расспрос": {
        "exam": "ЕГЭ",
        "subject": "english",
        "project": "4B53A6CB75B0B5E1427E596EB4931A2A",
        "parameter": "qid",
        "ids": ["DBF000","cD7A9e","c752e8","4D2F68","8316A8"],
        "source": "https://doc.fipi.ru/navigator-podgotovki/navigator-ege/2026/aja-5-govorenie.pdf",
    },
    "Английский язык · говорение · интервью": {
        "exam": "ЕГЭ",
        "subject": "english",
        "project": "4B53A6CB75B0B5E1427E596EB4931A2A",
        "parameter": "qid",
        "ids": ["1F217B","1c4657","c368eB","F4cFBe","17eFc6"],
        "source": "https://doc.fipi.ru/navigator-podgotovki/navigator-ege/2026/aja-5-govorenie.pdf",
    },
    "Английский язык · говорение · монолог": {
        "exam": "ЕГЭ",
        "subject": "english",
        "project": "4B53A6CB75B0B5E1427E596EB4931A2A",
        "parameter": "qid",
        "ids": ["29DB9B","28DDA8","7D5A5c","11DDFE","c95ABF"],
        "source": "https://doc.fipi.ru/navigator-podgotovki/navigator-ege/2026/aja-5-govorenie.pdf",
    },
    "Математика ЕГЭ · базовый уровень · задание 6": {
        "exam": "ЕГЭ",
        "subject": "math",
        "project": "E040A72A1A3DABA14C90C97E0B6EE7DC8",
        "parameter": "qid",
        "ids": ["2E93F0","F39F45","5E7248","8E364E","5CA40A","9FC941","E67546","B606F6","F0A770","FD7B20","4E9D55","8CD647","F2AB01","1E7105"],
        "source": "https://doc.fipi.ru/navigator-podgotovki/navigator-ege/2026/Mat_baz_3_algebra.pdf",
    },
    "Математика ЕГЭ · базовый уровень · задание 21": {
        "exam": "ЕГЭ",
        "subject": "math",
        "project": "E040A72A1A3DABA14C90C97E0B6EE7DC8",
        "parameter": "qid",
        "ids": ["740DFA","16ADFA","E532F1","9A0DB6","26BEB3","AF6EB8","DC1540","C6C2F5","3C3441","0C46FB","38B0FE","A06570","019ABF","2F4C1A","A2F525","7A5A50","83DCE6","4FC2F9","688BFE","64F608","863405","37677A","3D0CBD","9BCE1D"],
        "source": "https://doc.fipi.ru/navigator-podgotovki/navigator-ege/2026/Mat_baz_3_algebra.pdf",
    },
    "Математика ЕГЭ · профильный уровень · задание 9": {
        "exam": "ЕГЭ",
        "subject": "math",
        "project": "AC437B34557F88EA4115D2F374B0A07B",
        "parameter": "qid",
        "ids": ["338D5A","0B62CD","2E36C3","934EC9","8476CC","72B193","D888F6","3EDEF2","8027FE","344B7E","FD43B9","1803B0","DCF8B1","D6F31D","0C4928","4A46D4"],
        "source": "https://doc.fipi.ru/navigator-podgotovki/navigator-ege/2026/Mat_prof_3%20uravnenia.pdf",
    },
    "Математика ЕГЭ · профильный уровень · задание 10": {
        "exam": "ЕГЭ",
        "subject": "math",
        "project": "AC437B34557F88EA4115D2F374B0A07B",
        "parameter": "qid",
        "ids": ["1E4FB8","6D55BD","BB421B","641D12"],
        "source": "https://doc.fipi.ru/navigator-podgotovki/navigator-ege/2026/Mat_prof_3%20uravnenia.pdf",
    },
    "Математика ОГЭ · задание 15 · треугольники": {
        "exam": "ОГЭ",
        "subject": "math",
        "project": "DE0E276E497AB3784C3FC4CC20248DC0",
        "parameter": "qid",
        "ids": ["D893F0","AA90F7","C3A5F2","1DB806","BD0443","85BF87","A05CF1","4FB9C5","A97C55","02E441","760E4B","EAE145","64AC4E","39A249","4E59F7","760845","BB7A45","20BC46"],
        "source": "https://doc.fipi.ru/navigator-podgotovki/navigator-oge/Ma-9_3_3ugolniki.pdf",
    },
    "Математика ОГЭ · задание 16 · окружность": {
        "exam": "ОГЭ",
        "subject": "math",
        "project": "DE0E276E497AB3784C3FC4CC20248DC0",
        "parameter": "qid",
        "ids": ["49FE9E","6D9F94","56B36C","058757","41D84A","239EF1","5608FB","5ED7FC","E566FC","847AFF","B0D10B","53AD0E","A8980C","473A79","F93971","0B92BF","297C02"],
        "source": "https://doc.fipi.ru/navigator-podgotovki/navigator-oge/Ma-9_3_3ugolniki.pdf",
    },
    "Математика ОГЭ · задание 17 · четырёхугольники": {
        "exam": "ОГЭ",
        "subject": "math",
        "project": "DE0E276E497AB3784C3FC4CC20248DC0",
        "parameter": "qid",
        "ids": ["D5D947","5D3C40","EFEB4B","E13348","FF47FC","0E2BF9","D9A2FF","C6D6F9","9764FC","9C43F6","1F937D","7C9C1D","336633","4F5745","F77141","FA194C","146E47","12BC49"],
        "source": "https://doc.fipi.ru/navigator-podgotovki/navigator-oge/Ma-9_3_3ugolniki.pdf",
    },
    "Математика ОГЭ · задание 18 · задачи на клетчатой бумаге": {
        "exam": "ОГЭ",
        "subject": "math",
        "project": "DE0E276E497AB3784C3FC4CC20248DC0",
        "parameter": "qid",
        "ids": ["5C8D8B","6B7C84","457F38","C4C564","220D31","94B40E","ED1F0E","794271","BC4EBE","AAC1BC","ED4E1A","2EF821","53C928","7AEBD7","39A91A","BD3B86","BCAE8D"],
        "source": "https://doc.fipi.ru/navigator-podgotovki/navigator-oge/Ma-9_3_3ugolniki.pdf",
    },
    "Математика ОГЭ · задание 19 · теоретические вопросы": {
        "exam": "ОГЭ",
        "subject": "math",
        "project": "DE0E276E497AB3784C3FC4CC20248DC0",
        "parameter": "qid",
        "ids": ["A37D67","E20B60","59CF4E","978344","992B4F","913047","633B4B","3F9748","1BC48B","812F49","439BFB","F139F2","116CF0","FD1E8F","1F02FE","253AF7","9B5088","45B944","426640","094344"],
        "source": "https://doc.fipi.ru/navigator-podgotovki/navigator-oge/Ma-9_3_3ugolniki.pdf",
    },
    "Русский язык ОГЭ · синтаксис": {
        "exam": "ОГЭ",
        "subject": "russian",
        "project": "2F5EE3B12FE2A0EA40B06BF61A015416",
        "parameter": "qid",
        "ids": ["D8AAB6","B749DC","0A9E3C","70DF1E","E493AB","9AF75E","C2B595","5CCA94","F44AE2","9B6EB7","14C905","C525C2","A42059","4F8C83","333A60","B927E2"],
        "source": "https://doc.fipi.ru/navigator-podgotovki/navigator-oge/ru-9_5_grammatika._sintaksis.pdf",
    },
    "Русский язык ОГЭ · языковые нормы": {
        "exam": "ОГЭ",
        "subject": "russian",
        "project": "2F5EE3B12FE2A0EA40B06BF61A015416",
        "parameter": "qid",
        "ids": ["BF440A","9FDF00","9C7608","E64802","C3A37F","96F17B","0CD9B8","2DE2BC","D8D7B0","EFC7B6","B30645","201048","1BBA05","5BB60F","CD4775","D2912F","3925D9","03BD51","B4DAA0","4B8BC2"],
        "source": "https://doc.fipi.ru/navigator-podgotovki/navigator-oge/ru-9_9_jazykovye_normy.pdf",
    },
    "Русский язык ЕГЭ · речь и текст": {
        "exam": "ЕГЭ",
        "subject": "russian",
        "project": "F6298F3470D898D043E18BC680F60434",
        "parameter": "qid",
        "ids": ["266217","A909B0","0B0920","CC4CDC","44C186","64553F","AFF3EE","FFD919","0BDB24","248224","B1925D","797DD6","C56F78","FEE245","0DC4FD","B4B5B8","1A9B45","cB7468","FF987c","3e89D7"],
        "source": "https://doc.fipi.ru/navigator-podgotovki/navigator-ege/2026/ru-8-rech.pdf",
    },
    "Физика ОГЭ · механические явления": {
        "exam": "ОГЭ",
        "subject": "physics",
        "project": "B24AFED7DE6AB5BC461219556CCA4F9B",
        "parameter": "qid",
        "ids": ["FAF147","5770CB","D7DEF8","446805","34DAB9","4E3D1F","BB1221","EB66DE","47AEA4","246CE1","19DFFD","C570FD","15BA02","93272E","0E99DF","0AAFAF","34A3AC","1E409F","220AE8","B81C6C","315847","439EF7","5CC9FC","EF977E","334F70","CE49BA","0973AD","801785","207D36","A2AB4E","6AB044","DC91F0","B7F106","AB3D71","773DB3","598FB6","48F625","26B927","48CFAC","66348A","7FC786","901180","964A65","81CE62","4E696E","41D7E0","F031EB","210F90","ECF2C1","F2EB40","F23E41","01A441","BEB240","269E46","163060","8C0CE6","E8733D","C62340","CE6366","E07548","AA8F40","5B6946","4BF745","574B42","7F5A40","B4A73B","04BD3F","8DE883","72B468","709280","11DF89","EC7483","A57C8D","B0C9FC"],
        "source": "https://doc.fipi.ru/navigator-podgotovki/navigator-oge/fi-9_1_mehanicheskie_javlenija.pdf",
    },
    "Физика ОГЭ · тепловые явления": {
        "exam": "ОГЭ",
        "subject": "physics",
        "project": "B24AFED7DE6AB5BC461219556CCA4F9B",
        "parameter": "qid",
        "ids": ["8C10DA","8529A0","5158A9","E86B6C","E64CD6","266A17","7066F3","68C5D8","74EDFD","FF47F3","BF928D","19048B","FF693E","39E460","0D9588","0D0B2F","45170B","988805","62AC06","F7D67A","519BB3","23578D","CBFB37","0A683C","E05E85","A19483","82B23C","E0B4E0","F7D390","EEBAAF","C28058","11F555","97F749","3CFAC1","62F78F","047983","BD443F","BE1836","DA333E","E57861","548BE8","B44462","F1C923","450724","8E3E8D","79AF80","502B30","142575","01FB46","D9EE45","CBD544","1C82FB","FBCD06","AFFC36"],
        "source": "https://doc.fipi.ru/navigator-podgotovki/navigator-oge/fi-9_2_teplovye_javlenija.pdf",
    },
    "Физика ОГЭ · квантовые явления": {
        "exam": "ОГЭ",
        "subject": "physics",
        "project": "B24AFED7DE6AB5BC461219556CCA4F9B",
        "parameter": "qid",
        "ids": ["5CBE40","491879","3D179D","574367","02ED46","134644","EA3D46","643D4C","9D23F9","BF3204","606C06","F51272","690DBD","B44B1D","84F6CA","131A98","F03741","BC3604","D91021","19BA45","C66A0B","715B48","19270C","E28022"],
        "source": "https://doc.fipi.ru/navigator-podgotovki/navigator-oge/fi-9_4_kvantovye_javlenija.pdf",
    },
}
groups = catalog.get("groups")
if not isinstance(groups, list) or len(groups) != len(EXPECTED):
    raise SystemExit(f"Expected {len(EXPECTED)} groups, found {len(groups) if isinstance(groups, list) else 'invalid'}.")

seen_titles = set()
count = 0

for group in groups:
    title = group.get("title")
    if title in seen_titles or title not in EXPECTED:
        raise SystemExit(f"Unexpected or duplicate group: {title!r}")
    seen_titles.add(title)
    spec = EXPECTED[title]

    if group.get("exam") != spec["exam"] or group.get("subject") != spec["subject"]:
        raise SystemExit(f"Exam/subject metadata mismatch: {title!r}")
    if group.get("source_url") != spec["source"]:
        raise SystemExit(f"Wrong navigator PDF source: {title!r}")

    pdf = urlparse(group.get("source_url", ""))
    if pdf.scheme != "https" or pdf.hostname != "doc.fipi.ru" or not pdf.path.lower().endswith(".pdf"):
        raise SystemExit(f"Navigator must be an official FIPI PDF: {group.get('source_url')!r}")
    expected_path_marker = "/navigator-ege/2026/" if spec["exam"] == "ЕГЭ" else "/navigator-oge/"
    if expected_path_marker not in pdf.path:
        raise SystemExit(f"Wrong navigator exam/year path: {group.get('source_url')!r}")

    links = group.get("links")
    if not isinstance(links, list) or not links:
        raise SystemExit(f"Group has no direct links: {title!r}")

    actual_ids = []
    local_urls = set()
    for item in links:
        url = item.get("url", "")
        parsed = urlparse(url)
        query = parse_qs(parsed.query)
        expected_host = "ege.fipi.ru" if spec["exam"] == "ЕГЭ" else "oge.fipi.ru"
        other_parameter = "qid" if spec["parameter"] == "zid" else "zid"
        if (
            parsed.scheme != "https"
            or parsed.hostname != expected_host
            or parsed.path != "/bank/index.php"
            or query.get("proj") != [spec["project"]]
            or query.get(spec["parameter"]) is None
            or query.get(other_parameter)
        ):
            raise SystemExit(f"Direct bank URL has the wrong host/project/ID type: {url!r}")
        if url in local_urls:
            raise SystemExit(f"Duplicate URL inside group {title!r}: {url}")
        local_urls.add(url)
        actual_ids.append(query[spec["parameter"]][0])
        count += 1

    if actual_ids != spec["ids"]:
        raise SystemExit(f"QID/ZID list differs from official navigator for {title!r}")

if seen_titles != set(EXPECTED):
    raise SystemExit("One or more expected FIPI groups are missing.")

if count != 391:
    raise SystemExit(f"Expected 391 direct links, found {count}.")

required_sources = {
    "ege_english_reading",
    "ege_english_speaking",
    "ege_math_basic_algebra",
    "ege_math_profile_equations",
    "oge_math_triangles",
    "oge_russian_syntax",
    "oge_russian_language_norms",
    "ege_russian_speech",
    "oge_physics_mechanics",
    "oge_physics_thermal",
    "oge_physics_quantum",
}
available = sources.get("official_navigators_2026", {})
missing = sorted(required_sources - set(available))
if missing:
    raise SystemExit(f"Missing official navigator references: {missing}")
for key in required_sources:
    ref = urlparse(available[key])
    if ref.scheme != "https" or ref.hostname != "doc.fipi.ru" or not ref.path.lower().endswith(".pdf"):
        raise SystemExit(f"Invalid official navigator reference: {key}")

print(f"FIPI direct links OK: {count} links in {len(groups)} groups.")
print(f"Source registry date: {sources.get('checked')}")
