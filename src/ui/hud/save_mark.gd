extends CanvasLayer
## Значок сохранения в правом нижнем углу: игра записалась (`EventBus.game_saved`). У автосохранения и
## сохранения при выходе — один значок, у ручного — с подписью «Сохранено» (разработчик, 25.12.2026).
## Живёт вне сцен: при выходе в главное меню сцена меняется, пока он виден. Мышь его не замечает.

## Выше меню паузы, затемнения и окна диалога.
const LAYER: int = 56
const SECONDS: float = 1.0
## С подписью: успеть прочесть.
const SECONDS_TEXT: float = 1.6
const FADE_SECONDS: float = 0.2
## Полоска под значком пробегает за это время.
const FILL_SECONDS: float = 0.7
const MARGIN: float = 16.0
const GLYPH_SIZE: float = 26.0
const FONT_SIZE: float = 18.0
const BAR_HEIGHT: float = 3.0
## Смена сцены при выходе — один долгий кадр: он не должен съесть показ.
const MAX_STEP: float = 0.05

var _plate: PanelContainer
var _line: HBoxContainer
var _glyph: TextureRect
var _label: Label
var _bar: ColorRect
var _at: float = 0.0
var _seconds: float = SECONDS


func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_plate = PanelContainer.new()
	_plate.name = "Plate"
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_plate)
	_line = HBoxContainer.new()
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.add_child(_line)
	_glyph = TextureRect.new()
	_glyph.texture = GameTheme.glyph("save", GameTheme.DEFAULT_ID)
	_glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line.add_child(_glyph)
	_label = Label.new()
	_label.name = "Text"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_color_override("font_color", DialogueSkin.color("text"))
	_line.add_child(_label)
	_bar = ColorRect.new()
	_bar.color = DialogueSkin.color("accent")
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar)
	_hide()
	EventBus.game_saved.connect(_on_saved)


func _on_saved(slot: String) -> void:
	var by_hand: bool = slot == SaveSystem.SLOT_MANUAL
	_label.text = Loc.t("Сохранено")
	_label.visible = by_hand
	_seconds = SECONDS_TEXT if by_hand else SECONDS
	_at = 0.0
	_plate.show()
	_bar.show()
	set_process(true)
	_fit()
	_draw_at()


func _process(delta: float) -> void:
	_at += minf(delta, MAX_STEP)
	if _at >= FADE_SECONDS * 2.0 + _seconds:
		_hide()
		return
	_draw_at()


func _fit() -> void:
	var view: Vector2 = get_viewport().get_visible_rect().size
	var unit: float = RoomHud.unit_for(view)
	_plate.add_theme_stylebox_override("panel", DialogueSkin.hud_box(unit))
	_line.add_theme_constant_override("separation", roundi(10 * unit))
	_glyph.custom_minimum_size = Vector2(GLYPH_SIZE, GLYPH_SIZE) * unit
	_label.add_theme_font_size_override("font_size", roundi(FONT_SIZE * unit))
	_plate.size = _plate.get_combined_minimum_size()
	_plate.position = (view - _plate.size - Vector2.ONE * MARGIN * unit).round()


func _draw_at() -> void:
	var unit: float = RoomHud.unit_for(get_viewport().get_visible_rect().size)
	var left: float = FADE_SECONDS * 2.0 + _seconds - _at
	var alpha: float = clampf(minf(_at, left) / FADE_SECONDS, 0.0, 1.0)
	_plate.modulate.a = alpha
	_bar.modulate.a = alpha
	# Полоска — под содержимым плашки, в пределах её полей.
	var inner: Rect2 = Rect2(_plate.position + _line.position, _line.size)
	var filled: float = ease(clampf(_at / FILL_SECONDS, 0.0, 1.0), -1.6)
	_bar.size = Vector2(inner.size.x * filled, maxf(2.0, roundf(BAR_HEIGHT * unit)))
	_bar.position = Vector2(inner.position.x, _plate.position.y + _plate.size.y - _bar.size.y - roundf(3 * unit))


func _hide() -> void:
	_plate.hide()
	_bar.hide()
	set_process(false)


func is_shown() -> bool:
	return _plate.visible


## Подпись рядом со значком ("" — один значок).
func caption() -> String:
	return _label.text if is_shown() and _label.visible else ""
