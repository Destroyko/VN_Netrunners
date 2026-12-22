class_name MaskButton
extends Button
## Кнопка, кликабельная только по форме предмета: силуэт берётся из маски (PNG с прозрачностью,
## `tools/blockout/room_masks.py`). Растянута на весь экран, поэтому у предметов с масками нет
## прямоугольников: курсор и выделение появляются только над самим предметом, а за его краем клик
## проходит к тому, что лежит ниже. Правил игры здесь нет — только форма и выделение.
##
## Выделение под курсором (разработчик, 03.12.2026): обводка по контуру маски цветом акцента темы
## (шейдер `mask_outline.gdshader`), уголки-скобки вокруг предмета, как прицел в интерфейсе, и подпись
## у курсора — плашка темы вместо стандартной подсказки.

const OUTLINE_SHADER: Shader = preload("res://src/ui/location/mask_outline.gdshader")
## Время появления выделения, секунды.
const FADE_TIME: float = 0.12
## Уголки: отступ от рамки предмета в покое и под курсором, длина и толщина, пиксели экрана.
const BRACKET_FROM: float = 16.0
const BRACKET_PAD: float = 6.0
const BRACKET_LEN: float = 22.0
const BRACKET_WIDTH: float = 2.0
## Подпись: сдвиг от курсора.
const HINT_OFFSET: Vector2 = Vector2(20, 22)

## Растры и рамки масок по пути: строим один раз, перерисовка объектов их не пересчитывает.
static var _bitmaps: Dictionary = {}
static var _rects: Dictionary = {}

var _mask: BitMap
var _used: Rect2i                  # рамка силуэта в пикселях маски
var _glow: TextureRect
var _hint: PanelContainer
var _hint_label: Label
var _strength: float = 0.0
var _tween: Tween


## Задать силуэт. Маска должна быть того же кадра, что фон (иначе форма разойдётся с картинкой).
func setup(texture: Texture2D, path: String = "") -> void:
	_mask = _bitmaps.get(path) as BitMap if not path.is_empty() else null
	if _mask == null or not _rects.has(path):
		var image: Image = texture.get_image()
		_mask = BitMap.new()
		_mask.create_from_image_alpha(image, 0.5)
		_used = _solid_rect(_mask)
		if not path.is_empty():
			_bitmaps[path] = _mask
			_rects[path] = _used
	else:
		_used = _rects[path] as Rect2i
	flat = true
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_glow = TextureRect.new()
	_glow.name = "Glow"
	_glow.texture = texture
	_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_glow.stretch_mode = TextureRect.STRETCH_SCALE
	_glow.set_anchors_preset(Control.PRESET_FULL_RECT)
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var outline := ShaderMaterial.new()
	outline.shader = OUTLINE_SHADER
	outline.set_shader_parameter("line_color", GameTheme.color("accent"))
	_glow.material = outline
	_glow.visible = false
	add_child(_glow)
	_build_hint()
	mouse_entered.connect(_on_hover.bind(true))
	mouse_exited.connect(_on_hover.bind(false))
	# Клик открывает окно поверх сцены, мышь с предмета «не уходит» — иначе обводка светилась бы под ним.
	pressed.connect(_on_hover.bind(false))


## Рамка самого силуэта. Не `Image.get_used_rect`: в маске персонажа по кадру рассыпан почти прозрачный
## шум рендера, и уголки уезжали к краям экрана.
static func _solid_rect(mask: BitMap) -> Rect2i:
	var bounds := Rect2()
	for outline: PackedVector2Array in mask.opaque_to_polygons(Rect2i(Vector2i.ZERO, mask.get_size())):
		for point: Vector2 in outline:
			bounds = Rect2(point, Vector2.ZERO) if bounds == Rect2() else bounds.expand(point)
	return Rect2i(bounds)


## Рамка силуэта в пикселях маски (для проверки в тестах).
func used_rect() -> Rect2i:
	return _used


