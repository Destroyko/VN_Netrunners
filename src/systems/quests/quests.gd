class_name Quests
extends RefCounted
## Исполнитель квестов из JSON (docs/tech/quest-format.md): старт, этапы по порядку, цели по
## событиям шины, необязательные цели с бонусом, выбор, срок и исходы.
##
## Чистые правила без сцен. События приносит двигатель сюжета (`StoryQueue`,
## docs/tech/story-engine.md): обновление квеста не прерывается — события, посланные эффектами,
## ждут в очереди. Квест
## начинается эффектом `unlock_quest` (триггер, ответ на письмо, другой квест), выбор делается
## эффектом `quest_choice` — обычно из ответа на письмо. Так почта и квесты не знают друг о
## друге: связывают их данные.
##
## Цель может смениться посреди этапа: `interrupts` этапа переводят квест на другой этап по событию
## шины, `time_limit` — когда вышло время (`QuestTimer`), `next` — куда идти после этапа вместо
## следующего по порядку.
##
## Состояние — `GameState.quest_entry(id)`: {stage, started_day, done: {ключ цели: true},
## completed, outcome, timer}. Ключ цели — "o<номер>" для обязательных и "p<номер>" для необязательных.

const OUTCOME_DONE: String = "done"
const OUTCOME_EXPIRED: String = "expired"
## Провал: задача молча пропадает с экрана, квест-родитель проваливается вместе с мини-квестом.
const OUTCOME_FAILED: String = "failed"


## Определение квеста. У экземпляра шаблона (`<шаблон>#<номер>`) — данные шаблона с подставленными
## параметрами экземпляра (`QuestTemplates`).
static func definition(id: String) -> Dictionary:
	if not QuestTemplates.is_instance(id):
		return DataLoader.quests().get(id, {}) as Dictionary
	var raw: Dictionary = DataLoader.quests().get(QuestTemplates.template_of(id), {}) as Dictionary
	var params: Dictionary = {}
	if GameState.is_quest_started(id):
		params = GameState.quest_entry(id).get("params", {}) as Dictionary
	return QuestTemplates.substitute(raw, params) as Dictionary


static func is_active(id: String) -> bool:
	return GameState.is_quest_started(id) and not GameState.is_quest_completed(id)


static func active() -> Array:
	return GameState.quest_ids().filter(func(id: String) -> bool: return is_active(id))


## Начать квест. Нет в данных, уже начат или не выполнены `requires` — false. Шаблон начинается
## новым экземпляром (параметры — из `from` / `sample`; передать свои — `start_instance`).
static func start(id: String) -> bool:
	var def: Dictionary = definition(id)
	if def.is_empty():
		push_error("Quests: нет квеста в data/quests: %s" % id)
		return false
	if QuestTemplates.is_template(def):
		return not start_instance(id, {}).is_empty()
	if GameState.is_quest_started(id) or not Conditions.check_all(def.get("requires", []) as Array):
		return false
	return _begin(id, def)


## Новый экземпляр шаблона с параметрами (`{"node": "node_x"}`); недостающие — из `from`.
## Возвращает id экземпляра или "", если не начался (не шаблон, не выполнены `requires`).
static func start_instance(template: String, given: Dictionary) -> String:
	var raw: Dictionary = DataLoader.quests().get(template, {}) as Dictionary
	if not QuestTemplates.is_template(raw):
		push_error("Quests: %s — не шаблон квеста" % template)
		return ""
	var params: Dictionary = QuestTemplates.pick_params(raw, given)
	var def: Dictionary = QuestTemplates.substitute(raw, params) as Dictionary
	if not Conditions.check_all(def.get("requires", []) as Array):
		return ""
	var id: String = QuestTemplates.next_id(template)
	var entry: Dictionary = GameState.quest_entry(id)
	entry["template"] = template
	entry["params"] = params
	return id if _begin(id, def) else ""


static func _begin(id: String, def: Dictionary) -> bool:
	var stages: Array = def.get("stages", []) as Array
	if stages.is_empty():
		return false
	StoryQueue.hold()
	var entry: Dictionary = GameState.quest_entry(id)
	entry["started_day"] = GameState.day
	_enter_stage(id, str((stages[0] as Dictionary)["id"]))
	StoryQueue.release()
	return true


## Отказ от квеста (docs/tech/story-engine.md) — защита от софтлока: прогресс сбрасывается, квест
## начинается заново с первого этапа. Применённые эффекты не откатываются. `"abandon": false` в
## данных — отказаться нельзя.
static func abandon(id: String) -> bool:
	if not is_active(id) or not bool(definition(id).get("abandon", true)):
		return false
	# Отказ посреди отсчёта был бы способом сбежать от него.
	if QuestTimer.is_running(id):
		return false
	var stages: Array = definition(id).get("stages", []) as Array
	StoryQueue.hold()
	var entry: Dictionary = GameState.quest_entry(id)
	entry["started_day"] = GameState.day
	_enter_stage(id, str((stages[0] as Dictionary)["id"]))
	EventBus.quest_abandoned.emit(id)
	StoryQueue.release()
	return true


