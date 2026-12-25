class_name PlayTime
extends Node
## Сколько настоящего времени занял проход (docs/tech/testing.md, «Время прохода»). Инструмент разработки,
## игроку не виден; живёт внутри `SessionLog`. На меню паузы и в главном меню счёт стоит.
##
## Секунды по игровым дням лежат в `GameState`, поэтому загрузка возвращает и их: переигранный день считается один
## раз, последней попыткой. Всё сыгранное вместе с повторами — в журнале («за запуск»).

const VAR_DAYS: String = "play_time.days"
## Как часто писать итог в журнал, пока игра идёт: закрыли окно без сохранения — потеряется не больше.
const REPORT_SECONDS: float = 60.0

var sink: Callable
## Всё сыгранное с запуска игры, с повторами.
var session: float = 0.0

var _last_ms: int = 0
var _counting: bool = false
var _since_report: float = 0.0
## Итог до загрузки или новой игры: к моменту их событий состояние уже другое.
var _shown: String = "0:00"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_last_ms = Time.get_ticks_msec()
	EventBus.game_loaded.connect(func(_slot: String) -> void: _replaced("загрузка"))
	EventBus.game_started.connect(func() -> void: _replaced("новая игра"))


## Часы компьютера, а не `delta`: её растягивает `Engine.time_scale`.
func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_msec()
	tick((now - _last_ms) / 1000.0)
	_last_ms = now


func tick(seconds: float) -> void:
	var on: bool = Clock.running and not Clock.is_paused_by(PauseMenu.PAUSE_REASON)
	if on:
		session += seconds
		_since_report += seconds
		var days: Dictionary = _days()
		var key: String = str(GameState.day)
		# Меняем словарь на месте: `set_var` слал бы событие каждый кадр.
		days[key] = float(days.get(key, 0.0)) + seconds
		_shown = summary(days)
	if on != _counting or _since_report >= REPORT_SECONDS:
		_counting = on
		_since_report = 0.0
		_write("%s; %s; за запуск %s" % ["идёт" if on else "стоит", _shown, _clock(session)])


## «12:30 (день 1 — 8:10, день 2 — 4:20)».
static func summary(days: Dictionary) -> String:
	var total: float = 0.0
	var parts: PackedStringArray = []
	for day: String in days:
		total += float(days[day])
		parts.append("день %s — %s" % [day, _clock(float(days[day]))])
	return _clock(total) + (" (%s)" % ", ".join(parts) if not parts.is_empty() else "")


static func _clock(seconds: float) -> String:
	var whole: int = floori(seconds)
	return "%d:%02d" % [floori(whole / 60.0), whole % 60]


static func _days() -> Dictionary:
	if not GameState.has_var(VAR_DAYS):
		GameState.set_var(VAR_DAYS, {})
	return GameState.get_var_or(VAR_DAYS) as Dictionary


func _replaced(why: String) -> void:
	var before: String = _shown
	_shown = summary(GameState.get_var_or(VAR_DAYS, {}) as Dictionary)
	_write("%s: было %s, стало %s" % [why, before, _shown])


func _write(text: String) -> void:
	if sink.is_valid():
		sink.call(text)
