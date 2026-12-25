class_name AlarmApp
extends VBoxContainer
## Приложение «Будильник» (docs/gameplay/time.md, «Ждать и спать»): время пробуждения и «Спать»
## или «Подождать». Из телефона — «Подождать», где бы герой ни был; кровать даёт «Спать», скамейка —
## «Подождать», но силы тают медленнее. На кнопке видно, сколько пройдёт и до какого часа: случайный выбор не проскочит.
## Правил здесь нет: время проматывает `Rest`.

signal rested(mode: String)

## «Почитать книгу» — там же, где «Подождать» (skills.md, «Книги»): экран чтения открывает сцена.
const MODE_READ: String = "read"

var _hour: SpinBox
var _minute: SpinBox
var _sleep: Button
var _wait: Button
var _read: Button
var _sitting: bool = false


func _init() -> void:
	name = "AlarmApp"
	add_theme_constant_override("separation", 8)
	var row := HBoxContainer.new()
	row.name = "Alarm"
	add_child(row)
	var label := Label.new()
	label.text = Loc.t("Будильник:")
	row.add_child(label)
	_hour = SpinBox.new()
	_hour.name = "Hour"
	_hour.max_value = 23
	row.add_child(_hour)
	_minute = SpinBox.new()
	_minute.name = "Minute"
	_minute.max_value = 55
	_minute.step = Rest.ALARM_STEP
	row.add_child(_minute)
	_sleep = Button.new()
	_sleep.name = "Sleep"
	_sleep.pressed.connect(_rest.bind(Rest.MODE_SLEEP))
	add_child(_sleep)
	_wait = Button.new()
	_wait.name = "Wait"
	_wait.pressed.connect(_rest.bind(Rest.MODE_WAIT))
	add_child(_wait)
	_read = Button.new()
	_read.name = "Read"
	_read.text = Loc.t("Почитать книгу")
	_read.pressed.connect(func() -> void:
		rested.emit(MODE_READ)
		EventBus.reading_requested.emit())
	add_child(_read)
	_hour.value_changed.connect(func(_v: float) -> void: _refresh_labels())
	_minute.value_changed.connect(func(_v: float) -> void: _refresh_labels())
	set_modes([Rest.MODE_WAIT])


func _ready() -> void:
	# Телефон в руках, а часы идут: до будильника остаётся всё меньше.
	EventBus.time_advanced.connect(func(_now: int, _passed: int) -> void: _refresh_labels())


## Какие действия доступны; `sitting` — на скамейке. Время каждый раз ставится заново, прошлый выбор не помнится.
func set_modes(modes: PackedStringArray, sitting: bool = false) -> void:
	_sitting = sitting
	_sleep.visible = modes.has(Rest.MODE_SLEEP)
	_wait.visible = modes.has(Rest.MODE_WAIT)
	_read.visible = modes.has(MODE_READ)
	var alarm: int = Rest.suggested_alarm(Rest.MODE_SLEEP if _sleep.visible else Rest.MODE_WAIT)
	set_alarm(alarm / 60, alarm % 60)


func set_alarm(hour: int, minute: int) -> void:
	_hour.value = hour
	_minute.value = minute
	_refresh_labels()


func _alarm() -> int:
	return int(_hour.value) * 60 + int(_minute.value)


func _refresh_labels() -> void:
	var minutes: int = Rest.minutes_until(_alarm())
	var span: PackedStringArray = []
	if minutes >= 60:
		span.append(Loc.t("%d ч") % (minutes / 60))
	if minutes % 60 > 0:
		span.append(Loc.t("%d мин") % (minutes % 60))
	var until: Array = [" ".join(span), int(_hour.value), int(_minute.value)]
	_sleep.text = Loc.t("Спать %s, до %d:%02d") % until
	_wait.text = Loc.t("Подождать %s, до %d:%02d") % until
	_wait.disabled = not Rest.can_wait()


func _rest(mode: String) -> void:
	if mode == Rest.MODE_WAIT and not Rest.can_wait():
		_refresh_labels()
		return
	var alarm: int = _alarm()
	# Через затемнение с бегущими часами: утро наступает в темноте.
	if mode == Rest.MODE_SLEEP:
		TimeSkip.fall_asleep(get_tree(), alarm, func() -> void: rested.emit(mode))
		return
	if not Fatigue.refusal(Fatigue.WAIT).is_empty():
		_stop_waiting()
		return
	TimeSkip.wait(get_tree(), alarm, _sitting, _stop_waiting)


## Дождался, прервали или ждать нет сил: тогда герой говорит, почему дальше не ждёт.
func _stop_waiting() -> void:
	rested.emit(Rest.MODE_WAIT)
	var tired: String = Fatigue.refusal(Fatigue.WAIT)
	if not tired.is_empty() and not NeedsManager.is_pass_out_pending() and not DialogueManager.is_active():
		EventBus.hero_thought.emit(tired)
