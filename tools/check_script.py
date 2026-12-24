"""Сверка реплик в игре с эталоном: docs/story/script/*.md против data/dialogues и data/triggers.

Сообщения мессенджера с полем `sources` сверяются так же.

Эталон — md (AGENTS.md, «Как текст попадает в игру»). Диалог и триггер с репликой называют свои файлы
в поле `sources`; скрипт сравнивает кто говорит и что говорит в обе стороны. Реплики, которых в сцене
намеренно нет (заглушки звука), — узлы без `speaker`, они не сверяются.

Запуск: python tools/check_script.py — код возврата 1, если есть расхождения.
"""
import collections
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "docs/story/script"
WHO = {"ГЕРОЙ": "hero", "ДЖЕЙН": "roommate", "МАМА": "mother", "ХОЗЯИН": "landlord"}
LINE = re.compile(r"(%s)(?: \(([^)]*)\))?: (.+)$" % "|".join(WHO))


def script_lines(name):
    text = (SCRIPT / name).read_text(encoding="utf-8").split("\n## Заметки к вычитке")[0]
    for block in re.split(r"\n\s*\n", text):
        found = LINE.match(" ".join(block.strip().split("\n")))
        if found:
            yield WHO[found[1]], found[2] == "мысли", found[3]


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    game, sources = collections.Counter(), set()
    paths = [p for folder in ("dialogues", "triggers", "messages") for p in sorted((ROOT / "data" / folder).glob("*.json"))]
    for path in paths:
        data = json.loads(path.read_text(encoding="utf-8"))
        if "sources" not in data:
            continue
        sources.update(data["sources"])
        if data.get("block"):
            game["hero", True, data["block"]] += 1
        if path.parent.name == "messages":
            game[data["from"], False, data["text"]] += 1
        for node in data.get("nodes", {}).values():
            # _twin — та же реплика ещё раз, для другой ветки (поле ввода имени под ней).
            if "speaker" in node and "text" in node and "_twin" not in node:
                game[node["speaker"], bool(node.get("thought")), " ".join(node["text"].split())] += 1
    script = collections.Counter(line for name in sorted(sources) for line in script_lines(name))
    for title, extra in (("Есть в сценарии, нет в игре", script - game), ("Есть в игре, нет в сценарии", game - script)):
        for who, thought, text in extra.elements():
            print("%s: %s%s: %s" % (title, who, " (мысли)" if thought else "", text))
    if script == game:
        print("Совпадает: %d реплик, файлов сценария: %d." % (sum(game.values()), len(sources)))
    return 0 if script == game else 1


if __name__ == "__main__":
    sys.exit(main())
