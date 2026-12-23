class_name ItemCell
extends Button
## Квадратная ячейка инвентаря: картинка вещи (нет картинки — плоский значок) на плашке с прямыми углами (docs/gameplay/inventory.md).
## Одна на все окна — инвентарь, холодильник, стеллаж, гнездо USB. Что в ней лежит и что делать по
## клику, решает окно.

## Сторона на экране 1280×720; на большем растёт вместе с интерфейсом.
const SIDE: float = 44.0
const GLYPH_SHARE: float = 0.62
## Картинка-рендер идёт почти во всю ячейку: у неё свои поля (docs/art/items.md).
const PICTURE_SHARE: float = 0.88
const PICTURES_DIR: String = "res://assets/items"
const GHOST_ALPHA: float = 0.28
## Ширина описания в подсказке; длинное переносится.
const HINT_WIDTH: float = 240.0

var _glyph: TextureRect
var _share: float = GLYPH_SHARE
var _fits: bool = false
var _unit: float = 1.0
var _about: String = ""


func _init(unit: float = 1.0) -> void:
	_unit = unit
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
	_glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Рендер 512 точек сжимается в ячейку в несколько раз: без уменьшенных копий он рябит.
	_glyph.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_glyph)
	show_empty()


func show_empty(ghost_icon: String = "") -> void:
	text = ""
	tooltip_text = ""
	toggle_mode = false
	disabled = true
	_put(GameTheme.glyph(ghost_icon, GameTheme.DEFAULT_ID) if not ghost_icon.is_empty() else null, GLYPH_SHARE)
	_glyph.modulate.a = GHOST_ALPHA
	_paint()


## Ячейка, которую откроет прокачка: видна бледной рамкой.
func show_locked() -> void:
	show_empty()
	tooltip_text = Loc.t("Пока недоступно")
	DialogueSkin.style_locked_cell(self)


func show_item(entry: Dictionary, selected: bool) -> void:
	var kind: String = str(entry["kind"])
	text = Inventory.label_of(entry)
	_about = Inventory.about(kind)
	if Inventory.is_locked(entry):
		_about += ("\n" if not _about.is_empty() else "") + Loc.t("Квестовый предмет.")
	tooltip_text = "%s\n%s" % [text, _about]
	toggle_mode = true
	disabled = false
	set_pressed_no_signal(selected)
	var art: Texture2D = picture(Inventory.picture_of(kind))
	if art != null:
		_put(art, PICTURE_SHARE)
	else:
		_put(GameTheme.glyph(Inventory.icon_of(kind), GameTheme.DEFAULT_ID), GLYPH_SHARE)
	_glyph.modulate.a = 1.0
	_paint()


## Рендер вещи по имени из данных; null — такой картинки нет.
static func picture(picture_id: String) -> Texture2D:
	var path: String = PICTURES_DIR.path_join(picture_id + ".png")
	return load(path) as Texture2D if not picture_id.is_empty() and ResourceLoader.exists(path) else null


## Поставить картинку с нужными полями.
func _put(texture: Texture2D, share: float) -> void:
	_glyph.texture = texture
	_share = share
	var inset: float = roundf(SIDE * _unit * (1.0 - share) * 0.5)
	_glyph.offset_left = inset
	_glyph.offset_top = inset
	_glyph.offset_right = -inset
	_glyph.offset_bottom = -inset


## Сюда подходит выбранная или перетаскиваемая вещь — ячейка светится.
func set_fits(on: bool) -> void:
	_fits = on
	_paint()


func fits() -> bool:
	return _fits


## Подсказка вещи: название и под ним описание. Плашка — общая, из темы.
func _make_custom_tooltip(_for_text: String) -> Object:
	if _about.is_empty() or text.is_empty():
		return null
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", roundi(2 * _unit))
	for line: String in [text, _about]:
		var label := Label.new()
		label.text = line
		label.theme_type_variation = "TooltipLabel" if line == text else "DimLabel"
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = roundf(HINT_WIDTH * _unit)
		label.add_theme_font_size_override("font_size", roundi(InventoryOverlay.TEXT_SIZE * _unit))
		column.add_child(label)
	return column


## Картинка под мышью, пока вещь тащат.
func drag_picture() -> Control:
	var picture := _glyph.duplicate() as TextureRect
	var side: Vector2 = custom_minimum_size * _share
	picture.set_anchors_preset(Control.PRESET_TOP_LEFT)
	picture.size = side
	picture.position = -side * 0.5
	var holder := Control.new()
	holder.add_child(picture)
	return holder


func _paint() -> void:
	DialogueSkin.style_cell(self, _fits)