func _build_hint() -> void:
	_hint = PanelContainer.new()
	_hint.name = "Hint"
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.top_level = true             # поверх соседних объектов и не тянется якорями кнопки
	_hint.z_index = 10
	var box := StyleBoxFlat.new()
	var panel: Color = GameTheme.color("panel")
	box.bg_color = Color(panel.r, panel.g, panel.b, 0.92)
	box.border_color = GameTheme.color("accent")
	box.border_width_left = 3
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_top = 5
	box.content_margin_bottom = 6
	_hint.add_theme_stylebox_override("panel", GameTheme.cut_corners(box, GameTheme.current_id))
	_hint_label = Label.new()
	_hint_label.add_theme_color_override("font_color", GameTheme.color("text"))
	_hint.add_child(_hint_label)
	_hint.visible = false
	add_child(_hint)


## Подпись под курсором — своя плашка, стандартная подсказка Godot не нужна.
func _get_tooltip(_at: Vector2) -> String:
	return ""


func _on_hover(on: bool) -> void:
	if on:
		_hint_label.text = tooltip_text
		_place_hint(get_global_mouse_position())
	_hint.visible = on and not tooltip_text.is_empty()
	_glow.visible = true
	if _tween != null:
		_tween.kill()
	if not is_inside_tree():
		_set_strength(1.0 if on else 0.0)
		return
	_tween = create_tween()
	_tween.tween_method(_set_strength, _strength, 1.0 if on else 0.0, FADE_TIME)


func _set_strength(value: float) -> void:
	_strength = value
	(_glow.material as ShaderMaterial).set_shader_parameter("strength", value)
	_glow.visible = value > 0.0
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and _hint.visible:
		_place_hint(get_global_mouse_position())


## Плашка справа снизу от курсора; у края экрана — с другой стороны, чтобы не обрезалась.
func _place_hint(mouse: Vector2) -> void:
	_hint.reset_size()
	var screen: Vector2 = get_viewport_rect().size
	var at: Vector2 = mouse + HINT_OFFSET
	if at.x + _hint.size.x > screen.x:
		at.x = mouse.x - HINT_OFFSET.x - _hint.size.x
	if at.y + _hint.size.y > screen.y:
		at.y = mouse.y - HINT_OFFSET.y - _hint.size.y
	_hint.global_position = at


## Уголки вокруг предмета: сходятся к нему по мере появления выделения.
func _draw() -> void:
	if _strength <= 0.0 or _mask == null or size.x <= 0.0:
		return
	var scale: Vector2 = size / Vector2(_mask.get_size())
	var pad: float = lerpf(BRACKET_FROM, BRACKET_PAD, _strength)
	var r := Rect2(Vector2(_used.position) * scale, Vector2(_used.size) * scale).grow(pad)
	var line: float = minf(BRACKET_LEN, minf(r.size.x, r.size.y) * 0.3)
	var color: Color = GameTheme.color("accent")
	color.a = _strength
	for corner: Vector2 in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		var dx: float = line if corner.x == r.position.x else -line
		var dy: float = line if corner.y == r.position.y else -line
		draw_line(corner, corner + Vector2(dx, 0), color, BRACKET_WIDTH)
		draw_line(corner, corner + Vector2(0, dy), color, BRACKET_WIDTH)


## Точка внутри предмета? Координаты кнопки пересчитываются в координаты маски.
func _has_point(point: Vector2) -> bool:
	if _mask == null:
		return true
	if size.x <= 0.0 or size.y <= 0.0:
		return false
	var mask_size: Vector2 = Vector2(_mask.get_size())
	var at := Vector2i((point / size * mask_size).floor())
	if at.x < 0 or at.y < 0 or at.x >= _mask.get_size().x or at.y >= _mask.get_size().y:
		return false
	return _mask.get_bitv(at)


## Насколько видно выделение сейчас, 0…1 (для проверки в тестах).
func glow_alpha() -> float:
	return _strength


## Видна ли подпись у курсора и что в ней (для проверки в тестах).
func hint_text() -> String:
	return _hint_label.text if _hint != null and _hint.visible else ""
