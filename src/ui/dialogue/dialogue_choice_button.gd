class_name DialogueChoiceButton
extends Button
## Вариант ответа: плашка со срезанными углами и шевроном «›» справа (стили — `DialogueSkin`).
## Шеврон рисуется сам: под мышью и нажатым он меняет цвет вместе с рамкой.

const CHEVRON: Vector2 = Vector2(5, 9)
const CHEVRON_INSET: float = 18.0

var chevron_color: Color = Color.WHITE
var chevron_hover: Color = Color.WHITE
var chevron_pressed: Color = Color.BLACK


func _init() -> void:
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	focus_mode = Control.FOCUS_NONE
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	button_down.connect(queue_redraw)
	button_up.connect(queue_redraw)


func _draw() -> void:
	var color: Color = chevron_color
	if disabled:
		color = Color(chevron_color, 0.35)
	elif is_pressed() or button_pressed:
		color = chevron_pressed
	elif is_hovered():
		color = chevron_hover
	var tip := Vector2(size.x - CHEVRON_INSET, size.y * 0.5)
	draw_polyline(PackedVector2Array([tip + Vector2(-CHEVRON.x, -CHEVRON.y * 0.5), tip, tip + Vector2(-CHEVRON.x, CHEVRON.y * 0.5)]), color, 2.0, true)
