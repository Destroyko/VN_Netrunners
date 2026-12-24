"""Сверка реплик в игре с эталоном: docs/story/script/*.md против data/dialogues и data/triggers.

Сообщения мессенджера, которые шлёт диалог (`send_text`), сверяются вместе с ним.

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
    for path in sorted((ROOT / "data/dialogues").glob("*.json")) + sorted((ROOT / "data/triggers").glob("*.json")):
        data = json.loads(path.read_text(encoding="utf-8"))
        if "sources" not in data:
            continue
        sources.update(data["sources"])
        if data.get("block"):
            game["hero", True, data["block"]] += 1
        for node in data.get("nodes", {}).values():
            effects = node.get("effects", [])
            # Отложенная отправка лежит внутри schedule.
            for effect in effects + [e for s in effects if "schedule" in s for e in s["schedule"]["effects"]]:
                if "send_text" in effect:
                    message = effect["send_text"]
                    message = message["id"] if isinstance(message, dict) else message
                    sent = json.loads((ROOT / "data/messages" / (message + ".json")).read_text(encoding="utf-8"))
                    game[sent["from"], False, sent["text"]] += 1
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
