class_name ItemCell
extends Button
## Квадратная ячейка инвентаря: значок вещи на плашке с прямыми углами (docs/gameplay/inventory.md).
## Одна на все окна — инвентарь, холодильник, стеллаж, гнездо USB. Что в ней лежит и что делать по
## клику, решает окно.

## Сторона на экране 1280×720; на большем растёт вместе с интерфейсом.
const SIDE: float = 44.0
const GLYPH_SHARE: float = 0.62
const GHOST_ALPHA: float = 0.28

var _glyph: TextureRect
var _fits: bool = false


func _init(unit: float = 1.0) -> void:
	custom_minimum_size = (Vector2(SIDE, SIDE) * unit).round()
	focus_mode = Control.FOCUS_NONE
	# Название остаётся текстом кнопки — для подсказки и тестов; видно только значок.
	clip_text = true
	for role: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color",
			"font_focus_color", "font_disabled_color"]:
		add_theme_color_override(role, Color(0, 0, 0, 0))
	_glyph = TextureRect.new()
	_glyph.name = "Glyph"
	_glyph.set_anchors_preset(Control.PRESET_FULL_RECT)
	var inset: float = roundf(SIDE * unit * (1.0 - GLYPH_SHARE) * 0.5)
	_glyph.offset_left = inset
	_glyph.offset_top = inset
	_glyph.offset_right = -inset
	_glyph.offset_bottom = -inset
	_glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_glyph)
	show_empty()


func show_empty(ghost_icon: String = "") -> void:
	text = ""
	tooltip_text = ""
	toggle_mode = false
	disabled = true
	_glyph.texture = GameTheme.glyph(ghost_icon, GameTheme.DEFAULT_ID) if not ghost_icon.is_empty() else null
	_glyph.modulate.a = GHOST_ALPHA
	_paint()


func show_item(entry: Dictionary, selected: bool) -> void:
	var kind: String = str(entry["kind"])
	text = Inventory.label_of(entry)
	tooltip_text = "%s\n%s" % [text, Inventory.about(kind)]
	toggle_mode = true
	disabled = false
	set_pressed_no_signal(selected)
	_glyph.texture = GameTheme.glyph(Inventory.icon_of(kind), GameTheme.DEFAULT_ID)
	_glyph.modulate.a = 1.0
	_paint()


## Сюда подходит выбранная или перетаскиваемая вещь — ячейка светится.
func set_fits(on: bool) -> void:
	_fits = on
	_paint()


func fits() -> bool:
	return _fits


## Картинка под мышью, пока вещь тащат.
func drag_picture() -> Control:
	var picture := _glyph.duplicate() as TextureRect
	var side: Vector2 = custom_minimum_size * GLYPH_SHARE
	picture.set_anchors_preset(Control.PRESET_TOP_LEFT)
	picture.size = side
	picture.position = -side * 0.5
	var holder := Control.new()
	holder.add_child(picture)
	return holder


func _paint() -> void:
	DialogueSkin.style_cell(self, _fits)
