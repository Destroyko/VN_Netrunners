class_name BootErrorScreen
extends ColorRect
## Экран ПК, который не загрузился: строки системы на чёрном, без строки ввода. Один вид на двух
## местах — на мониторе в комнате (`BootOverlay`) и на весь экран за ПК (`Desktop`), чтобы игрок,
## кликнув по монитору, увидел крупно то же самое. Какие строки — решает `Room.monitor`.

const FONT_SIZE: int = 20
const MARGIN: int = 48
const TEXT_COLOR: Color = Color(0.78, 0.8, 0.82)

var _label: Label


func _init() -> void:
	name = "BootError"
	color = Color.BLACK
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_label = Label.new()
	_label.name = "Lines"
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, MARGIN)
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_override("font", GameTheme.font("mono"))
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_label.add_theme_color_override("font_color", TEXT_COLOR)
	add_child(_label)


func show_lines(lines: PackedStringArray) -> void:
	_label.text = "\n".join(lines)


func text() -> String:
	return _label.text
