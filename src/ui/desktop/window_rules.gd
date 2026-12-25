class_name WindowRules
extends RefCounted
## Правила окон рабочего стола без сцен (docs/tech/desktop-layout.md, «Окна»):
## куда можно перетащить окно и как оно меняет размер. Вынесено, чтобы проверять тестом.

const KEEP_GAP: float = 8.0
## Сколько заголовка окна должно остаться на экране, чтобы окно было можно ухватить обратно.
const GRAB_MARGIN: float = 60.0
const TITLE_HEIGHT: float = 36.0
## Меньше этого слой окон бывает только до первой раскладки.
const SMALLEST_AREA: Vector2 = Vector2(640, 480)


## Окно не уходит за границы целиком: за заголовок всегда можно взяться.
static func clamp_position(position: Vector2, size: Vector2, area: Vector2) -> Vector2:
	var x: float = clampf(position.x, GRAB_MARGIN - size.x, area.x - GRAB_MARGIN)
	var y: float = clampf(position.y, 0.0, maxf(area.y - TITLE_HEIGHT, 0.0))
	return Vector2(x, y)


## Новый размер при растягивании за угол: не меньше минимума окна и не больше рабочей области.
static func clamp_size(size: Vector2, minimum: Vector2, position: Vector2, area: Vector2) -> Vector2:
	var max_size: Vector2 = Vector2(maxf(area.x - position.x, minimum.x), maxf(area.y - position.y, minimum.y))
	return Vector2(clampf(size.x, minimum.x, max_size.x), clampf(size.y, minimum.y, max_size.y))


## Стартовое положение окна: каскадом, чтобы новые окна не лежали точно друг на друге.
static func cascade(index: int, size: Vector2, area: Vector2) -> Vector2:
	var step: float = 28.0
	var offset: float = step * float(index % 6)
	return inside(Vector2(120.0 + offset, 40.0 + offset), size, area)


## Место, где окно целиком видно над панелью задач; не помещается — от левого верхнего угла.
static func inside(position: Vector2, size: Vector2, area: Vector2) -> Vector2:
	return position.min(area - size).max(Vector2.ZERO)


## Сдвинуть окно с места `keep`: вниз или влево, куда ближе. Не помещается — остаётся где было.
static func beside(position: Vector2, size: Vector2, keep: Rect2, area: Vector2) -> Vector2:
	if not keep.has_area() or not Rect2(position, size).intersects(keep):
		return position
	var down := Vector2(position.x, keep.end.y + KEEP_GAP)
	var left := Vector2(keep.position.x - KEEP_GAP - size.x, position.y)
	var fits_down: bool = down.y + size.y <= area.y
	var fits_left: bool = left.x >= 0.0
	if fits_down and (not fits_left or down.y - position.y <= position.x - left.x):
		return down
	return left if fits_left else position


## Поставить `other` рядом с `main`, чтобы они не перекрывались: [место main, место other]. Уже рядом — всё
## на своих местах. Справа, слева, а не помещается — `main` к левому краю; тесно и так — оба сжимаются до минимума.
static func side_by_side(main: Rect2, main_least: Vector2, other: Rect2, other_least: Vector2, area: Vector2) -> Array[Rect2]:
	if not main.intersects(other):
		return [main, other]
	var y: float = inside(main.position, other.size, area).y
	if area.x - main.end.x - KEEP_GAP >= other.size.x:
		return [main, Rect2(Vector2(main.end.x + KEEP_GAP, y), other.size)]
	if main.position.x - KEEP_GAP >= other.size.x:
		return [main, Rect2(Vector2(main.position.x - KEEP_GAP - other.size.x, y), other.size)]
	var width: float = clampf(area.x - main.size.x - KEEP_GAP, other_least.x, maxf(other.size.x, other_least.x))
	var main_width: float = clampf(area.x - width - KEEP_GAP, main_least.x, maxf(main.size.x, main_least.x))
	return [Rect2(Vector2(0.0, main.position.y), Vector2(main_width, main.size.y)),
		Rect2(Vector2(main_width + KEEP_GAP, y), Vector2(width, other.size.y))]
