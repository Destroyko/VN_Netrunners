class_name LoginForm
extends VBoxContainer
## Форма входа (docs/gameplay/hacking.md, «Пароль после перехвата»): имя пользователя, поле пароля,
## «Войти». После взлома имя готовое, у учётной записи из заказа — поле: игрок вводит и его.
## Правил нет: введённое отдаётся в `submit`, тот отвечает пустой строкой (вошли) или текстом ошибки.

var _user: String = ""
var _name_field: LineEdit
var _field: LineEdit
var _note: Label
var _submit: Callable


## `submit(user, password) -> String`: пусто — вход удался, иначе — что показать под полем.
## `ask_name` — имя вводит игрок; иначе показываем готовое `user`.
static func create(user: String, ask_name: bool, submit: Callable) -> LoginForm:
	var form := LoginForm.new()
	form._submit = submit
	form._user = user
	form._build(ask_name)
	return form


func _build(ask_name: bool) -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	if ask_name:
		_name_field = _add_field(Loc.t("Имя пользователя"))
		# Enter в имени — к паролю, как в обычных окнах входа.
		_name_field.text_submitted.connect(func(_text: String) -> void: _field.grab_focus())
	else:
		var host := Label.new()
		host.text = _user
		host.add_theme_font_override("font", PasswordPanel._mono())
		_light(host, "desk_text")
		add_child(host)
	_field = _add_field(Loc.t("Пароль"))
	_field.secret = true
	_field.text_submitted.connect(func(_text: String) -> void: try_login())
	_note = Label.new()
	_light(_note, "danger", 0.45)
	add_child(_note)
	var button := Button.new()
	button.name = "Enter"
	button.text = Loc.t("Войти")
	button.pressed.connect(try_login)
	add_child(button)
	var first: LineEdit = _name_field if ask_name else _field
	first.ready.connect(first.grab_focus)


func _add_field(title: String) -> LineEdit:
	var label := Label.new()
	label.text = title
	_light(label, "desk_text")
	add_child(label)
	var field_edit := LineEdit.new()
	field_edit.context_menu_enabled = false
	add_child(field_edit)
	return field_edit


## Форма лежит на тёмной плашке поверх обоев: тёмный текст темы на ней не виден.
func _light(label: Label, role: String, lift: float = 0.0) -> void:
	label.add_theme_color_override("font_color", GameTheme.color(role, RemoteSession.TARGET_THEME).lightened(lift))


func try_login() -> void:
	if _name_field != null and _name_field.text.strip_edges().is_empty():
		_name_field.grab_focus()
		return
	var text: String = _field.text
	_field.clear()
	if text.strip_edges().is_empty():
		_field.grab_focus()
		return
	_note.text = str(_submit.call(_name_field.text if _name_field != null else _user, text))


## Поле пароля.
func field() -> LineEdit:
	return _field


## Поле имени; null — имя уже подставлено.
func name_field() -> LineEdit:
	return _name_field


func note_text() -> String:
	return _note.text
