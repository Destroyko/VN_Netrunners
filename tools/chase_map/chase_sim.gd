extends SceneTree
## Проверка чисел прототипа без окна:
##   godot --headless --path . -s res://tools/chase_map/chase_sim.gd
## 1) есть ли маршрут, лучший всегда; 2) что даёт порядок узлов; 3) сколько живёт одна и та же
## цепочка, если гонять её подряд; 4) хватает ли времени на пять заказов игроку разной скорости.

const Rules := preload("res://tools/chase_map/chase_rules.gd")
const Run := preload("res://tools/chase_map/chase_run.gd")

const STEP: float = 0.25
## Реальные секунды на слой: быстрый, средний, медленный игрок.
const SPEEDS: Dictionary = {
	"быстрый": {"dump2": 26, "dump3": 32, "dump4": 40, "matrix2": 16, "matrix3": 20, "matrix4": 26},
	"средний": {"dump2": 38, "dump3": 46, "dump4": 56, "matrix2": 25, "matrix3": 30, "matrix4": 40},
	"медленный": {"dump2": 55, "dump3": 68, "dump4": 85, "matrix2": 36, "matrix3": 44, "matrix4": 60},
}


func _init() -> void:
	for on: bool in [false, true]:
		print("\n===== засветка %s =====" % ("ВКЛ" if on else "ВЫКЛ"))
		_best_by_hour(on)
		_repeat(on)
	_orders()
	quit()


func _survive(rules: Rules, target: String, route: Array[String]) -> Dictionary:
	var start: float = rules.minute
	rules.route = route
	var run := Run.new(rules, target)
	while not run.is_caught():
		run.advance(STEP)
	var time: float = rules.minute - start
	rules.minute = start
	return {"time": time, "passed": run.passed}


func _relays(rules: Rules, target: String) -> Array[String]:
	var list: Array[String] = []
	for id: String in rules.nodes:
		if id != target and rules.can_relay(id) and rules.is_online(id):
			list.append(id)
	return list


## «Не думая»: самые сильные из тех, кто сейчас в сети.
func _greedy(rules: Rules, target: String, count: int) -> Array[String]:
	var list: Array[String] = _relays(rules, target)
	list.sort_custom(func(a: String, b: String) -> bool: return rules.hold(a) > rules.hold(b))
	return list.slice(0, count)


## Перебор всех упорядоченных маршрутов: лучший и худший порядок того же набора, что в «не думая».
func _search(rules: Rules, target: String, pool: Array[String], count: int, prefix: Array[String], best: Dictionary) -> void:
	if prefix.size() == mini(count, pool.size()):
		var time: float = float(_survive(rules, target, prefix.duplicate())["time"])
		if time > float(best.get("max", -1.0)):
			best["max"] = time
			best["route"] = prefix.duplicate()
		best["min"] = minf(time, float(best.get("min", 1e9)))
		return
	for id: String in pool:
		if not prefix.has(id):
			prefix.append(id)
			_search(rules, target, pool, count, prefix, best)
			prefix.pop_back()


func _best_by_hour(on: bool) -> void:
	print("Все узлы свои, 3 ячейки, цель — сервер корпорации. Старт в HH:40, минут до поимки:")
	var sets: Dictionary = {}
	for hour: int in 24:
		var rules := Rules.new(on)
		for id: String in rules.nodes:
			rules.nodes[id]["owned"] = true
		rules.minute = Rules.at(2, hour) + 40.0
		var target: String = "server_corp"
		var greedy: Array[String] = _greedy(rules, target, 3)
		var greedy_time: float = float(_survive(rules, target, greedy.duplicate())["time"])
		var order: Dictionary = {}
		_search(rules, target, greedy, 3, [], order)
		var best: Dictionary = {}
		_search(rules, target, _relays(rules, target), 3, [], best)
		var names: Array = (best["route"] as Array).duplicate()
		names.sort()
		sets[str(names)] = int(sets.get(str(names), 0)) + 1
		print("  %02d:40  лучший %4.1f  не думая %4.1f  худший порядок %4.1f  %s" % [
			hour, best["max"], greedy_time, order["min"], " > ".join(PackedStringArray(best["route"]))])
	print("Разных лучших наборов за сутки: %d" % sets.size())


func _repeat(on: bool) -> void:
	print("Десять взломов подряд, по три в день (11:00, 19:00, 02:00), 3 ячейки, минут до поимки:")
	for style: String in ["одни и те же (2 сервера + что в сети)", "каждый раз сильнейшие сейчас"]:
		var rules := Rules.new(on)
		for id: String in rules.nodes:
			rules.nodes[id]["owned"] = true
		var times: PackedStringArray = []
		for index: int in 10:
			rules.minute = Rules.at(1 + index / 3, [11.0, 19.0, 26.0][index % 3])
			var pick: Array[String] = _greedy(rules, "server_corp", 3)
			if style.begins_with("одни"):
				pick = ["server_shop", "server_clinic"]
				for id: String in _relays(rules, "server_corp"):
					if pick.size() < 3 and not pick.has(id):
						pick.append(id)
			var result: Dictionary = _survive(rules, "server_corp", pick)
			# Как при обычном успехе: погоня успела пройти две трети маршрута.
			var passed: Array[String] = []
			passed.assign((result["passed"] as Array).slice(0, 2))
			for id: String in passed:
				rules.nodes[id]["exposed_at"].append(rules.minute)
			times.append("%.0f" % float(result["time"]))
		print("  %-40s %s" % [style, " ".join(times)])


func _orders() -> void:
	print("\n===== пять заказов подряд, засветка ВКЛ, сверх заказов взят только ПК ночного геймера =====")
	print("«нужно» — слои + обязательный файл, «всё» — вместе с добычей, «есть» — время до поимки, реальные секунды.")
	for speed: String in SPEEDS:
		var rules := Rules.new(true)
		rules.nodes["home_d"]["owned"] = true
		var sec: float = float(rules.cfg["seconds_per_minute"])
		print(speed)
		while not rules.order().is_empty():
			var order: Dictionary = rules.order()
			rules.minute = maxf(rules.minute, rules.order_from())
			var need: float = 0.0
			for layer: String in order["layers"]:
				need += float(SPEEDS[speed][layer])
			var all: float = need
			for index: int in (order["files"] as Array).size():
				all += float(order["files"][index][1]) * sec
			need += float(order["files"][0][1]) * sec
			var target: String = order["target"]
			var route: Array[String] = _greedy(rules, target, rules.slots())
			var result: Dictionary = _survive(rules, target, route)
			var have: float = (float(result["time"]) + (order["layers"] as Array).size() * float(rules.cfg["layer_pause"])) * sec
			print("  %-26s нужно %3.0f  всё %3.0f  есть %3.0f  %s  маршрут %s" % [order["title"], need, all, have,
				"не успел" if have < need else ("всё" if have >= all else "только заказ"), str(route)])
			rules.advance(need / sec)
			if have < need:
				rules.finish_caught(target, result["passed"])
				rules.minute = rules.order_to()
				rules.expire_order()
			else:
				rules.finish_success(target, (result["passed"] as Array).slice(0, 2), 0, true)
