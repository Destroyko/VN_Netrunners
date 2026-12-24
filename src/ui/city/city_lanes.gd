class_name CityLanes
extends RefCounted
## Дороги плана одной сеткой: сколько бы машин ни было, рисуются за один вызов. Едут они в шейдере
## `city_cars.gdshader`, здесь только полосы вдоль путей из `lanes.json` (считает tools/city/car_paths.py).
##
## Точка пути: x, y на плане, метры от начала дороги, ширина полотна в точках, куда смотрит машина
## (1 — прямо на нас, −1 — от нас). Метры нужны, чтобы вдали поток сжимался и замедлялся по перспективе.


static func build(lanes: Array) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	for lane: Dictionary in lanes:
		var points: Array = lane.get("points", [])
		var busy: int = 255 if bool(lane.get("busy", false)) else 0
		# Куски одной дороги делят номер и счёт метров: машина уходит за дом и выезжает с другой стороны.
		var road: int = int(lane.get("road", 0)) % 256
		for i: int in points.size() - 1:
			var a: Array = points[i]
			var b: Array = points[i + 1]
			var from := Vector2(float(a[0]), float(a[1]))
			var to := Vector2(float(b[0]), float(b[1]))
			var side: Vector2 = (to - from).normalized().orthogonal()
			var corners: Array[Vector2] = [from - side * _half(a), to - side * _half(b), to + side * _half(b), from + side * _half(a)]
			for k: int in [0, 1, 2, 0, 2, 3]:
				var point: Array = b if k in [1, 2] else a
				vertices.append(Vector3(corners[k].x, corners[k].y, 0.0))
				uvs.append(Vector2(float(point[2]), 0.0 if k < 2 else 1.0))
				colors.append(Color8(clampi(roundi((float(point[4]) * 0.5 + 0.5) * 255.0), 0, 255), busy, road,
					clampi(roundi(float(point[3]) * 4.0), 1, 255)))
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


## Половина полосы вокруг пути: в неё должно поместиться свечение огня (те же числа в шейдере).
static func _half(point: Array) -> float:
	return maxf(float(point[3]) * 0.5, 6.0)


## Точки из JSON, координаты — точки плана.
static func to_points(raw: Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	for item: Array in raw:
		points.append(Vector2(float(item[0]), float(item[1])))
	return points
