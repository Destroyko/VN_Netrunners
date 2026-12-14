class_name DialogueFrame
extends Control
## Уголки рамки поверх панели реплики (макет B, 14.12.2026): стоит на том же месте, что панель,
## мышь не ловит. Цвет — роль темы, его задаёт окно.

const ARM: float = 16.0
const INSET: float = 6.0
const WIDTH: float = 2.0

var color: Color = Color.WHITE:
	set(value):
		color = value
		queue_redraw()


func _init() -> void:
	name = "DialogueFrame"
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var r := Rect2(Vector2(INSET, INSET), size - Vector2(INSET, INSET) * 2.0)
	for corner: Vector2 in [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]:
		var sx: float = 1.0 if corner.x == r.position.x else -1.0
		var sy: float = 1.0 if corner.y == r.position.y else -1.0
		draw_polyline([corner + Vector2(0, sy * ARM), corner, corner + Vector2(sx * ARM, 0)], color, WIDTH)
