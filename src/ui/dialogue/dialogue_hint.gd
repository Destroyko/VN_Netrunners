class_name DialogueHint
extends PanelContainer
## Подсказка к термину: заголовок цветом термина, под ним пояснение; хвостик снизу показывает на слово.
## Ставится так, чтобы кончик хвостика был у точки `at` (над словом под мышью).

const TAIL: Vector2 = Vector2(14, 8)
## Хвостик — на таком расстоянии от левого края подсказки, px.
const TAIL_X: float = 28.0

var fill: Color = Color.BLACK
var line: Color = Color.WHITE
var title: Label
var body: Label
var _tail_x: float = TAIL_X


func _init() -> void:
	name = "TermHint"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 2)
	add_child(column)
	title = Label.new()
	title.name = "Title"
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(title)
	body = Label.new()
	body.name = "Body"
	body.custom_minimum_size = Vector2(260, 0)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(body)


func show_at(heading: String, text: String, at: Vector2) -> void:
	title.text = heading
	title.visible = not heading.is_empty()
	body.text = text
	visible = true
	reset_size()
	# Не вылезать за край экрана; хвостик тогда сдвигается, но по-прежнему показывает на слово.
	var view: Vector2 = get_viewport_rect().size
	var want: Vector2 = at - Vector2(TAIL_X, size.y + TAIL.y)
	position = Vector2(clampf(want.x, 4.0, maxf(4.0, view.x - size.x - 4.0)), maxf(4.0, want.y))
	_tail_x = clampf(at.x - position.x, TAIL.x, size.x - TAIL.x)
	queue_redraw()


func _draw() -> void:
	var y: float = size.y
	var tail := PackedVector2Array([Vector2(_tail_x - TAIL.x * 0.5, y - 1), Vector2(_tail_x + TAIL.x * 0.5, y - 1), Vector2(_tail_x, y + TAIL.y)])
	draw_colored_polygon(tail, fill)
	draw_polyline(PackedVector2Array([tail[0], tail[2], tail[1]]), line, 1.0, true)
