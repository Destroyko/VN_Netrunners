extends Node
## Идущий диалог и очередь (docs/tech/dialogue-format.md). Запросы — эффектом `start_dialogue`,
## окно — `DialogueOverlay`: оно показывает `current` и зовёт `advance()` / `choose()`.
## Пока идёт диалог, время стоит (`Clock.pause("dialog")`, gameplay/time.md).
##
## Сейв посреди диалога (tech/dialogue-format.md): после каждого шага снимок — в переменную
## `dialogue.current` состояния игры, сейв уносит его сам; после загрузки разговор открывается на том
## же узле. Загрузка и выход в меню закрывают прежний разговор «молча»: `dialogue_ended` не
## звучит — иначе засчиталась бы цель «поговорить» из разговора, который не закончен.

const PAUSE_REASON: String = "dialog"
const VAR_SAVED: String = "dialogue.current"

var current: DialogueRun = null
var _queue: PackedStringArray = []


func _ready() -> void:
	EventBus.game_loaded.connect(func(_slot: String) -> void: restore_saved())


func is_active() -> bool:
	return current != null


## Разговор идёт или следующий из очереди начнётся сразу (тема после приветствия). На
## `dialogue_ended` отличает настоящий конец от стыка: на стыке окно, спрайт и кадр остаются на месте.
func is_continuing() -> bool:
	return current != null or not _queue.is_empty()


## Начать диалог или поставить в очередь, если идёт другой. Нет в данных — false.
func request(dialogue_id: String) -> bool:
	if not DialogueRun.exists(dialogue_id):
		push_error("DialogueManager: нет диалога %s" % dialogue_id)
		return false
	if current != null:
		_queue.append(dialogue_id)
		return true
	_start(dialogue_id)
	return true


func advance() -> void:
	if current == null:
		return
	current.advance()
	_after_step()


## Ввести текст в узел `input`. "" — принято, иначе причина для игрока (окно её показывает).
func submit(text: String) -> String:
	if current == null:
		return ""
	var error: String = current.submit(text)
	if error.is_empty():
		_after_step()
	return error


func choose(index: int) -> bool:
	if current == null:
		return false
	var ok: bool = current.choose(index)
	_after_step()
	return ok


# --- Режиссёр (инструмент разработчика, tech/dialogue-format.md) --------------------------

## Открыть диалог в режиссёре: прогон без последствий, сбоку — позы и эмоции.
func direct(dialogue_id: String) -> bool:
	if not DialogueRun.exists(dialogue_id):
		return false
	clear()
	current = DialogueRun.begin(dialogue_id, true)
	if current == null:
		return false
	Clock.pause(PAUSE_REASON)
	EventBus.dialogue_started.emit(dialogue_id)
	_after_step()
	return true


func is_directing() -> bool:
	return current != null and current.directing


func back() -> void:
	if current != null and current.back():
		_after_step()


## Поза и эмоция текущей реплики — в узел и в файл диалога. "" или причина отказа.
func direct_look(pose: String, emotion: String) -> String:
	if not is_directing() or current.stage.is_empty():
		return "некого ставить в кадр"
	var path: String = DialogueDirector.file_of(current.id)
	if path.is_empty():
		return "не нашёл файл диалога %s" % current.id
	var inherited: Dictionary = current.inherited_look()
	for pair: Array in [["pose", pose], ["emotion", emotion]]:
		var error: String = DialogueDirector.write_field(path, current.node_id, str(pair[0]), str(pair[1]), str(inherited[pair[0]]))
		if not error.is_empty():
			return error
		current.set_look(str(pair[0]), str(pair[1]))
	EventBus.dialogue_node_changed.emit(current.id, current.node_id)
	return ""


## Сбросить всё (новая игра, загрузка): окно закроется, время пойдёт.
func clear() -> void:
	_queue.clear()
	if current != null:
		var finished_id: String = current.id
		current = null
		Clock.resume(PAUSE_REASON)
		_remember()
		EventBus.dialogue_ended.emit(finished_id)


## Закрыть разговор без «закончился» (выход в меню, загрузка): окно прячется, цели не засчитываются.
func drop() -> void:
	_queue.clear()
	if current == null:
		return
	var dropped_id: String = current.id
	current = null
	Clock.resume(PAUSE_REASON)
	EventBus.dialogue_dropped.emit(dropped_id)


## После загрузки: был разговор в сейве — открыть его там же. Диалога или узла больше нет — нет и
## разговора (снимок стирается).
func restore_saved() -> void:
	var saved: Dictionary = GameState.get_var_or(VAR_SAVED, {}) as Dictionary
	drop()
	if saved.is_empty():
		return
	current = DialogueRun.resume(saved)
	if current == null:
		GameState.set_var(VAR_SAVED, {})
		return
	for queued: Variant in saved.get("queue", []) as Array:
		_queue.append(str(queued))
	Clock.pause(PAUSE_REASON)
	EventBus.dialogue_started.emit(current.id)
	EventBus.dialogue_node_changed.emit(current.id, current.node_id)


## Снимок идущего разговора — в состояние игры (режиссёр не в счёт: он ничего не меняет).
func _remember() -> void:
	if current != null and current.directing:
		return
	var saved: Dictionary = {}
	if current != null:
		saved = current.snapshot()
		saved["queue"] = Array(_queue)
	GameState.set_var(VAR_SAVED, saved)


func _start(dialogue_id: String) -> void:
	current = DialogueRun.begin(dialogue_id)
	if current == null:
		return
	Clock.pause(PAUSE_REASON)
	EventBus.dialogue_started.emit(dialogue_id)
	_after_step()


func _after_step() -> void:
	if current == null:
		return
	if not current.is_finished():
		_remember()
		EventBus.dialogue_node_changed.emit(current.id, current.node_id)
		return
	var finished_id: String = current.id
	current = null
	Clock.resume(PAUSE_REASON)
	_remember()
	EventBus.dialogue_ended.emit(finished_id)
	# Конец разговора мог сам начать следующий (этап квеста) — тогда очередь ждёт его конца.
	if current == null and not _queue.is_empty():
		var next_id: String = _queue[0]
		_queue.remove_at(0)
		_start(next_id)
