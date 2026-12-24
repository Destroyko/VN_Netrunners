extends RefCounted
## Одна погоня: идёт от цели по узлам маршрута к ПК игрока. Время двигает вызывающий (`advance`).

const Rules := preload("res://tools/chase_map/chase_rules.gd")

const AT_TARGET: String = "target"
const AT_NODE: String = "node"
const AT_FINAL: String = "final"
const AT_CAUGHT: String = "caught"

var rules: Rules
var target: String = ""
## Маршрут на момент старта; ушедшие из сети выпадают по ходу.
var chain: Array[String] = []
var stage: String = AT_TARGET
## Узел под погоней, пока stage == AT_NODE.
var current: String = ""
var left: float = 0.0
var total: float = 1.0
var passed: Array[String] = []
var dropped: Array[String] = []


func _init(with_rules: Rules, target_id: String) -> void:
	rules = with_rules
	target = target_id
	chain = rules.live_route(target_id)
	_enter(AT_TARGET, "", rules.target_hold(target_id))


## Сдвинуть часы на `minutes`, а погоню — на столько же, умноженное на шум. Возвращает события: «entered:id», «passed:id», «dropped:id», «final», «caught».
func advance(minutes: float, noise: float = 1.0) -> PackedStringArray:
	var events: PackedStringArray = []
	rules.advance(minutes)
	for id: String in chain.duplicate():
		if not rules.is_online(id):
			chain.erase(id)
			dropped.append(id)
			events.append("dropped:" + id)
			if stage == AT_NODE and id == current:
				_next(events)
	left -= minutes * noise
	while left <= 0.0 and stage != AT_CAUGHT:
		var spare: float = left
		if stage == AT_NODE:
			chain.erase(current)
			events.append("passed:" + current)
		_next(events)
		left += spare
	return events


## Вскрытый слой сбивает погоню там, где она сейчас.
func pause() -> void:
	left += float(rules.cfg["layer_pause"])
	total = maxf(total, left)


func is_caught() -> bool:
	return stage == AT_CAUGHT


## Сколько минут до игрока, если никто больше не выпадет.
func minutes_left() -> float:
	if is_caught():
		return 0.0
	var sum: float = left
	if stage != AT_FINAL:
		sum += float(rules.cfg["final_minutes"])
	for id: String in chain:
		if id != current:
			sum += rules.hold(id)
	return maxf(sum, 0.0)


## Доля текущего отрезка: 0 — только пришла, 1 — уходит дальше.
func progress() -> float:
	return clampf(1.0 - left / total, 0.0, 1.0)


func _next(events: PackedStringArray) -> void:
	if stage == AT_FINAL:
		stage = AT_CAUGHT
		events.append("caught")
	elif chain.is_empty():
		_enter(AT_FINAL, "", float(rules.cfg["final_minutes"]))
		events.append("final")
	else:
		var id: String = chain[-1]
		passed.append(id)
		_enter(AT_NODE, id, rules.hold(id))
		events.append("entered:" + id)


func _enter(new_stage: String, id: String, minutes: float) -> void:
	stage = new_stage
	current = id
	left = minutes
	total = maxf(minutes, 0.01)