## Последний день срока (включительно): получен в день N, срок 3 — успеть до конца дня N+3.
static func due_day(id: String) -> int:
	var def: Dictionary = definition(id)
	if not def.has("deadline_days"):
		return 0
	return int(GameState.quest_entry(id).get("started_day", GameState.day)) + int(def["deadline_days"])


static func current_stage(id: String) -> Dictionary:
	return _stage_def(id, GameState.get_quest_stage(id))


static func _stage_def(id: String, stage_id: String) -> Dictionary:
	for stage: Dictionary in definition(id).get("stages", []) as Array:
		if str(stage["id"]) == stage_id:
			return stage
	return {}


## Чекпоинты текущего этапа, как их видит игрок: [{key, objective, done, optional}].
## Скрытая цель (`"hidden": true`, только среди необязательных) появляется в списке лишь после
## выполнения — так игрок узнаёт, что в игре бывают этапы, о которых не говорят заранее
## (разработчик, 17.11.2026). Окна журнала пока нет — это его данные.
static func visible_objectives(id: String) -> Array:
	var stage: Dictionary = current_stage(id)
	var shown: Array = []
	for pair: Array in [["o", stage.get("objectives", []), false], ["p", stage.get("optional", []), true]]:
		var list: Array = pair[1] as Array
		for i: int in list.size():
			var key: String = "%s%d" % [pair[0], i]
			var objective: Dictionary = list[i]
			var done: bool = is_done(id, key)
			if bool(objective.get("hidden", false)) and not done:
				continue
			shown.append({"key": key, "objective": objective, "done": done, "optional": bool(pair[2])})
	return shown


static func is_done(id: String, key: String) -> bool:
	return bool((GameState.quest_entry(id).get("done", {}) as Dictionary).get(key, false))


## Случилось событие шины — закрыть подходящие цели у всех активных квестов.
static func on_event(event: Dictionary) -> void:
	for id: String in active():
		_progress(id, event)


## Начался день: сроки. Истёк — исход `expired`.
static func on_day_started(day: int) -> void:
	for id: String in active():
		var due: int = due_day(id)
		if due > 0 and day > due:
			finish(id, OUTCOME_EXPIRED)


## Время этапа вышло (`QuestTimer`): переход из `time_limit`.
static func time_out(id: String) -> void:
	var limit: Dictionary = current_stage(id).get("time_limit", {}) as Dictionary
	if not is_active(id) or limit.is_empty():
		return
	SessionLog.write("story", Loc.t("время этапа вышло: %s") % id)
	StoryQueue.hold()
	_go(id, limit)
	StoryQueue.release()


## События шины, по которым этапы прерываются: на них подписывается `StoryEngine`.
static func interrupt_events() -> PackedStringArray:
	var names: PackedStringArray = []
	for def: Dictionary in DataLoader.quests().values():
		for stage: Dictionary in def.get("stages", []) as Array:
			for rule: Dictionary in stage.get("interrupts", []) as Array:
				var on: String = str(rule.get("on", ""))
				if not on.is_empty() and not names.has(on):
					names.append(on)
	return names


## Выбор игрока на текущем этапе (эффект `quest_choice`). Чужой этап, нет такого выбора или не
## выполнены его `requires` — false.
static func choose(id: String, choice_id: String) -> bool:
	if not is_active(id):
		return false
	for choice: Dictionary in current_stage(id).get("choices", []) as Array:
		if str(choice.get("id", "")) != choice_id:
			continue
		if not Conditions.check_all(choice.get("requires", []) as Array):
			return false
		StoryQueue.hold()
		Effects.apply_all(choice.get("effects", []) as Array, id)
		if choice.has("outcome"):
			finish(id, str(choice["outcome"]))
		else:
			_next_stage(id)
		StoryQueue.release()
		return true
	return false


## Закончить квест исходом: сначала отметить (повторный `finish` ничего не делает — ISS-011),
## потом его эффекты и новости-последствия.
static func finish(id: String, outcome: String) -> void:
	if not is_active(id):
		return
	StoryQueue.hold()
	GameState.set_quest_completed(id, outcome)
	if outcome == OUTCOME_FAILED and definition(id).has("parent"):
		finish(str(definition(id)["parent"]), OUTCOME_FAILED)
	var result: Dictionary = (definition(id).get("outcomes", {}) as Dictionary).get(outcome, {}) as Dictionary
	Effects.apply_all(result.get("effects", []) as Array)
	for news: Dictionary in result.get("news", []) as Array:
		Effects.apply({"schedule_news": news})
	StoryQueue.release()


