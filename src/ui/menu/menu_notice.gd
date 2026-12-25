class_name MenuNotice
extends Control
## Окошко меню игры по центру экрана: ошибка, которую нельзя пропустить (`tell`), или вопрос с двумя
## кнопками (`ask`). Клик мимо кнопок и Esc закрывают его; вопрос при этом — отказ.
## Лежит поверх всего меню и забирает клик себе: кнопка под курсором им не нажимается.

signal closed

const FADE_SECONDS: float = 0.15
const FONT_SIZE: float = 22.0
const BUTTON_FONT_SIZE: float = 19.0
const MAX_WIDTH: float = 620.0

var _panel: PanelContainer
var _column: VBoxContainer
var _label: Label
var _buttons: HBoxContainer
var _closing: bool = false


static func tell(screen: Control, text: String) -> MenuNotice:
	var notice := MenuNotice.new()
	notice._label.text = text
	screen.add_child(notice)
	notice.grab_focus()
	return notice


## `on_yes` — нажали `yes`; само окошко при этом закрывается.
static func ask(screen: Control, text: String, yes: String, no: String, on_yes: Callable) -> MenuNotice:
	var notice := MenuNotice.new()
	notice._label.text = text
	notice._add_button("Yes", yes, on_yes)
	var stay: Button = notice._add_button("No", no, Callable())
	screen.add_child(notice)
	# Enter по привычке не должен стоить игроку несохранённого.
	stay.grab_focus()
	return notice


## Выбор из нескольких: кнопка на каждый, `on_pick(index)`. Закрыли, не выбрав, — ничего не вызвано.
static func choose(screen: Control, text: String, options: PackedStringArray, chosen: int, on_pick: Callable) -> MenuNotice:
	var notice := MenuNotice.new()
	notice._label.text = text
	for index: int in options.size():
		notice._add_button("Option_%d" % index, options[index], on_pick.bind(index))
	screen.add_child(notice)
	(notice._buttons.get_child(chosen) as Button).grab_focus()
	return notice


func _init() -> void:
	name = "Notice"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_panel)
	_column = VBoxContainer.new()
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_column)
	_label = Label.new()
	_label.name = "Text"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_column.add_child(_label)
	_buttons = HBoxContainer.new()
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_buttons.hide()
	_column.add_child(_buttons)


func _add_button(button_name: String, caption: String, on_press: Callable) -> Button:
	var button := Button.new()
	button.name = button_name
	button.text = caption
	button.pressed.connect(func() -> void:
		if _closing:
			return
		close()
		if on_press.is_valid():
			on_press.call())
	_buttons.add_child(button)
	_buttons.show()
	return button


func _ready() -> void:
	theme = DialogueSkin.theme()
	get_viewport().size_changed.connect(_fit)
	_fit()


func _fit() -> void:
	var unit: float = RoomHud.unit_for(get_viewport_rect().size)
	_panel.add_theme_stylebox_override("panel", DialogueSkin.floating_box(roundf(26 * unit)))
	_column.add_theme_constant_override("separation", roundi(22 * unit))
	_buttons.add_theme_constant_override("separation", roundi(14 * unit))
	for button: Button in _buttons.get_children():
		DialogueSkin.style_action(button, "", unit)
		button.add_theme_font_size_override("font_size", roundi(BUTTON_FONT_SIZE * unit))
	var font_size: int = roundi(FONT_SIZE * unit)
	_label.add_theme_font_size_override("font_size", font_size)
	# Переносим только длинное: у короткой строки рамка по тексту.
	var line: float = _label.get_theme_font("font").get_multiline_string_size(_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var wraps: bool = line > MAX_WIDTH * unit
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wraps else TextServer.AUTOWRAP_OFF
	_label.custom_minimum_size.x = roundf(MAX_WIDTH * unit) if wraps else 0.0


func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if (click != null and click.pressed) or event.is_action_pressed("ui_accept"):
		accept_event()
		close()


func text() -> String:
	return _label.text


## Пока окошко тает, клики по-прежнему его: второй из двойного клика не должен попасть в кнопку меню.
func close() -> void:
	if _closing:
		return
	_closing = true
	var fade: Tween = create_tween()
	fade.tween_property(self, "modulate:a", 0.0, FADE_SECONDS)
	fade.tween_callback(func() -> void:
		closed.emit()
		queue_free())
