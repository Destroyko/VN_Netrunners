class_name PhoneBanner
extends PanelContainer
## Уведомление внизу справа (docs/gameplay/messages.md, «Уведомление на телефоне»): когда герой не за ПК,
## всплывает светлое облачко с хвостиком, как в мессенджере: кто написал и что пришло — сообщение или
## письмо. Самого текста нет, его читают в телефоне. Держится несколько секунд; клик открывает телефон на
## этом чате или на почте. Правил здесь нет: что показать и когда, решает `PhoneOverlay`.

## Клик по облачку: открыть чат этого собеседника или почту.
signal chat_requested(contact: String)
signal mail_requested

const SECONDS: float = 6.0
const FADE_SECONDS: float = 0.2
const TITLE_FONT_SIZE: int = 17
const TEXT_FONT_SIZE: int = 15
const RADIUS: float = 14.0
## Хвостик: насколько выступает вправо за облачко и какой высоты.
const TAIL: Vector2 = Vector2(13, 24)
const MIN_WIDTH: float = 170.0

var _title: Label
var _text: Label
var _timer: Timer
var _contact: String = ""
var _is_mail: bool = false
var _unit: float = 1.0
var _fade: Tween


func _init() -> void:
	name = "PhoneBanner"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	# Нижний правый угол на месте, облачко растёт влево и вверх.
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 0)
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rows)
	_title = Label.new()
	_title.name = "From"
	_title.add_theme_font_override("font", GameTheme.font("heading"))
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(_title)
	_text = Label.new()
	_text.name = "Text"
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(_text)
	# Облачко светлое, поэтому буквы — цветом тёмной панели.
	_title.add_theme_color_override("font_color", DialogueSkin.color("panel"))
	_text.add_theme_color_override("font_color", DialogueSkin.color("border"))
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.wait_time = SECONDS
	_timer.timeout.connect(dismiss)
	add_child(_timer)
	gui_input.connect(func(event: InputEvent) -> void:
		var mouse: InputEventMouseButton = event as InputEventMouseButton
		if mouse != null and mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
			_on_click())


## Сообщение от `contact`: новое заменяет прежнее, отсчёт начинается заново.
func show_message(contact: String, title: String) -> void:
	_show(contact, false, title, Loc.t("Новое сообщение"))
	EventBus.notification_shown.emit("message")


func show_mail(title: String) -> void:
	_show("", true, title, Loc.t("Новое письмо"))
	EventBus.notification_shown.emit("mail")


## `margin` — отступ от правого и нижнего края, `bottom` — сколько занято внизу.
func fit(unit: float, margin: float, bottom: float) -> void:
	_unit = unit
	var box := StyleBoxFlat.new()
	box.bg_color = _color()
	box.set_corner_radius_all(roundi(RADIUS * unit))
	box.corner_detail = 12
	box.content_margin_left = 16 * unit
	box.content_margin_right = 18 * unit
	box.content_margin_top = 8 * unit
	box.content_margin_bottom = 10 * unit
	box.shadow_color = Color(0, 0, 0, 0.35)
	box.shadow_size = roundi(5 * unit)
	add_theme_stylebox_override("panel", box)
	custom_minimum_size.x = roundf(MIN_WIDTH * unit)
	_title.add_theme_font_size_override("font_size", roundi(TITLE_FONT_SIZE * unit))
	_text.add_theme_font_size_override("font_size", roundi(TEXT_FONT_SIZE * unit))
	offset_right = -margin - TAIL.x * unit
	offset_left = offset_right
	offset_bottom = -bottom - margin
	offset_top = offset_bottom
	queue_redraw()


func dismiss() -> void:
	visible = false
	_contact = ""
	_timer.stop()


func contact() -> String:
	return _contact if visible else ""


func _show(contact_id: String, is_mail: bool, title: String, text: String) -> void:
	_contact = contact_id
	_is_mail = is_mail
	_title.text = title
	_text.text = text
	visible = true
	_timer.start()
	if _fade != null:
		_fade.kill()
	modulate.a = 1.0
	if PhoneOverlay.animate:
		modulate.a = 0.0
		_fade = create_tween()
		_fade.tween_property(self, "modulate:a", 1.0, FADE_SECONDS)


func _on_click() -> void:
	var contact_id: String = _contact
	dismiss()
	if _is_mail:
		mail_requested.emit()
	else:
		chat_requested.emit(contact_id)


static func _color() -> Color:
	return DialogueSkin.color("text")


## Хвостик в правом нижнем углу: бок облачка плавно уходит вправо вниз и возвращается под него.
func _draw() -> void:
	var tail: Vector2 = TAIL * _unit
	# На пиксель выше низа: у облачка он сглажен, вровень хвостик выглядел ступенькой.
	var bottom: float = size.y - 1.0
	var tip := Vector2(size.x + tail.x, bottom)
	var side := Vector2(size.x, size.y - tail.y)
	var under := Vector2(size.x - RADIUS * _unit * 1.6, bottom)
	var line: PackedVector2Array = []
	for i: int in 13:
		line.append(side.bezier_interpolate(side + Vector2(0, tail.y * 0.6), tip - Vector2(tail.x * 0.7, tail.y * 0.12), tip, i / 12.0))
	line.append(under)
	line.append(Vector2(under.x, side.y))
	draw_colored_polygon(line, _color())
	# Край без ступенек: у заливки многоугольника сглаживания нет.
	draw_polyline(line.slice(0, 12), _color(), 1.0, true)


# --- Для тестов --------------------------------------------------------------------------

func title_text() -> String:
	return _title.text if visible else ""


func body_text() -> String:
	return _text.text if visible else ""
