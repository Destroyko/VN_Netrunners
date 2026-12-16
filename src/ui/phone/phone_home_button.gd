class_name PhoneHomeButton
extends Button
## Физическая кнопка «домой» на рамке телефона (16.12.2026, разработчик: у недорогого телефона одна
## кнопка под экраном, экранной панели нет). Кнопка нарисована на картинке корпуса; этот узел лежит
## поверх неё, ловит клик и показывает отклик: под курсором ободок подсвечивается, при нажатии кнопка
## темнеет, будто утоплена. Правил здесь нет: что делает нажатие, решает телефон.

## Сколько логических пикселей вокруг кнопки тоже ловят клик: кнопка мелкая.
const PAD: float = 6.0

## Прямоугольник кнопки с ободком в координатах корпуса (без запаса PAD).
var _rect: Rect2


func _init() -> void:
	flat = true
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	# свою рамку и фон кнопки темы не рисуем: на корпусе уже нарисована настоящая кнопка
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())


## Положить кнопку на корпус: `rect` — где на картинке кнопка с ободком.
func place(rect: Rect2) -> void:
	_rect = rect
	position = rect.position - Vector2(PAD, PAD)
	size = rect.size + Vector2(PAD, PAD) * 2.0


func _draw() -> void:
	var mode: DrawMode = get_draw_mode()
	var inner := Rect2(Vector2(PAD, PAD), _rect.size)
	var radius: int = int(inner.size.y / 2.0)
	if mode == DRAW_PRESSED or mode == DRAW_HOVER_PRESSED:
		var dark := StyleBoxFlat.new()
		dark.bg_color = Color(0, 0, 0, 0.45)
		dark.set_corner_radius_all(radius)
		draw_style_box(dark, inner.grow(-1.0))
	if mode == DRAW_HOVER or mode == DRAW_HOVER_PRESSED:
		var glow := StyleBoxFlat.new()
		glow.draw_center = false
		glow.set_border_width_all(2)
		glow.border_color = GameTheme.color("accent")
		glow.set_corner_radius_all(radius + 1)
		glow.shadow_color = Color(GameTheme.color("accent"), 0.35)
		glow.shadow_size = 4
		draw_style_box(glow, inner.grow(1.0))


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_ENTER or what == NOTIFICATION_MOUSE_EXIT:
		queue_redraw()
