class_name CityPower
extends RefCounted
## Свет кварталов: у каждого уровень 0..1. Зажигается плавно, гаснет как при аварии: каждый по-своему. Умеет гасить кварталы по очереди.
## Кто и зачем гасит, класс не знает.

const FADE_SECONDS: float = 1.6
## Как именно пропадает свет: сколько длится и кривая «доля пути — яркость». Соседние в очереди кварталы гаснут
## по-разному. Чаще двух провалов за секунду моргать нельзя — это опасно для глаз.
const FAILURES: Array[Dictionary] = [
	# Моргнул один раз и пропал.
	{"seconds": 0.8, "curve": [Vector2(0.0, 1.0), Vector2(0.12, 0.15), Vector2(0.35, 0.95), Vector2(0.6, 0.9), Vector2(0.7, 0.0)]},
	# Сразу, без моргания.
	{"seconds": 0.2, "curve": [Vector2(0.0, 1.0), Vector2(1.0, 0.0)]},
	# Два раза.
	{"seconds": 1.1, "curve": [Vector2(0.0, 1.0), Vector2(0.08, 0.25), Vector2(0.22, 0.95), Vector2(0.55, 0.9), Vector2(0.63, 0.12),
		Vector2(0.75, 0.7), Vector2(0.85, 0.0)]},
	# Просел, подержался вполсилы и пропал.
	{"seconds": 1.4, "curve": [Vector2(0.0, 1.0), Vector2(0.15, 0.45), Vector2(0.75, 0.38), Vector2(0.82, 0.0)]},
	# Долго борется: провал, вернулся, провал, слабая вспышка.
	{"seconds": 1.9, "curve": [Vector2(0.0, 1.0), Vector2(0.05, 0.3), Vector2(0.15, 1.0), Vector2(0.42, 0.95), Vector2(0.48, 0.08),
		Vector2(0.62, 0.08), Vector2(0.68, 0.5), Vector2(0.8, 0.35), Vector2(0.9, 0.0)]},
]

var _levels: Dictionary[String, float] = {}
var _targets: Dictionary[String, float] = {}
## Каким из FAILURES гаснет квартал.
var _ways: Dictionary[String, int] = {}
## Очередь гашения: {"id", "wait"} — сколько ещё ждать до своей очереди.
var _queue: Array[Dictionary] = []


func _init(districts: PackedStringArray = []) -> void:
	for id: String in districts:
		_levels[id] = 1.0
		_targets[id] = 1.0


func level(id: String) -> float:
	return _levels.get(id, 1.0)


## Яркость для картинки: уровень вместе с морганием.
func brightness(id: String) -> float:
	var left: float = level(id)
	if _targets.get(id, 1.0) > 0.0:
		return left
	var path: float = 1.0 - left
	var curve: Array = _failure(id)["curve"]
	for i: int in range(1, curve.size()):
		var from: Vector2 = curve[i - 1]
		var to: Vector2 = curve[i]
		if path <= to.x:
			return remap(path, from.x, to.x, from.y, to.y)
	return 0.0


func _failure(id: String) -> Dictionary:
	return FAILURES[_ways.get(id, 0)]


## Через сколько секунд после начала квартал уже чёрный.
func _dark_after(id: String) -> float:
	var way: Dictionary = _failure(id)
	for point: Vector2 in way["curve"] as Array:
		if point.y <= 0.0:
			return point.x * float(way["seconds"])
	return float(way["seconds"])


func set_lit(id: String, lit: bool) -> void:
	if not _levels.has(id):
		push_error("Город: нет квартала «%s»" % id)
		return
	_queue = _queue.filter(func(item: Dictionary) -> bool: return str(item["id"]) != id)
	_targets[id] = 1.0 if lit else 0.0


## Гасить по одному: первый сразу, следующий через `pause` секунд после предыдущего. Вложенный список гаснет разом,
## число — добавка к паузе перед следующим. `first_dark` — через сколько секунд первый станет полностью тёмным; тогда
## и остальные считаются по темноте, а не по началу моргания: так погасание попадает в музыку.
func black_out_in_turn(order: Array, pause: float, first_dark: float = -1.0) -> void:
	_queue.clear()
	_ways.clear()
	var wait: float = 0.0
	for step: Variant in order:
		if step is float or step is int:
			wait += float(step)
			continue
		var together: Array = step if step is Array else [step]
		for id: String in together:
			if _levels.has(id):
				_ways[id] = _ways.size() % FAILURES.size()
				_queue.append({"id": id, "wait": wait if first_dark < 0.0 else first_dark + wait - _dark_after(id)})
			else:
				push_error("Город: нет квартала «%s»" % id)
		wait += pause


func restore() -> void:
	_queue.clear()
	for id: String in _targets:
		_targets[id] = 1.0


func is_busy() -> bool:
	return not _queue.is_empty() or _levels.keys().any(func(id: String) -> bool: return _levels[id] != _targets[id])


## Продвинуть на `delta` секунд. Возвращает кварталы, которые погасли именно сейчас.
func advance(delta: float) -> PackedStringArray:
	var waiting: Array[Dictionary] = []
	for item: Dictionary in _queue:
		item["wait"] = float(item["wait"]) - delta
		if float(item["wait"]) <= 0.0:
			_targets[str(item["id"])] = 0.0
		else:
			waiting.append(item)
	_queue = waiting
	var went_dark: PackedStringArray = []
	for id: String in _levels:
		var before: float = _levels[id]
		var seconds: float = FADE_SECONDS if _targets[id] > before else float(_failure(id)["seconds"])
		_levels[id] = move_toward(before, _targets[id], delta / seconds)
		if before > 0.0 and _levels[id] == 0.0:
			went_dark.append(id)
	return went_dark
