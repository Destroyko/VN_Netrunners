class_name BubbleShape
extends RefCounted
## Светлое облачко с хвостиком: так выглядит новое сообщение и в комнате (`PhoneBanner`), и на столе ПК
## (`MessageToasts`). `unit` — масштаб.

const RADIUS: float = 14.0
## Хвостик: насколько выступает вправо за облачко и какой высоты.
const TAIL: Vector2 = Vector2(13, 24)


static func color() -> Color:
	return DialogueSkin.color("text")


static func box(unit: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color()
	style.set_corner_radius_all(roundi(RADIUS * unit))
	style.corner_detail = 12
	style.content_margin_left = 16 * unit
	style.content_margin_right = 18 * unit
	style.content_margin_top = 8 * unit
	style.content_margin_bottom = 10 * unit
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = roundi(5 * unit)
	return style


## Хвостик в правом нижнем углу: бок облачка плавно уходит вправо вниз и возвращается под него.
## Звать из `_draw` самого облачка.
static func draw_tail(on: Control, unit: float) -> void:
	var tail: Vector2 = TAIL * unit
	# На пиксель выше низа: у облачка он сглажен, вровень хвостик выглядел ступенькой.
	var bottom: float = on.size.y - 1.0
	var tip := Vector2(on.size.x + tail.x, bottom)
	var side := Vector2(on.size.x, on.size.y - tail.y)
	var under := Vector2(on.size.x - RADIUS * unit * 1.6, bottom)
	var line: PackedVector2Array = []
	for i: int in 13:
		line.append(side.bezier_interpolate(side + Vector2(0, tail.y * 0.6), tip - Vector2(tail.x * 0.7, tail.y * 0.12), tip, i / 12.0))
	line.append(under)
	line.append(Vector2(under.x, side.y))
	on.draw_colored_polygon(line, color())
	# Край без ступенек: у заливки многоугольника сглаживания нет.
	on.draw_polyline(line.slice(0, 12), color(), 1.0, true)
