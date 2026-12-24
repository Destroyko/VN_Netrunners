class_name LoginForm
extends Control
## Экран входа чужого ПК (docs/tech/desktop-layout.md, «Удалённый сеанс»): силуэт, имя пользователя,
## поле пароля со стрелкой и часы. Имя готовое: пользователь у ПК свой, игрок вводит только пароль.
## Правил нет: пароль отдаётся в `submit`, тот отвечает пустой строкой (вошли) или текстом ошибки.

const AVATAR_SIZE: float = 84.0
const FIELD_SIZE: Vector2 = Vector2(172, 34)
const BUTTON_WIDTH: float = 36.0
const RADIUS: int = 5
const AVATAR_SHADER: Shader = preload("res://src/ui/desktop/user_avatar.gdshader")

var _submit: Callable
var _field: LineEdit
var _note: Label
var _time: Label
var _date: Label


## `submit(password) -> String`: пусто — вход удался, иначе — что показать под полем.
static func create(user: String, submit: Callable) -> LoginForm:
	var form := LoginForm.new()
	form._submit = submit
	form._build(user)
	return form


func _build(user: String) -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = GameTheme.build(RemoteSession.TARGET_THEME)
	# Обои под формой приглушены, чтобы белый текст читался на любом цвете.
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.38)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 10)
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(column)
	column.add_child(_avatar())
	var name_label: Label = _label(24, _light())
	name_label.name = "User"
	name_label.text = user
	column.add_child(name_label)
	column.add_child(_password_row())
	_note = _label(14, _color("danger").lightened(0.55))
	column.add_child(_note)
	_build_clock()
	_field.ready.connect(_field.grab_focus)


func _avatar() -> ColorRect:
	var avatar := ColorRect.new()
	avatar.custom_minimum_size = Vector2(AVATAR_SIZE, AVATAR_SIZE)
	avatar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paint := ShaderMaterial.new()
	paint.shader = AVATAR_SHADER
	paint.set_shader_parameter("disc", Color(_light(), 0.24))
	paint.set_shader_parameter("figure", _light())
	avatar.material = paint
	return avatar


func _password_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	row.add_theme_constant_override("separation", 0)
	_field = LineEdit.new()
	_field.secret = true
	_field.context_menu_enabled = false
	_field.placeholder_text = Loc.t("Пароль")
	_field.custom_minimum_size = FIELD_SIZE
	for state: String in ["normal", "focus"]:
		_field.add_theme_stylebox_override(state, _box(_color("panel"), true))
	_field.add_theme_color_override("font_color", _color("text"))
	_field.add_theme_color_override("font_placeholder_color", _color("text_dim"))
	_field.text_submitted.connect(func(_text: String) -> void: try_login())
	row.add_child(_field)

	var button := Button.new()
	button.name = "Enter"
	button.text = "→"
	button.tooltip_text = Loc.t("Войти")
	button.custom_minimum_size = Vector2(BUTTON_WIDTH, FIELD_SIZE.y)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 18)
	var accent: Color = _color("accent")
	button.add_theme_stylebox_override("normal", _box(accent, false))
	button.add_theme_stylebox_override("hover", _box(accent.lightened(0.12), false))
	button.add_theme_stylebox_override("pressed", _box(accent.darkened(0.12), false))
	for role: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(role, _light())
	button.pressed.connect(try_login)
	row.add_child(button)
	return row


func _build_clock() -> void:
	var clock := VBoxContainer.new()
	clock.add_theme_constant_override("separation", -4)
	clock.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	clock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	clock.offset_left = 16
	clock.offset_top = -10
	clock.offset_bottom = -10
	clock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(clock)
	_time = _label(30, _light())
	_date = _label(13, _light())
	for label: Label in [_time, _date]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		clock.add_child(label)


## Время и дата на часах этого ПК.
func set_clock(time: String, date: String) -> void:
	_time.text = time
	_date.text = date


func try_login() -> void:
	var text: String = _field.text
	_field.clear()
	_field.grab_focus()
	if not text.strip_edges().is_empty():
		_note.text = str(_submit.call(text))
		if not _note.text.is_empty():
			GameSound.play("error")


func field() -> LineEdit:
	return _field


func note_text() -> String:
	return _note.text


func user_text() -> String:
	return (find_child("User", true, false) as Label).text


func clock_text() -> String:
	return "%s, %s" % [_time.text, _date.text]


func _color(role: String) -> Color:
	return GameTheme.color(role, RemoteSession.TARGET_THEME)


func _light() -> Color:
	return _color("desk_text")


func _label(font_size: int, tone: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tone)
	return label


## Поле и стрелка — одна плашка: скруглены только внешние края.
func _box(fill: Color, left: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.content_margin_left = 10 if left else 0
	box.corner_radius_top_left = RADIUS if left else 0
	box.corner_radius_bottom_left = RADIUS if left else 0
	box.corner_radius_top_right = 0 if left else RADIUS
	box.corner_radius_bottom_right = 0 if left else RADIUS
	return box
