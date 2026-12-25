class_name MessageToasts
extends VBoxContainer
## Всплывающие уведомления о сообщениях на рабочем столе, как в Windows: справа внизу над часами
## (docs/gameplay/devices.md, «Мессенджер на ПК»). Показываются, когда окно «Сообщения» закрыто,
## свёрнуто или не в фокусе; держатся несколько секунд; клик открывает чат.
##
## Сообщение — то же светлое облачко с хвостиком, что и вне ПК (`BubbleShape`), но с текстом: читать его тут же.
## Облачко одно: пришло несколько — показываются по очереди, каждому время на чтение.
##
## Правил здесь нет: что пришло — `Messenger`, открыто ли окно — спрашивает стол (`is_reading`).

## Клик по уведомлению: открыть мессенджер на этом чате.
signal chat_requested(contact: String)

## Сколько секунд держится уведомление (разработчик: 5–10).
const SECONDS: float = 7.0
const WIDTH: float = 300.0
## Сколько видно сообщение, если за ним ждёт следующее, с. Длинное держится, пока его читают.
const NEXT_SECONDS: float = 3.5
## Больше — старые уходят: стопка не закрывает стол.
const MAX_SHOWN: int = 3

## Читает ли игрок сейчас сообщения (окно открыто и в фокусе) — тогда уведомлять не нужно.
var is_reading: Callable
var theme_id: String = ""

## Сообщения, которые ещё не показали: {contact, title, text}.
var _waiting: Array[Dictionary] = []
var _bubble: PanelContainer
## Сколько секунд видно нынешнее облачко.
var _shown_for: float = 0.0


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
	add_child(_system(title, text))
	while get_child_count() > MAX_SHOWN:
		var oldest: Node = get_child(0)
		remove_child(oldest)
		oldest.queue_free()
	_report("system")


func on_message(uid: String) -> void:
	if is_reading.is_valid() and bool(is_reading.call()):
		return
	var entry: Dictionary = Messenger.entry(uid)
	if entry.is_empty():
		return
	var contact: String = Messenger.contact_of(entry)
	_waiting.append({"contact": contact, "title": MessagesApp.name_of(contact), "text": Messenger.text_of(entry)})
	if _bubble == null:
		_show_next()


func _process(delta: float) -> void:
	if _bubble == null:
		return
	_shown_for += delta
	var text: String = (_bubble.find_child("Text", true, false) as Label).text
	if _shown_for >= (SECONDS if _waiting.is_empty() else minf(SECONDS, _reading_seconds(text))):
		_show_next()


static func _reading_seconds(text: String) -> float:
	return maxf(NEXT_SECONDS, ReadingPace.by_length(text))


## Убрать нынешнее облачко и показать следующее из ждущих.
func _show_next() -> void:
	if _bubble != null:
		remove_child(_bubble)
		_bubble.queue_free()
		_bubble = null
	if _waiting.is_empty():
		return
	var next: Dictionary = _waiting.pop_front() as Dictionary
	_bubble = _message(str(next["contact"]), str(next["title"]), str(next["text"]))
	add_child(_bubble)
	_shown_for = 0.0
	_report("message")


## Стол на мониторе в комнате уведомление рисует, но герою о нём говорит телефон: иначе сообщение в открытом на
## телефоне чате звучало бы с пустого стола.
func _report(kind: String) -> void:
	if not PcScreen.holds(self):
		EventBus.notification_shown.emit(kind)


## Убрать все уведомления (игрок открыл мессенджер).
func clear() -> void:
	_waiting.clear()
	_bubble = null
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
			panel.queue_free())
	# Уходит сам через несколько секунд. Таймер — ребёнок панели: исчезает вместе с ней и не
	# срабатывает на уже убранной.
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = SECONDS
	timer.autostart = true
	timer.timeout.connect(panel.queue_free)
	panel.add_child(timer)
	return panel


## Для тестов: нажать на уведомление.
func click(index: int) -> void:
	var panel: Control = get_child(index) as Control
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	panel.gui_input.emit(event)
