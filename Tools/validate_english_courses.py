#!/usr/bin/env python3
"""Validate the offline English courses for grades 7–11."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
for grade in range(7, 12):
    path = ROOT / f"App/Resources/english_{grade}.json"
    data = json.loads(path.read_text(encoding="utf-8"))
    if data.get("subject") != "english" or data.get("grade") != grade:
        raise SystemExit(f"Wrong course identity: {path}")
    topics = data.get("topics")
    if not isinstance(topics, list) or len(topics) != 4:
        raise SystemExit(f"Expected four topics for grade {grade}.")
    question_ids = set()
    for topic in topics:
        for key in ("id", "title", "icon", "summary", "questions", "article"):
            if not topic.get(key):
                raise SystemExit(f"Missing {key} in {path}: {topic.get('id')}")
        if len(topic["questions"]) != 4:
            raise SystemExit(f"Expected four questions in {topic['id']}.")
        for question in topic["questions"]:
            qid = question.get("id")
            options = question.get("options")
            answer = question.get("answer")
            if not qid or qid in question_ids:
                raise SystemExit(f"Missing or duplicate question id: {qid!r}")
            if not isinstance(options, list) or len(options) != 4:
                raise SystemExit(f"Question must have four options: {qid}")
            if not isinstance(answer, int) or answer not in range(len(options)):
                raise SystemExit(f"Invalid answer index: {qid}")
            if not question.get("explain"):
                raise SystemExit(f"Missing explanation: {qid}")
            question_ids.add(qid)
    if len(question_ids) != 16:
        raise SystemExit(f"Expected 16 questions in grade {grade}.")
    print(f"English {grade}: {len(topics)} topics, {len(question_ids)} quiz questions.")
print("English offline courses: OK")
