class_name MessageToasts
extends VBoxContainer
## Всплывающие уведомления о сообщениях на рабочем столе, как в Windows: справа внизу над часами
## (docs/gameplay/devices.md, «Мессенджер на ПК»). Показываются, когда окно «Сообщения» закрыто,
## свёрнуто или не в фокусе; держатся несколько секунд; клик открывает чат.
##
## Сообщение — то же светлое облачко с хвостиком, что и вне ПК (`BubbleShape`), но с текстом: читать его тут же.
## Видно до трёх сразу, новое встаёт снизу. Уходит всегда верхнее; четвёртое ждёт, пока верхнее прочитают.
##
## Правил здесь нет: что пришло — `Messenger`, открыто ли окно — спрашивает стол (`is_reading`).

## Клик по уведомлению: открыть мессенджер на этом чате.
signal chat_requested(contact: String)

## Сколько секунд держится уведомление (разработчик: 5–10).
const SECONDS: float = 7.0
const WIDTH: float = 300.0
## Сколько видно верхнее, если места ждёт следующее, с. Длинное держится, пока его читают.
const NEXT_SECONDS: float = 3.5
## Больше — старые уходят: стопка не закрывает стол.
const MAX_SHOWN: int = 3

## Читает ли игрок сейчас сообщения (окно открыто и в фокусе) — тогда уведомлять не нужно.
var is_reading: Callable
var theme_id: String = ""

## Уведомления, которым не хватило места: {panel, kind}.
var _waiting: Array[Dictionary] = []
## Сколько секунд видно каждое уведомление на экране.
var _ages: Dictionary = {}
## Сколько секунд верхнее стоит верхним: пришли вместе — уходят по одному, а не разом.
var _on_top: float = 0.0


func _init() -> void:
	name = "MessageToasts"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_END
	add_theme_constant_override("separation", 8)
	custom_minimum_size = Vector2(WIDTH, 0)


func _ready() -> void:
	EventBus.message_received.connect(func(uid: String, _id: String) -> void: on_message(uid))
	EventBus.decrypt_done.connect(func(path: String, _result: String) -> void:
		on_system(Loc.t("Расшифровка завершена"), FsPath.name_of(path)))


## Системное уведомление (фоновая задача закончилась). Клик просто убирает его.
func on_system(title: String, text: String) -> void:
	_push(_system(title, text), "system")


func _notification(what: int) -> void:
	# Ждущие в дерево не попали: вместе со столом их никто не освободит.
	if what == NOTIFICATION_PREDELETE:
		for next: Dictionary in _waiting:
			(next["panel"] as Node).free()


func on_message(uid: String) -> void:
	if is_reading.is_valid() and bool(is_reading.call()):
		return
	var entry: Dictionary = Messenger.entry(uid)
	if entry.is_empty():
		return
	var contact: String = Messenger.contact_of(entry)
	_push(_message(contact, MessagesApp.name_of(contact), Messenger.text_of(entry)), "message")


func _push(panel: PanelContainer, kind: String) -> void:
	_waiting.append({"panel": panel, "kind": kind})
	_fill()


## Показать ждущие, пока есть место.
func _fill() -> void:
	while _ages.size() < MAX_SHOWN and not _waiting.is_empty():
		var next: Dictionary = _waiting.pop_front() as Dictionary
		var panel: PanelContainer = next["panel"] as PanelContainer
		add_child(panel)
		_ages[panel] = 0.0
		_report(str(next["kind"]))


func _process(delta: float) -> void:
	if _ages.is_empty():
		return
	for panel: Variant in _ages.keys():
		_ages[panel] = float(_ages[panel]) + delta
	_on_top += delta
	var top: PanelContainer = get_child(0) as PanelContainer
	var age: float = float(_ages[top])
	var text: String = (top.find_child("Text", true, false) as Label).text
	if (age >= SECONDS and _on_top >= NEXT_SECONDS) or (not _waiting.is_empty() and _on_top >= minf(SECONDS, _reading_seconds(text))):
		_drop(top)


static func _reading_seconds(text: String) -> float:
	return maxf(NEXT_SECONDS, ReadingPace.by_length(text))


## Убрать уведомление; на освободившееся место встаёт ждущее.
func _drop(panel: PanelContainer) -> void:
	if not _ages.has(panel):
		return
	if get_child(0) == panel:
		_on_top = 0.0
	_ages.erase(panel)
	remove_child(panel)
	panel.queue_free()
	_fill()


## Стол на мониторе в комнате уведомление рисует, но герою о нём говорит телефон: иначе сообщение в открытом на
## телефоне чате звучало бы с пустого стола.
func _report(kind: String) -> void:
	if not PcScreen.holds(self):
		EventBus.notification_shown.emit(kind)


## Убрать все уведомления (игрок открыл мессенджер).
func clear() -> void:
	for next: Dictionary in _waiting:
		(next["panel"] as Node).queue_free()
	_waiting.clear()
	_ages.clear()
	_on_top = 0.0
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()


func count() -> int:
	return get_child_count()


func _message(contact: String, title: String, text: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "Toast_" + contact
	panel.custom_minimum_size = Vector2(WIDTH, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	panel.tooltip_text = Loc.t("Открыть чат")
	panel.add_theme_stylebox_override("panel", BubbleShape.box(1.0))
	panel.draw.connect(func() -> void: BubbleShape.draw_tail(panel, 1.0))
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 0)
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(rows)
	rows.add_child(_line("From", title, "panel"))
	(rows.get_child(0) as Label).add_theme_font_override("font", GameTheme.font("heading"))
	var body: Label = _line("Text", text, "panel")
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.max_lines_visible = 3
	body.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	rows.add_child(body)
	panel.gui_input.connect(func(event: InputEvent) -> void:
		if _is_click(event):
			UiSound.click(panel)
			chat_requested.emit(contact))
	return panel


static func _line(id: String, text: String, color: String) -> Label:
	var label := Label.new()
	label.name = id
	label.text = text
	label.add_theme_color_override("font_color", DialogueSkin.color(color))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


static func _is_click(event: InputEvent) -> bool:
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	return mouse != null and mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT


func _system(title: String, text: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "Toast_"
	panel.custom_minimum_size = Vector2(WIDTH, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var style := StyleBoxFlat.new()
	style.bg_color = GameTheme.color("panel", theme_id)
	style.border_color = GameTheme.color("accent", theme_id)
	style.border_width_left = 3
	style.set_corner_radius_all(GameTheme.corner_radius(theme_id))
	style.set_content_margin_all(10)
	style.shadow_color = Color(0, 0, 0, 0.25)
	style.shadow_size = 6
	panel.add_theme_stylebox_override("panel", style)
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(rows)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(head)
	var icon := TextureRect.new()
	icon.texture = GameTheme.icon("terminal", theme_id)
	icon.custom_minimum_size = Vector2(18, 18)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(icon)
	var name_label := Label.new()
	name_label.name = "From"
	name_label.text = title
	name_label.add_theme_font_override("font", GameTheme.font("heading"))
	name_label.add_theme_color_override("font_color", GameTheme.color("text", theme_id))
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(name_label)
	var body := Label.new()
	body.name = "Text"
	body.text = text
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.max_lines_visible = 3
	body.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	body.add_theme_color_override("font_color", GameTheme.color("text_dim", theme_id))
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(body)
	panel.gui_input.connect(func(event: InputEvent) -> void:
		if _is_click(event):
			UiSound.click(panel)
			_drop(panel))
	return panel


## Для тестов: нажать на уведомление.
func click(index: int) -> void:
	var panel: Control = get_child(index) as Control
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	panel.gui_input.emit(event)