# --- Внутреннее -----------------------------------------------------------------

static func _enter_stage(id: String, stage_id: String) -> void:
	var entry: Dictionary = GameState.quest_entry(id)
	entry["done"] = {}
	# День начала этапа: от него считается «дождаться утра». За полночь — ещё прошлый день.
	entry["stage_day"] = Clock.waking_day()
	# До смены этапа: кто слушает `quest_stage_changed`, уже видит отсчёт.
	QuestTimer.start(entry, _stage_def(id, stage_id))
	GameState.set_quest_stage(id, stage_id)
	var stage: Dictionary = current_stage(id)
	Effects.apply_all(stage.get("effects", []) as Array, id)
	# Цели «по состоянию» могли быть выполнены заранее (файл уже лежит у героя).
	_progress(id, {})


static func _progress(id: String, event: Dictionary) -> void:
	var stage: Dictionary = current_stage(id)
	if stage.is_empty():
		return
	StoryQueue.hold()
	_progress_stage(id, stage, event)
	StoryQueue.release()


static func _progress_stage(id: String, stage: Dictionary, event: Dictionary) -> void:
	var stage_id: String = str(stage["id"])
	var done: Dictionary = GameState.quest_entry(id).get("done", {}) as Dictionary
	_mark(id, stage.get("optional", []) as Array, "p", event, done, true)
	_mark(id, stage.get("objectives", []) as Array, "o", event, done, false)
	GameState.quest_entry(id)["done"] = done
	# Цель могла закончить квест (эффект on_done) или сменить этап — тогда дальше не идём.
	if not is_active(id) or GameState.get_quest_stage(id) != stage_id:
		return
	# Прерывание важнее завершения: последнее действие этапа может само вызвать смену цели.
	if _interrupt(id, stage, event):
		return
	if _stage_complete(stage, done):
		_next_stage(id)


## Сменить цель, если событие подходит под одно из `interrupts` этапа (первое по порядку).
static func _interrupt(id: String, stage: Dictionary, event: Dictionary) -> bool:
	if event.is_empty():
		return false
	for rule: Dictionary in stage.get("interrupts", []) as Array:
		if str(rule.get("on", "")) != str(event.get("event", "")):
			continue
		if not Triggers.args_match(rule.get("match", {}) as Dictionary, event):
			continue
		if not Conditions.check_all(rule.get("requires", []) as Array):
			continue
		SessionLog.write("story", Loc.t("цель сменилась: %s") % id)
		Effects.apply_all(rule.get("effects", []) as Array, id)
		_go(id, rule)
		EventBus.quest_interrupted.emit(id)
		return true
	return false


## Переход из данных: `{"to": "этап"}` или `{"outcome": "исход"}`.
static func _go(id: String, transition: Dictionary) -> void:
	if transition.has("outcome"):
		finish(id, str(transition["outcome"]))
	else:
		_enter_stage(id, str(transition.get("to", "")))


static func _mark(id: String, list: Array, prefix: String, event: Dictionary, done: Dictionary, optional: bool) -> void:
	for i: int in list.size():
		var key: String = "%s%d" % [prefix, i]
		if done.has(key):
			continue
		var objective: Dictionary = list[i]
		var stage_day: int = int(GameState.quest_entry(id).get("stage_day", GameState.day))
		var hit: bool = QuestObjectives.satisfied(objective, stage_day) if QuestObjectives.is_state_objective(objective) \
			else (not event.is_empty() and QuestObjectives.matches(objective, event))
		if not hit:
			continue
		done[key] = true
		EventBus.quest_objective_done.emit(id, key, optional)
		Effects.apply_all(objective.get("on_done", []) as Array, id)


## Этап закрыт, когда выполнены все обязательные цели и в нём нет выбора (выбор ждёт игрока).
static func _stage_complete(stage: Dictionary, done: Dictionary) -> bool:
	if not (stage.get("choices", []) as Array).is_empty():
		return false
	var objectives: Array = stage.get("objectives", []) as Array
	for i: int in objectives.size():
		if not done.has("o%d" % i):
			return false
	return true


static func _next_stage(id: String) -> void:
	var next: Dictionary = current_stage(id).get("next", {}) as Dictionary
	if not next.is_empty():
		_go(id, next)
		return
	var stages: Array = definition(id).get("stages", []) as Array
	var current: String = GameState.get_quest_stage(id)
	for i: int in stages.size():
		if str((stages[i] as Dictionary)["id"]) == current:
			if i + 1 < stages.size():
				_enter_stage(id, str((stages[i + 1] as Dictionary)["id"]))
			else:
				finish(id, OUTCOME_DONE)
			return
