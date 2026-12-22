extends Node
## Автосейв (docs/tech/architecture.md, «Сохранения»): каждое начало нового дня игры, пока идёт
## игра (`Clock.running`) — тесты и отладочные сцены двигают часы без автосейва. Логики нет:
## сохраняет `SaveSystem`.

## Выключатель автосейва (настройка на будущее; тесты сейвов включают его явно).
var autosave_enabled: bool = true


func _ready() -> void:
	EventBus.day_started.connect(_on_day_started)
	_connect_ends()


func _on_day_started(_day: int) -> void:
	if not autosave_enabled or not Clock.running:
		return
	# Начало дня приходит посреди хода часов (сон, промотка): пишем в конце кадра, когда всё,
	# что слушает смену дня, уже отработало.
	call_deferred("autosave")


## Автосейв ждёт, пока сохранить нельзя (полоска программы — ISS-003, отсчёт срочной цели), и пишет
## сразу после.
var _waiting: bool = false


func _connect_ends() -> void:
	# Чем кончается каждая из причин: полоска — дошла или брошена, отсчёт — сменился этап или исход.
	Clock.fast_forward_finished.connect(_retry)
	Clock.fast_forward_dropped.connect(_retry)
	EventBus.quest_stage_changed.connect(_retry.unbind(2))
	EventBus.quest_completed.connect(_retry.unbind(2))
	# Другая игра: ждать нечего, иначе прежнее ожидание записало бы её поверх автосейва.
	EventBus.game_started.connect(func() -> void: _waiting = false)
	EventBus.game_loaded.connect(func(_slot: String) -> void: _waiting = false)


func autosave() -> String:
	if not SaveSystem.can_save():
		_waiting = true
		return SaveSystem.block_reason()
	var error: String = SaveSystem.save(SaveSystem.SLOT_AUTO)
	if not error.is_empty():
		push_warning("Автосейв: " + error)
	return error


## Причина ждать могла кончиться; осталась другая — `autosave` снова встанет в ожидание.
func _retry() -> void:
	if not _waiting:
		return
	_waiting = false
	# Конец кадра: итог программы или квеста и всё, что от него зависит, уже применились.
	call_deferred("autosave")
