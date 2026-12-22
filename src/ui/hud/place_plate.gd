class_name PlacePlate
extends PanelContainer
## Где герой сейчас — плашка под рядом значков, со значком карты (docs/gameplay/locations.md,
## «Интерфейс комнаты»). Текст даёт сцена: название места — из данных локации.

const FONT_SIZE: int = 16
const GLYPH_SIZE: float = 18.0

var _row: HBoxContainer
var _glyph: TextureRect
var _label: Label


func _init() -> void:
	name = "PlacePlate"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Правый край на месте, длинное название растёт влево.
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_row = HBoxContainer.new()
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_row)
	_glyph = TextureRect.new()
	_glyph.texture = GameTheme.glyph("citymap", GameTheme.DEFAULT_ID)
	_glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_child(_glyph)
	_label = Label.new()
	_label.name = "Title"
	_label.add_theme_font_override("font", GameTheme.font("heading"))
	_label.add_theme_color_override("font_color", DialogueSkin.color("text"))
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_child(_label)


func show_place(place: String) -> void:
	_label.text = place


## `top` и `side` — отступы от верха и правого края; возвращает, где плашка кончается.
func fit(unit: float, top: float, side: float) -> float:
	add_theme_stylebox_override("panel", DialogueSkin.plate_box(unit))
	_row.add_theme_constant_override("separation", roundi(6 * unit))
	_glyph.custom_minimum_size = Vector2(GLYPH_SIZE, GLYPH_SIZE) * unit
	_label.add_theme_font_size_override("font_size", roundi(FONT_SIZE * unit))
	offset_left = -side
	offset_right = -side
	offset_top = top
	offset_bottom = top
	return top + get_combined_minimum_size().y


# --- Для тестов --------------------------------------------------------------------------

func place_text() -> String:
	return _label.text
