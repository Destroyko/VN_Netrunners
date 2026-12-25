class_name DesktopDialog
extends Control
## Окошко-вопрос обычной ОС: удалить, заменить, переименовать (docs/tech/desktop-layout.md, «Окошко-вопрос»).
## Стандартных окон движка в игре нет: у них свой вид и английские подписи.
##
## Лежит в том же слое, что окно, которое спрашивает, и в его теме: вопрос чужого ПК виден внутри
## трансляции. Пока не ответили, окна этого слоя не нажимаются. Крестик и Esc — отказ.

const MIN_WIDTH: float = 340.0
const MAX_TEXT_WIDTH: float = 420.0
const EDGE: float = 8.0

var window: DesktopWindow
var _near: DesktopWindow
var _field: LineEdit
## Чем кончилось: `func(yes: bool, text: String)`.
var _answered: Callable
var _done: bool = false


## Вопрос «да или нет». `near` — кто спрашивает: окно, узел в нём или слой стола. `on_answer(yes: bool)`.
static func ask(near: Node, title: String, text: String, yes: String, on_answer: Callable) -> DesktopDialog:
	var dialog := DesktopDialog.new()
	dialog._answered = func(ok: bool, _text: String) -> void: on_answer.call(ok)
	dialog._build(near, title, yes)
	dialog._add_text(text)
	dialog._show_on(near)
	(dialog.find_child("No", true, false) as Button).grab_focus()
	return dialog


## Вопрос команды консоли, заданный мышью: «(y/n)» — для консоли, здесь кнопки с названием дела.
static func ask_command(near: Node, line: String, question: String, on_answer: Callable) -> DesktopDialog:
	var parts: PackedStringArray = question.trim_suffix(" (y/n)").split(". ")
	for i: int in parts.size():
		parts[i] = parts[i].left(1).to_upper() + parts[i].substr(1)
	var text: String = ". ".join(parts)
	if line.get_slice(" ", 0) == "rm":
		return ask(near, Loc.t("Удаление файла"), text, Loc.t("Удалить"), on_answer)
	return ask(near, Loc.t("Замена файла"), text, Loc.t("Заменить"), on_answer)


## Строка текста с готовым значением. `on_text(text: String)` — только при согласии.
static func prompt(near: Node, title: String, value: String, yes: String, on_text: Callable) -> DesktopDialog:
	var dialog := DesktopDialog.new()
	dialog._answered = func(ok: bool, text: String) -> void:
		if ok:
			on_text.call(text)
	dialog._build(near, title, yes)
	dialog._add_field(value)
	dialog._show_on(near)
	dialog._field.grab_focus()
	dialog._field.select_all()
	return dialog


func _build(near: Node, title: String, yes: String) -> void:
	name = "DesktopDialog"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_near = near as DesktopWindow if near is DesktopWindow else DesktopWindow.host_of(near)
	window = DesktopWindow.new()
	if _near != null:
		window.theme_id = _near.theme_id
		window.ui_scale = _near.ui_scale
	window.title = title
	window.set_minimum(Vector2(MIN_WIDTH, 0))
	window.set_dialog()
	window.is_focused = true
	window.closed.connect(func(_w: DesktopWindow) -> void: answer(false))
	add_child(window)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	buttons.add_theme_constant_override("separation", DesktopWindow.GAP)
	window.body.add_theme_constant_override("separation", 16)
	window.body.add_child(buttons)
	_add_button(buttons, "No", Loc.t("Отмена"), false)
	_add_button(buttons, "Yes", yes, true).theme_type_variation = "AccentButton"


func _add_button(row: HBoxContainer, id: String, caption: String, yes: bool) -> Button:
	var button := Button.new()
	button.name = id
	button.text = caption
	button.pressed.connect(func() -> void: answer(yes))
	row.add_child(button)
	return button


func _add_text(text: String) -> void:
	var label := Label.new()
	label.name = "Text"
	label.text = text
	window.body.add_child(label)
	window.body.move_child(label, 0)
	# Переносим только длинное: у короткого вопроса окно по тексту.
	var line: float = label.get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
	if line > MAX_TEXT_WIDTH:
		# Имя файла бывает длиннее строки и без пробелов.
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = MAX_TEXT_WIDTH


func _add_field(value: String) -> void:
	_field = LineEdit.new()
	_field.name = "Field"
	_field.text = value
	_field.text_submitted.connect(func(_text: String) -> void: answer(true))
	# Строка ввода забирает Esc себе.
	_field.gui_input.connect(func(event: InputEvent) -> void:
		if event.is_action_pressed("ui_cancel"):
			_field.accept_event()
			answer(false))
	window.body.add_child(_field)
	window.body.move_child(_field, 0)


func _show_on(near: Node) -> void:
	var layer: Node = _near.get_parent() if _near != null else near
	layer.add_child(self)
	# Открылось новое окно (программа, письмо) — вопрос остаётся над ним.
	layer.child_order_changed.connect(_stay_on_top)
	if _near != null:
		_near.closed.connect(func(_w: DesktopWindow) -> void: answer(false))
	window.body.minimum_size_changed.connect(_fit)
	resized.connect(_fit)
	_fit()
	window.play_open()


func _stay_on_top() -> void:
	if is_inside_tree() and not is_queued_for_deletion() and get_index() != get_parent().get_child_count() - 1:
		move_to_front.call_deferred()


## Размер — по содержимому, место — посередине окна, которое спросило, но целиком на экране.
func _fit() -> void:
	window.size = window.smallest_size()
	var middle: Vector2 = size / 2.0
	if is_instance_valid(_near):
		middle = _near.position + _near.size / 2.0
	var room: Vector2 = (size - window.size - Vector2(EDGE, EDGE)).max(Vector2(EDGE, EDGE))
	window.position = (middle - window.size / 2.0).clamp(Vector2(EDGE, EDGE), room).round()


func text() -> String:
	return (find_child("Text", true, false) as Label).text


## Ответить; второй раз (крестик после кнопки, окно закрылось само) не считается.
func answer(yes: bool) -> void:
	if _done:
		return
	_done = true
	var typed: String = _field.text if _field != null else ""
	queue_free()
	_answered.call(yes, typed)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and is_visible_in_tree():
		get_viewport().set_input_as_handled()
		answer(false)
