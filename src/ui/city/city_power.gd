class_name CityPower
extends RefCounted
## Свет кварталов: у каждого уровень 0..1. Зажигается плавно, гаснет как при аварии: моргнул и пропал. Умеет гасить кварталы по очереди.
## Кто и зачем гасит, класс не знает.

const FADE_SECONDS: float = 1.6
const FAIL_SECONDS: float = 1.0
## Авария: доля пути и яркость. Два провала за секунду — чаще моргать нельзя, это опасно для глаз.
const FAIL_CURVE: PackedVector2Array = [Vector2(0.0, 1.0), Vector2(0.08, 0.25), Vector2(0.22, 0.95), Vector2(0.32, 0.12),
	Vector2(0.45, 0.12), Vector2(0.55, 0.7), Vector2(0.68, 0.0), Vector2(1.0, 0.0)]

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


## Яркость для картинки: уровень вместе с морганием.
func brightness(id: String) -> float:
	var left: float = level(id)
	if _targets.get(id, 1.0) > 0.0:
		return left
	var path: float = 1.0 - left
	for i: int in range(1, FAIL_CURVE.size()):
		if path <= FAIL_CURVE[i].x:
			return remap(path, FAIL_CURVE[i - 1].x, FAIL_CURVE[i].x, FAIL_CURVE[i - 1].y, FAIL_CURVE[i].y)
	return 0.0


func set_lit(id: String, lit: bool) -> void:
	if not _levels.has(id):
		push_error("Город: нет квартала «%s»" % id)
		return
	_queue = _queue.filter(func(item: Dictionary) -> bool: return str(item["id"]) != id)
	_targets[id] = 1.0 if lit else 0.0


## Гасить по одному: первый сразу, следующий через `pause` секунд после предыдущего. Вложенный список гаснет разом,
## число — добавка к паузе перед следующим.
func black_out_in_turn(order: Array, pause: float) -> void:
	_queue.clear()
	var wait: float = 0.0
	for step: Variant in order:
		if step is float or step is int:
			wait += float(step)
			continue
		var together: Array = step if step is Array else [step]
		for id: String in together:
			if _levels.has(id):
				_queue.append({"id": id, "wait": wait})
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
		var seconds: float = FADE_SECONDS if _targets[id] > before else FAIL_SECONDS
		_levels[id] = move_toward(before, _targets[id], delta / seconds)
		if before > 0.0 and _levels[id] == 0.0:
			went_dark.append(id)
	return went_dark
