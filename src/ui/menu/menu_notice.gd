class_name MenuNotice
extends Control
## Короткое сообщение меню игры рамкой по центру экрана: «Игра сохранена.», ошибка записи.
## Закрывается кликом в любом месте или клавишей; удачное ещё и само, через `SECONDS`.
## Лежит поверх всего меню и забирает клик себе: кнопка под курсором им не нажимается.

signal closed

const SECONDS: float = 2.0
const FADE_SECONDS: float = 0.2
const FONT_SIZE: float = 24.0
const MAX_WIDTH: float = 620.0

var _panel: PanelContainer
var _label: Label
var _closing: bool = false


## `stays` — ждать клика (ошибку нельзя пропустить).
static func show_over(screen: Control, text: String, stays: bool) -> MenuNotice:
	var notice := MenuNotice.new()
	notice._label.text = text
	screen.add_child(notice)
	notice.grab_focus()
	if not stays:
		notice.create_tween().tween_callback(notice.close).set_delay(SECONDS)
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
	_label = Label.new()
	_label.name = "Text"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel.add_child(_label)


func _ready() -> void:
	theme = DialogueSkin.theme()
	get_viewport().size_changed.connect(_fit)
	_fit()


func _fit() -> void:
	var unit: float = RoomHud.unit_for(get_viewport_rect().size)
	_panel.add_theme_stylebox_override("panel", DialogueSkin.floating_box(roundf(28 * unit)))
	var font_size: int = roundi(FONT_SIZE * unit)
	_label.add_theme_font_size_override("font_size", font_size)
	# Переносим только длинное (ошибку): у короткой строки рамка по тексту.
	var line: float = _label.get_theme_font("font").get_string_size(_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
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


## Пока рамка тает, клики по-прежнему её: второй из двойного клика не должен попасть в кнопку.
func close() -> void:
	if _closing:
		return
	_closing = true
	var fade: Tween = create_tween()
	fade.tween_property(self, "modulate:a", 0.0, FADE_SECONDS)
	fade.tween_callback(func() -> void:
		closed.emit()
		queue_free())
