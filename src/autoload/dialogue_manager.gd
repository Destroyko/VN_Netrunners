extends Node
## Идущий диалог и очередь (docs/tech/dialogue-format.md). Запросы — эффектом `start_dialogue`,
## окно — `DialogueOverlay`: оно показывает `current` и зовёт `advance()` / `choose()`.
## Пока идёт диалог, время стоит (`Clock.pause("dialog")`, gameplay/time.md).

const PAUSE_REASON: String = "dialog"

var current: DialogueRun = null
var _queue: PackedStringArray = []


func is_active() -> bool:
	return current != null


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
		EventBus.dialogue_ended.emit(finished_id)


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
		EventBus.dialogue_node_changed.emit(current.id, current.node_id)
		return
	var finished_id: String = current.id
	current = null
	Clock.resume(PAUSE_REASON)
	EventBus.dialogue_ended.emit(finished_id)
	if not _queue.is_empty():
		var next_id: String = _queue[0]
		_queue.remove_at(0)
		_start(next_id)
