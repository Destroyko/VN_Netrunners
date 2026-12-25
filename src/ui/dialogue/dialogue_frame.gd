class_name DialogueFrame
extends Control
## Акценты поверх панели реплики (стоит на том же месте, мышь не ловит): срез верхнего правого угла
## цветом акцента и ромб «реплика дочитана — кликни дальше» в правом нижнем углу (пульсирует).
## Цвет — роль темы, его задаёт окно; когда ромб виден — тоже окно (`ready_mark`).

## Срез угла — как у панели (`DialogueSkin.CUT`); акцентом обведён он и немного линии по сторонам.
const CUT: float = 14.0
const ARM: float = 22.0
const WIDTH: float = 2.0
## Ромб: полуразмер и отступ от углов панели, px; период пульса, с.
const MARK: float = 6.0
## Правый угол ромба — на поле панели (30 в `DialogueSkin.panel_box`), там же кончаются реплика и черта.
const MARK_INSET: Vector2 = Vector2(30 + MARK, 22)
const PULSE_SECONDS: float = 1.2

var color: Color = Color.WHITE:
	set(value):
		color = value
		queue_redraw()
## Реплика дочитана, выборов и ввода нет: можно кликать дальше.
var ready_mark: bool = false:
	set(value):
		if ready_mark != value:
			ready_mark = value
			_pulse = 0.0
			queue_redraw()
## Масштаб окна под экран.
var unit: float = 1.0:
	set(value):
		unit = value
		queue_redraw()
var _pulse: float = 0.0


func _init() -> void:
	name = "DialogueFrame"
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if ready_mark and is_visible_in_tree():
		_pulse = fmod(_pulse + delta / PULSE_SECONDS, 1.0)
		queue_redraw()


func _draw() -> void:
	var w: float = size.x
	# Срез угла и по кусочку линии сверху и справа от него.
	# Линия толщиной 2 по краю: внешний пиксель совпадает с линией панели и закрывает её.
	var o: float = WIDTH * 0.5
	draw_polyline(PackedVector2Array([Vector2(w - CUT - ARM, o), Vector2(w - CUT + o * 0.4, o), Vector2(w - o, CUT - o * 0.4),
		Vector2(w - o, CUT + ARM)]), color, WIDTH, true)
	if ready_mark:
		var alpha: float = 0.55 + 0.45 * (0.5 + 0.5 * cos(_pulse * TAU))
		var c := Vector2(w, size.y) - MARK_INSET * unit
		var m: float = MARK * unit
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -m), c + Vector2(m, 0), c + Vector2(0, m),
			c + Vector2(-m, 0)]), Color(color, alpha))
