extends Node
## Автосейв (docs/tech/architecture.md, «Сохранения»): герой проснулся в новом дне — день записан. Первый
## день просит записать сюжет (эффект `autosave`). Пишем, пока идёт игра (`Clock.running`): тесты и отладочные
## сцены двигают часы без автосейва. Логики нет: сохраняет `SaveSystem`.

## Выключатель автосейва (настройка на будущее; тесты сейвов включают его явно).
var autosave_enabled: bool = true
## Писать и при стоящих часах — для сквозных тестов.
var always_on: bool = false


func _ready() -> void:
	EventBus.rested.connect(_on_rested)
	EventBus.autosave_requested.connect(_request)
	_connect_ends()


## Проснулся, в том числе после вырубания. Дневной сон уже записанный день не перезаписывает.
func _on_rested(mode: String, _minutes: int, _interrupted: String) -> void:
	if mode == Rest.MODE_SLEEP and not SaveSystem.is_day_saved():
		_request()


func _request() -> void:
	if not autosave_enabled or not (Clock.running or always_on):
		return
	# Конец кадра: всё, что слушает пробуждение (письма, утренний звонок), уже отработало.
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
	var error: String = SaveSystem.save_day()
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
