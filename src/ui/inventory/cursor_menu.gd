class_name CursorMenu
extends Control
## Маленькое меню у курсора: плашка со строками. Общее для системного блока (`SystemBlockMenu`) и вещи
## в инвентаре (`ItemMenu`); что в строках и что они делают, решает наследник.

const WIDTH: float = 200.0
const ROW_HEIGHT: float = 38.0
const GLYPH: float = 22.0
const TEXT_SIZE: int = 15
const NOTE_SIZE: int = 12

var _box: PanelContainer
var _rows: VBoxContainer


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	_box = PanelContainer.new()
	_box.name = "Box"
	add_child(_box)


func close() -> void:
	visible = false


## Строка или кнопка меню по имени; null — такой нет.
func row(row_name: String) -> Button:
	return _rows.find_child(row_name, true, false) as Button if _rows != null else null


## Пустая плашка под новые строки.
func _begin(unit: float) -> void:
	for child: Node in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	_box.add_theme_stylebox_override("panel", DialogueSkin.menu_box(unit))
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", roundi(3 * unit))
	_box.add_child(_rows)


## Показать у точки `at`; у края экрана меню сдвигается, чтобы поместиться целиком.
func _place(at: Vector2) -> void:
	visible = true
	_box.reset_size()
	_box.position = at.clamp(Vector2.ZERO, (get_viewport_rect().size - _box.get_combined_minimum_size()).max(Vector2.ZERO)).round()


func _row(row_name: String, icon: String, text: String, note: String, unit: float) -> Button:
	var button := Button.new()
	button.name = row_name
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = (Vector2(WIDTH, ROW_HEIGHT) * unit).round()
	DialogueSkin.style_menu_row(button)
	var line := HBoxContainer.new()
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 10 * unit
	line.offset_right = -10 * unit
	line.add_theme_constant_override("separation", roundi(11 * unit))
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(line)
	if not icon.is_empty():
		line.add_child(_glyph(icon, unit))
	var title := Label.new()
	title.name = "Title"
	title.text = text
	title.add_theme_font_size_override("font_size", roundi(TEXT_SIZE * unit))
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(title)
	var side := Label.new()
	side.name = "Note"
	side.text = note
	side.theme_type_variation = "DimLabel"
	side.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	side.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	side.add_theme_font_size_override("font_size", roundi(NOTE_SIZE * unit))
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(side)
	_rows.add_child(button)
	return button


func _glyph(icon: String, unit: float) -> TextureRect:
	var glyph := TextureRect.new()
	glyph.texture = GameTheme.glyph(icon, GameTheme.DEFAULT_ID)
	glyph.custom_minimum_size = Vector2(GLYPH, GLYPH) * unit
	glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return glyph
