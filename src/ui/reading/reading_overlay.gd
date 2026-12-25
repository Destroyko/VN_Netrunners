class_name ReadingOverlay
extends Control
## Экран чтения (docs/gameplay/skills.md, «Экран чтения»): затемнение поверх сцены. Сначала выбор —
## какую книгу и сколько часов; потом само чтение: название, текущее время, прогресс книги и кнопка
## «Остановить». Часы идут быстро (`balance.json`, `books.real_seconds_per_hour`), каждая минута —
## обычный `Clock.advance`, поэтому потребности, сообщения и расписания идут как всегда. Чтение
## кончается: выбранное время вышло, книга дочитана, «Остановить» или событие (сообщение, письмо,
## доставка, предупреждение о потребности, вырубание). Правил здесь нет: прогресс — `Books`.

signal finished(kind: String, minutes: int, reason: String)

const PAUSE_REASON: String = "reading"
const REASON_LIMIT: String = "limit"
const REASON_DONE: String = "done"
const REASON_STOP: String = "stop"
const REASON_EVENT: String = "event"

var _picker: VBoxContainer
var _books: VBoxContainer
var _hours: SpinBox
var _start: Button
var _reader: VBoxContainer
var _title: Label
var _time: Label
var _bar: ProgressBar
var _percent: Label
var _stop: Button

var _kind: String = ""
var _limit: int = 0
var _done: int = 0
var _carry: float = 0.0
var _active: bool = false


