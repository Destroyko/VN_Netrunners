class_name PcLogin
extends Control
## Экран пароля своего ПК поверх стола (docs/gameplay/hacking.md, «Пароль своего ПК»): «задайте
## пароль» при первом запуске хакерской ОС и экран входа после каждой загрузки, где пароль
## печатается сам звёздочками. Правила — `PcPassword`; здесь только показ.

## Экран больше не нужен (пароль сохранён или вход прошёл).
signal finished

const SETUP: String = "setup"
const LOGIN: String = "login"
## Сколько секунд на одну звёздочку при входе и пауза после.
const TYPE_STEP: float = 0.08
const LOGIN_HOLD: float = 0.4

var mode: String = SETUP
var _password: LineEdit
var _repeat: LineEdit
var _error: Label
var _typed: Label


func _init(what: String = SETUP) -> void:
	mode = what
	name = "PcLogin"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var background := ColorRect.new()
	background.color = Color(0.04, 0.05, 0.06)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(320, 0)
	column.add_theme_constant_override("separation", 10)
	center.add_child(column)
	var title := Label.new()
	title.name = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", GameTheme.font("heading"))
	title.add_theme_font_size_override("font_size", 22)
	column.add_child(title)
	if mode == LOGIN:
		# Имя хакерской ОС — как на заставке загрузки (BootOverlay.HACKER_TITLE).
		title.text = "VulpeOS"
		_typed = Label.new()
		_typed.name = "Typed"
		_typed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(_typed)
		return
	title.text = Loc.t("Задайте пароль")
	_password = _field(column, "Password", Loc.t("пароль"))
	_repeat = _field(column, "Repeat", Loc.t("повторите"))
	_repeat.text_submitted.connect(func(_text: String) -> void: save())
	var button := Button.new()
	button.name = "Save"
	button.text = Loc.t("Сохранить")
	button.pressed.connect(save)
	column.add_child(button)
	_error = Label.new()
	_error.name = "Error"
	_error.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_error.add_theme_color_override("font_color", GameTheme.color("danger"))
	column.add_child(_error)


func _ready() -> void:
	# За ПК никого нет: экран ждёт героя на мониторе.
	if not PcScreen.holds(self):
		start()


## Герой за ПК: пароль печатается сам или ждёт ввода.
func start() -> void:
	if mode == LOGIN:
		_type_password()
	else:
		_password.grab_focus.call_deferred()


## «Сохранить»: отказ — причина под полями, принято — экран уходит.
func save() -> void:
	var error: String = PcPassword.save(_password.text, _repeat.text)
	_error.text = error
	if not error.is_empty():
		GameSound.play("error")
	else:
		finished.emit()
		queue_free()


## Вход: пароль печатается сам, по звёздочке, затем экран уходит.
func _type_password() -> void:
	var length: int = PcPassword.password().length()
	var tween: Tween = create_tween()
	for i: int in length:
		tween.tween_callback(func() -> void:
			_typed.text = "*".repeat(i + 1)
			KeySound.press()).set_delay(TYPE_STEP)
	tween.tween_interval(LOGIN_HOLD)
	tween.tween_callback(func() -> void:
		finished.emit()
		queue_free())


func _field(parent: Control, node_name: String, hint: String) -> LineEdit:
	var field := LineEdit.new()
	field.name = node_name
	field.secret = true
	field.placeholder_text = hint
	field.max_length = PcPassword.MAX_LENGTH
	parent.add_child(field)
	return field


# --- Для тестов --------------------------------------------------------------------------

func fill(text: String, repeat: String) -> void:
	_password.text = text
	_repeat.text = repeat


func error_text() -> String:
	return _error.text if _error != null else ""
