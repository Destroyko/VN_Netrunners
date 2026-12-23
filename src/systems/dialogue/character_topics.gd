class_name CharacterTopics
extends RefCounted
## Темы разговора с персонажем (docs/tech/dialogue-format.md, «Взаимодействие с персонажами»):
## клик по персонажу — его разговор (`talk`: приветствие и список тем, доступных сейчас, последним —
## «Ничего»). Тема — диалог + условия, когда она видна,
## + `once` (одноразовая), `direct` (клик начинает её сразу). Квест открывает нужную тему флагом; цель `talk` закрывается, когда
## диалог темы кончился.
##
## Данные — `data/characters.json`, у персонажа поле `topics`:
##   [{"id": "run", "title": "О совместной пробежке", "dialogue": "dlg_x",
##     "requires": [{"flag": "quest.x.ask_run"}], "once": true}]
## Список тем в окно диалога подставляет узел с полем `topics` (`DialogueRun.choices`).

## Использованная одноразовая тема: `topic_used.<персонаж>.<тема>` (сейв помнит).
const VAR_USED_PREFIX: String = "topic_used."


static func all(character: String) -> Array:
	return (DataLoader.characters().get(character, {}) as Dictionary).get("topics", []) as Array


## Начать разговор по клику: диалог из поля `talk`. Нет такого — false, персонаж не разговаривает.
## Видна тема с `direct` — сразу она, без приветствия и списка: сюжетная сцена, где выбирать не из чего.
static func talk(character: String) -> bool:
	for topic: Dictionary in available(character):
		if bool(topic.get("direct", false)):
			return choose(character, str(topic["id"]))
	var dialogue: String = str((DataLoader.characters().get(character, {}) as Dictionary).get("talk", ""))
	return not dialogue.is_empty() and DialogueManager.request(dialogue)


## Темы, которые видны сейчас: условия выполнены, одноразовая ещё не использована.
static func available(character: String) -> Array:
	var shown: Array = []
	for topic: Dictionary in all(character):
		if bool(topic.get("once", false)) and is_used(character, str(topic["id"])):
			continue
		if not Conditions.check_all(topic.get("requires", []) as Array):
			continue
		shown.append(topic)
	return shown


static func is_used(character: String, topic_id: String) -> bool:
	return bool(GameState.get_var_or("%s%s.%s" % [VAR_USED_PREFIX, character, topic_id], false))


## Выбрать тему: начать её диалог, одноразовую — отметить. Темы нет или она сейчас не видна — false.
static func choose(character: String, topic_id: String) -> bool:
	for topic: Dictionary in available(character):
		if str(topic["id"]) != topic_id:
			continue
		if bool(topic.get("once", false)):
			GameState.set_var("%s%s.%s" % [VAR_USED_PREFIX, character, topic_id], true)
		Effects.apply({"start_dialogue": str(topic["dialogue"])})
		return true
	return false
