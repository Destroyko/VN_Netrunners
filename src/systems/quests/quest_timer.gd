class_name QuestTimer
extends RefCounted
## Обратный отсчёт этапа квеста (docs/tech/quest-format.md, «Срочная цель»): у этапа есть
## `time_limit`, вышло время — переход, описанный там же. Считает **реальные** секунды: игрок
## видит «00:30» и у него ровно 30 секунд, что бы он ни набирал. Часы игры на паузе (разговор,
## меню) — отсчёт стоит.
##
## Это не трейс: тот живёт на узле, идёт в игровых минутах и о квестах не знает.
##
## Состояние — в записи квеста: timer = {stage, left, hold}. `hold` — секунды, пока отсчёт стоит на
## полном времени: игрок успевает прочитать, что случилось. Секунды приносит `StoryEngine`.

const KEY: String = "timer"
const DEFAULT_NOTICE_SECONDS: float = 3.0


## Начался этап: завести отсчёт или убрать прежний.
static func start(entry: Dictionary, stage: Dictionary) -> void:
	entry.erase(KEY)
	if not stage.has("time_limit"):
		return
	entry[KEY] = {
		"stage": str(stage["id"]),
		"left": float((stage["time_limit"] as Dictionary).get("seconds", 0)),
		"hold": notice_seconds(),
	}


## Сколько секунд осталось; -1 — отсчёта нет. Этап переставили мимо правил (консоль F1) — старый
## отсчёт не считается.
static func left(id: String) -> float:
	if not Quests.is_active(id):
		return -1.0
	var timer: Dictionary = GameState.quest_entry(id).get(KEY, {}) as Dictionary
	if timer.is_empty() or str(timer["stage"]) != GameState.get_quest_stage(id):
		return -1.0
	return float(timer["left"])


static func is_running(id: String) -> bool:
	return left(id) >= 0.0


## Последний отсчёт квеста дошёл до конца (квест мог на этом закончиться).
static func ran_out(id: String) -> bool:
	var timer: Dictionary = GameState.quest_entry(id).get(KEY, {}) as Dictionary
	return not timer.is_empty() and float(timer["left"]) <= 0.0


static func any_running() -> bool:
	return Quests.active().any(is_running)


## Прошло `seconds` реального времени. `skip_hold` — время промотали (сон): задержки на чтение нет.
static func tick(seconds: float, skip_hold: bool = false) -> void:
	for id: String in Quests.active():
		if not is_running(id):
			continue
		var timer: Dictionary = GameState.quest_entry(id)[KEY] as Dictionary
		var spent: float = seconds
		if not skip_hold:
			var held: float = minf(float(timer["hold"]), spent)
			timer["hold"] = float(timer["hold"]) - held
			spent -= held
		timer["left"] = maxf(0.0, float(timer["left"]) - spent)
		if float(timer["left"]) <= 0.0:
			Quests.time_out(id)


## Секунды для игрока: «00:30». Вверх — пока время есть, нуля на экране нет.
static func text(seconds: float) -> String:
	var whole: int = ceili(maxf(0.0, seconds))
	return "%02d:%02d" % [whole / 60, whole % 60]


static func notice_seconds() -> float:
	return float((DataLoader.balance().get("story", {}) as Dictionary).get("notice_seconds", DEFAULT_NOTICE_SECONDS))
