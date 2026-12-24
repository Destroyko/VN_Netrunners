class_name GameEnding
extends RefCounted
## Конец игры посреди сюжета (эффект `end_game`, docs/tech/quest-format.md): через паузу начинается
## последний диалог, после него — главное меню. Что случилось, рассказывают данные.
##
## Пока конец наступает, сохранить нельзя (`SaveSystem.block_reason`): иначе автосейв запер бы
## «Продолжить» в проигранной игре. Состояние — переменная `game.ending`: id последнего диалога.

const VAR_ENDING: String = "game.ending"


## {"dialogue": "dlg_x", "after_minutes": 2} — пауза в игровых минутах, чтобы дочитать происходящее.
static func begin(spec: Dictionary) -> bool:
	var dialogue: String = str(spec.get("dialogue", ""))
	if is_running() or not DialogueRun.exists(dialogue):
		return false
	GameState.set_var(VAR_ENDING, dialogue)
	var minutes: int = int(spec.get("after_minutes", 0))
	# Без паузы — сразу: очередь ждала бы следующей игровой минуты.
	if minutes <= 0:
		return DialogueManager.request(dialogue)
	return Schedule.add({"delay_minutes": minutes, "effects": [{"start_dialogue": dialogue}]})


static func is_running() -> bool:
	return not str(GameState.get_var_or(VAR_ENDING, "")).is_empty()


## Этот диалог — последний: после него игра закончена.
static func ends_with(dialogue_id: String) -> bool:
	return is_running() and str(GameState.get_var_or(VAR_ENDING, "")) == dialogue_id
