class_name CityPower
extends RefCounted
## Свет кварталов: у каждого уровень 0..1, меняется плавно. Умеет гасить кварталы по очереди.
## Кто и зачем гасит, класс не знает.

const FADE_SECONDS: float = 1.6

var _levels: Dictionary[String, float] = {}
var _targets: Dictionary[String, float] = {}
## Очередь гашения: {"id", "wait"} — сколько ещё ждать до своей очереди.
var _queue: Array[Dictionary] = []


func _init(districts: PackedStringArray = []) -> void:
	for id: String in districts:
		_levels[id] = 1.0
		_targets[id] = 1.0


func level(id: String) -> float:
	return _levels.get(id, 1.0)


func set_lit(id: String, lit: bool) -> void:
	if not _levels.has(id):
		push_error("Город: нет квартала «%s»" % id)
		return
	_queue = _queue.filter(func(item: Dictionary) -> bool: return str(item["id"]) != id)
	_targets[id] = 1.0 if lit else 0.0


## Гасить по одному: первый сразу, следующий через `pause` секунд после предыдущего.
func black_out_in_turn(order: PackedStringArray, pause: float) -> void:
	_queue.clear()
	for index: int in order.size():
		if _levels.has(order[index]):
			_queue.append({"id": order[index], "wait": pause * index})
		else:
			push_error("Город: нет квартала «%s»" % order[index])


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
		_levels[id] = move_toward(before, _targets[id], delta / FADE_SECONDS)
		if before > 0.0 and _levels[id] == 0.0:
			went_dark.append(id)
	return went_dark
