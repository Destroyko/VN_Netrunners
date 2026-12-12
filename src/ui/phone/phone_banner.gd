class_name PhoneBanner
extends PanelContainer
## Уведомление над свёрнутым телефоном (docs/gameplay/messages.md, «Уведомления»): когда герой не за
## ПК, новое сообщение всплывает плашкой — имя и начало текста. Держится несколько секунд; клик
## открывает телефон на этом чате. Правил здесь нет: что показать и когда, решает `PhoneOverlay`.

## Клик по плашке: открыть чат этого собеседника.
signal chat_requested(contact: String)

const SECONDS: float = 6.0

var _title: Label
var _text: Label
var _timer: Timer
var _contact: String = ""


func _init() -> void:
	name = "PhoneBanner"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rows)
	_title = Label.new()
	_title.name = "From"
	_title.add_theme_font_override("font", GameTheme.font("heading"))
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(_title)
	_text = Label.new()
	_text.name = "Text"
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.max_lines_visible = 2
	_text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(_text)
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.wait_time = SECONDS
	_timer.timeout.connect(dismiss)
	add_child(_timer)
	gui_input.connect(func(event: InputEvent) -> void:
		var mouse: InputEventMouseButton = event as InputEventMouseButton
		if mouse != null and mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
			var contact: String = _contact
			dismiss()
			chat_requested.emit(contact))


## Показать сообщение от `contact`: новое заменяет прежнее, отсчёт начинается заново.
func show_message(contact: String, title: String, text: String) -> void:
	_contact = contact
	_title.text = title
	_text.text = text
	_apply_style()
	visible = true
	_timer.start()
	EventBus.notification_shown.emit("message")


func dismiss() -> void:
	visible = false
	_contact = ""
	_timer.stop()


func contact() -> String:
	return _contact if visible else ""


func _apply_style() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = GameTheme.color("panel")
	style.border_color = GameTheme.color("accent")
	style.border_width_left = 3
	style.set_corner_radius_all(int((GameTheme.load_theme(GameTheme.current_id).get("shape", {}) as Dictionary).get("radius", 4)))
	style.set_content_margin_all(10)
	style.shadow_color = Color(0, 0, 0, 0.3)
	style.shadow_size = 6
	add_theme_stylebox_override("panel", style)
	_title.add_theme_color_override("font_color", GameTheme.color("text"))
	_text.add_theme_color_override("font_color", GameTheme.color("text_dim"))