func _init() -> void:
	name = "ReadingOverlay"
	add_to_group(QuestTracker.COVER_GROUP)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var veil := ColorRect.new()
	veil.color = Color(0, 0, 0, 0.86)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.theme_type_variation = "WindowPanel"
	panel.custom_minimum_size = Vector2(420, 0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	_build_picker(box)
	_build_reader(box)


func _ready() -> void:
	for sig: Signal in [EventBus.message_received, EventBus.mail_received]:
		sig.connect(func(_a: Variant, _b: Variant) -> void: _interrupt())
	EventBus.order_delivered.connect(func(_id: String) -> void: _interrupt())
	EventBus.need_warned.connect(func(_kind: String) -> void: _interrupt())
	EventBus.wake_requested.connect(func(_reason: String) -> void: _interrupt())
	EventBus.passed_out.connect(_interrupt)
	_fill_books()


func _exit_tree() -> void:
	Clock.resume(PAUSE_REASON)


# --- Сборка ------------------------------------------------------------------------------

func _build_picker(box: VBoxContainer) -> void:
	_picker = VBoxContainer.new()
	_picker.name = "Picker"
	_picker.add_theme_constant_override("separation", 8)
	box.add_child(_picker)
	var head := Label.new()
	head.text = Loc.t("Что почитать?")
	_picker.add_child(head)
	_books = VBoxContainer.new()
	_books.name = "Books"
	_picker.add_child(_books)
	var row := HBoxContainer.new()
	_picker.add_child(row)
	var label := Label.new()
	label.text = Loc.t("Сколько часов:")
	row.add_child(label)
	_hours = SpinBox.new()
	_hours.name = "Hours"
	_hours.min_value = 1
	_hours.max_value = int(_cfg().get("max_hours", 12))
	row.add_child(_hours)
	var buttons := HBoxContainer.new()
	_picker.add_child(buttons)
	_start = Button.new()
	_start.name = "Start"
	_start.text = Loc.t("Читать")
	_start.disabled = true
	_start.pressed.connect(func() -> void: start(_kind, int(_hours.value) * 60))
	buttons.add_child(_start)
	var cancel := Button.new()
	cancel.name = "Cancel"
	cancel.text = Loc.t("Отмена")
	cancel.pressed.connect(queue_free)
	buttons.add_child(cancel)


func _build_reader(box: VBoxContainer) -> void:
	_reader = VBoxContainer.new()
	_reader.name = "Reader"
	_reader.visible = false
	_reader.add_theme_constant_override("separation", 10)
	box.add_child(_reader)
	_title = Label.new()
	_title.name = "Title"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_override("font", GameTheme.font("heading"))
	_reader.add_child(_title)
	_time = Label.new()
	_time.name = "Time"
	_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reader.add_child(_time)
	_bar = ProgressBar.new()
	_bar.name = "Progress"
	_bar.max_value = 1.0
	_bar.step = 0.001
	_bar.show_percentage = false
	_reader.add_child(_bar)
	_percent = Label.new()
	_percent.name = "Percent"
	_percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reader.add_child(_percent)
	_stop = Button.new()
	_stop.name = "Stop"
	_stop.text = Loc.t("Остановить")
	_stop.pressed.connect(func() -> void: stop(REASON_STOP))
	_reader.add_child(_stop)


## Книги под рукой: доступные — кнопкой, остальные — серым со статусом.
func _fill_books() -> void:
	for child: Node in _books.get_children():
		child.queue_free()
	var kinds: PackedStringArray = Books.at_hand()
	if kinds.is_empty():
		var none := Label.new()
		none.name = "None"
		none.text = Loc.t("Под рукой нет книг. Они лежат на стеллаже или в инвентаре.")
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_books.add_child(none)
		return
	for kind: String in kinds:
		var button := Button.new()
		button.name = "Book_" + kind
		button.theme_type_variation = "ListRow"
		button.toggle_mode = true
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var status: Dictionary = Books.status(kind)
		button.text = "%s - %s" % [Inventory.name_of(kind), status["text"]]
		button.add_theme_color_override("font_color", _tone(str(status["tone"])))
		button.disabled = not Books.can_read(kind)
		if button.disabled and not Books.is_read(kind):
			button.tooltip_text = Loc.t("Сначала предыдущий том.")
			button.theme = DialogueSkin.hint_theme(RoomHud.unit_for(get_viewport_rect().size))
		button.pressed.connect(choose.bind(kind))
		_books.add_child(button)


func _tone(tone: String) -> Color:
	match tone:
		"ok":
			return GameTheme.color("ok")
		"warn":
			return GameTheme.color("warn")
	return GameTheme.color("danger")


func _cfg() -> Dictionary:
	return DataLoader.balance().get("books", {}) as Dictionary


# --- Ход чтения --------------------------------------------------------------------------

## Выбрать книгу: часы по умолчанию — сколько осталось дочитать, не больше предела.
func choose(kind: String) -> void:
	_kind = kind
	for child: Node in _books.get_children():
		if child is Button:
			(child as Button).set_pressed_no_signal(child.name == "Book_" + kind)
	_hours.value = clampi(ceili(Books.left_minutes(kind) / 60.0), 1, int(_hours.max_value))
	_start.disabled = not Books.can_read(kind)


## Начать чтение: не дольше `minutes` игровых минут.
func start(kind: String, minutes: int) -> void:
	if not Books.can_read(kind) or minutes <= 0:
		return
	_kind = kind
	_limit = minutes
	_done = 0
	_carry = 0.0
	_active = true
	Clock.pause(PAUSE_REASON)
	_picker.visible = false
	_reader.visible = true
	_title.text = Inventory.name_of(kind)
	_refresh()


func _process(delta: float) -> void:
	tick(delta)


## Прошло `seconds` реального времени (тест крутит секунды без кадров).
func tick(seconds: float) -> void:
	if not _active:
		return
	var per_minute: float = maxf(0.001, float(_cfg().get("real_seconds_per_hour", 2.0)) / 60.0)
	_carry += seconds
	while _active and _carry >= per_minute:
		_carry -= per_minute
		_done += Books.read(_kind, 1)
		Clock.advance(1)
		if not _active:
			break
		if Books.is_read(_kind):
			stop(REASON_DONE)
		elif _done >= _limit:
			stop(REASON_LIMIT)
	if _active:
		_refresh()


func _refresh() -> void:
	_time.text = Clock.format_now()
	_bar.value = Books.progress(_kind)
	_percent.text = Loc.t("Прочитано %d %%") % int(Books.progress(_kind) * 100.0)


func _interrupt() -> void:
	if _active:
		stop(REASON_EVENT)


## Закончить чтение: мысль героя об итоге, экран закрывается.
func stop(reason: String) -> void:
	if not _active:
		return
	_active = false
	Clock.resume(PAUSE_REASON)
	var name_text: String = Inventory.name_of(_kind)
	if Books.is_read(_kind):
		EventBus.hero_thought.emit(Loc.t("Дочитал «%s».") % name_text)
	elif reason != REASON_EVENT:
		EventBus.hero_thought.emit(Loc.t("Пока хватит. «%s», прочитано %d %%.") % [name_text, int(Books.progress(_kind) * 100.0)])
	finished.emit(_kind, _done, reason)
	queue_free()


# --- Для тестов --------------------------------------------------------------------------

func is_reading() -> bool:
	return _active


func time_text() -> String:
	return _time.text


func percent_text() -> String:
	return _percent.text


func book_button(kind: String) -> Button:
	return _books.get_node_or_null("Book_" + kind) as Button
