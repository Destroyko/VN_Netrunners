class_name DialogueNameTab
extends PanelContainer
## Ярлык с именем над панелью реплики: трапеция от левого края панели, правый бок скошен и уходит в
## верхнюю линию панели — ярлык и панель читаются одним целым (разработчик, 17.12.2026).
## Плашка — цвет панели, контур — цвет линии панели; имя — цветом персонажа (его задаёт окно).

## Ширина скоса по горизонтали, px.
const SLANT: float = 18.0
## Ярлык не короче этого, px: короткое имя не превращает ярлык в обрывок.
const MIN_WIDTH: float = 170.0

var fill: Color = Color.BLACK:
	set(value):
		fill = value
		queue_redraw()
var line: Color = Color.WHITE:
	set(value):
		line = value
		queue_redraw()


func _init() -> void:
	name = "SpeakerTab"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	fit(1.0)


## Поля и наименьшая ширина под размер экрана.
func fit(unit: float) -> void:
	custom_minimum_size.x = MIN_WIDTH * unit
	var margins := StyleBoxEmpty.new()
	margins.content_margin_left = 30 * unit
	margins.content_margin_right = 26 * unit + SLANT
	margins.content_margin_top = 6 * unit
	margins.content_margin_bottom = 4 * unit
	add_theme_stylebox_override("panel", margins)


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	# Низ ярлыка закрывает верхнюю линию панели под собой: ярлык и панель — одно целое, линия идёт
	# по контуру ярлыка и дальше по панели.
	draw_colored_polygon(PackedVector2Array([Vector2(0, h + 2), Vector2(0, 0.5), Vector2(w - SLANT, 0.5), Vector2(w + 1.0, h + 2)]), fill)
	draw_polyline(PackedVector2Array([Vector2(0, 0.5), Vector2(w - SLANT, 0.5), Vector2(w - SLANT + SLANT * (h + 0.5) / h, h + 0.5)]), line, 1.0, true)
