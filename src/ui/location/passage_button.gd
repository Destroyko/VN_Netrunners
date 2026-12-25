class_name PassageButton
extends Button
## Кнопка перехода между кадрами (docs/gameplay/locations.md, «Кнопки перехода»): плашка интерфейса комнаты
## со стрелкой и названием. `turn` — у левого или правого края, `back` — внизу по центру. Вид один во всех
## локациях: из данных берутся только подпись и сторона.
##
## Ею же герой отходит от ПК, у которого нет стола (`leave_pc`): чёрный экран загрузки, ошибка, консоль.

enum Edge { LEFT, RIGHT, DOWN }

const FONT_SIZE: int = 16
const ARROW_SIZE: float = 16.0
const GAP: float = 8.0
const PAD: float = 14.0
const LINE_WIDTH: float = 2.2
## Стрелки в клетке 16×16.
const ARROWS: Dictionary = {
	Edge.LEFT: [Vector2(11, 2), Vector2(5, 8), Vector2(11, 14)],
	Edge.RIGHT: [Vector2(5, 2), Vector2(11, 8), Vector2(5, 14)],
	Edge.DOWN: [Vector2(2, 5), Vector2(8, 11), Vector2(14, 5)],
}

var side: Edge = Edge.DOWN
var _unit: float = 1.0
## За кем прятаться: на время разговора плашка гаснет вместе с интерфейсом комнаты.
var _hud: CanvasItem


## «Отойти от ПК» поверх чёрного экрана: та же плашка и на том же месте, что в кадре у стола.
static func leave_pc(on_press: Callable) -> PassageButton:
	var button := PassageButton.new()
	button.name = "BackToRoom"
	# Стоит и поверх стола, где щёлкает мышь героя, но нажимает её игрок.
	button.add_to_group(UiSound.GAME_GROUP)
	button.pressed.connect(on_press)
	button.ready.connect(func() -> void:
		button.fit()
		button.get_viewport().size_changed.connect(button.fit))
	return button


func fit() -> void:
	setup(Loc.t("Отойти от ПК"), Edge.DOWN, RoomHud.unit_for(get_viewport_rect().size), null)


func setup(title: String, at: Edge, unit: float, hud: CanvasItem) -> void:
	side = at
	_unit = unit
	_hud = hud
	text = title
	# Без фокуса: иначе пробел после клика снова нажимал бы кнопку.
	focus_mode = Control.FOCUS_NONE
	DialogueSkin.style_icon_button(self)
	var arrow_room: float = (PAD + ARROW_SIZE + GAP) * unit
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		var box: StyleBox = get_theme_stylebox(state)
		box.content_margin_left = PAD * unit if side == Edge.RIGHT else arrow_room
		box.content_margin_right = arrow_room if side == Edge.RIGHT else PAD * unit
	add_theme_font_override("font", GameTheme.font("heading"))
	add_theme_font_size_override("font_size", roundi(FONT_SIZE * unit))
	for role: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		add_theme_color_override(role, DialogueSkin.color("text"))
	custom_minimum_size.y = roundf(HudIcons.BUTTON_SIZE * unit)
	_place(roundf(RoomHud.MARGIN * unit))
	_follow_hud()


## Плашка стоит у своего края, длинное название растёт от него внутрь экрана.
func _place(margin: float) -> void:
	anchor_left = [0.0, 1.0, 0.5][side]
	anchor_right = anchor_left
	anchor_top = 1.0 if side == Edge.DOWN else 0.5
	anchor_bottom = anchor_top
	grow_horizontal = [Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BOTH][side]
	grow_vertical = Control.GROW_DIRECTION_BEGIN if side == Edge.DOWN else Control.GROW_DIRECTION_BOTH
	offset_left = [margin, -margin, 0.0][side]
	offset_right = offset_left
	offset_top = -margin if side == Edge.DOWN else 0.0
	offset_bottom = offset_top


func _process(_delta: float) -> void:
	_follow_hud()


func _follow_hud() -> void:
	if _hud == null:
		return
	modulate.a = _hud.modulate.a
	visible = _hud.visible


func _draw() -> void:
	var cell: float = ARROW_SIZE * _unit
	var left: float = size.x - PAD * _unit - cell if side == Edge.RIGHT else PAD * _unit
	var origin := Vector2(left, (size.y - cell) / 2.0)
	var points := PackedVector2Array()
	for point: Vector2 in ARROWS[side]:
		points.append(origin + point * _unit)
	var accent: Color = DialogueSkin.color("accent")
	draw_polyline(points, accent, LINE_WIDTH * _unit, true)
	# Круглые концы и сгиб — как у значков интерфейса.
	for point: Vector2 in points:
		draw_circle(point, LINE_WIDTH * _unit / 2.0, accent, true, -1.0, true)
