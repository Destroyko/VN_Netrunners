class_name CityLanes
extends RefCounted
## Дороги плана одной сеткой: сколько бы машин ни было, рисуются за один вызов. Едут они в шейдере
## `city_cars.gdshader`, здесь только полосы вдоль линий из `scene.json`.


static func build(lanes: Array) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var last_end := Vector2.INF
	var last_away: bool = false
	var path: float = 0.0
	var seed_value: int = 0
	for lane: Dictionary in lanes:
		var points: PackedVector2Array = to_points(lane.get("points", []) as Array)
		if points.size() < 2:
			continue
		var away: bool = bool(lane.get("away", false))
		# Кусок продолжает предыдущий (дорога перешла в другой квартал) — машина едет дальше, а не исчезает.
		if points[0] != last_end or away != last_away:
			seed_value += 1
			path = 0.0
		# Ширина — самой дороги: по ней шейдер берёт размер, шаг и скорость машин, вдали всё мельче и медленнее.
		var width: float = float(lane.get("width", 4.0))
		var half: float = maxf(width * 0.5, 3.0)
		var color := Color8(int(lane.get("district", 0)), 255 if away else 0, seed_value % 256, clampi(roundi(width * 4.0), 1, 255))
		for i: int in points.size() - 1:
			var a: Vector2 = points[i]
			var b: Vector2 = points[i + 1]
			var side: Vector2 = (b - a).normalized().orthogonal() * half
			var end: float = path + a.distance_to(b)
			var corners: Array[Vector2] = [a - side, b - side, b + side, a + side]
			var marks: Array[Vector2] = [Vector2(path, 0), Vector2(end, 0), Vector2(end, 1), Vector2(path, 1)]
			for k: int in [0, 1, 2, 0, 2, 3]:
				vertices.append(Vector3(corners[k].x, corners[k].y, 0.0))
				uvs.append(marks[k])
				colors.append(color)
			path = end
		last_end = points[-1]
		last_away = away
	if vertices.is_empty():
		return null
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Точки из JSON, координаты — точки плана.
static func to_points(raw: Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	for item: Array in raw:
		points.append(Vector2(float(item[0]), float(item[1])))
	return points
