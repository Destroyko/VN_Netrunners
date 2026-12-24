extends SceneTree
## Проверка чисел прототипа без окна:
##   godot --headless --path . -s res://tools/chase_map/chase_sim.gd
## 1) есть ли маршрут, лучший всегда; 2) что даёт порядок узлов; 3) сколько живёт одна и та же
## цепочка, если гонять её подряд; 4) что игрок разной скорости успевает на пяти заказах при шуме.

const Rules := preload("res://tools/chase_map/chase_rules.gd")
const Run := preload("res://tools/chase_map/chase_run.gd")

const STEP: float = 0.25
const READ_SECONDS: int = 60
const VALUABLE: int = 80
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


## Проиграть взлом по шагам: слои, чтение, файлы. Возвращает, сколько минут погони осталось (0 — поймали).
func _play(rules: Rules, order: Dictionary, route: Array[String], times: Dictionary, files: Array) -> float:
	var start: float = rules.minute
	rules.route = route.duplicate()
	var run := Run.new(rules, str(order["target"]))
	var sec: float = float(rules.cfg["seconds_per_minute"])
	for layer: String in order["layers"]:
		_act(run, float(times[layer]) / sec, rules.noise("puzzle"))
		run.pause()
	_act(run, READ_SECONDS / sec, rules.noise("read"))
	if order["goal"][0] == "del":
		_act(run, float(rules.cfg["delete_minutes"]), rules.noise("delete"))
	for file: Dictionary in files:
		_act(run, rules.load_minutes(file), rules.load_noise(file))
	rules.minute = start
	return run.minutes_left()


func _act(run: Run, minutes: float, noise: float) -> void:
	while minutes > 0.0 and not run.is_caught():
		run.advance(minf(STEP, minutes), noise)
		minutes -= STEP


func _orders() -> void:
	print("\n===== пять заказов: сколько минут погони осталось в конце, «-» — поймали =====")
	print("Чтение %d с. «Ценное» — файлы от $%d. Маршрут — сильнейшие из узлов за прошлые заказы и ПК ночного геймера." % [READ_SECONDS, VALUABLE])
	for speed: String in SPEEDS:
		print(speed)
		var rules := Rules.new(true)
		rules.nodes["home_d"]["owned"] = true
		while not rules.order().is_empty():
			var order: Dictionary = rules.order()
			rules.minute = maxf(rules.minute, rules.order_from())
			var goal: Array = []
			var valuable: Array = []
			var all: Array = []
			for file: Dictionary in order["files"]:
				if file.has("text"):
					continue
				if file["name"] == order["goal"][1]:
					if order["goal"][0] == "get":
						goal.append(file)
				else:
					all.append(file)
					if int(file["price"]) >= VALUABLE:
						valuable.append(file)
			var none: Array[String] = []
			var route: Array[String] = _greedy(rules, order["target"], rules.slots())
			var line: String = "  %-20s" % order["title"]
			for way: Array in [["без маршрута", none], ["маршрут", route]]:
				var path: Array[String] = []
				path.assign(way[1])
				line += "  %s: заказ %s, +ценное %s, +всё %s" % [way[0], _left(_play(rules, order, path, SPEEDS[speed], goal)),
					_left(_play(rules, order, path, SPEEDS[speed], goal + valuable)), _left(_play(rules, order, path, SPEEDS[speed], goal + all))]
			print(line)
			rules.finish_success(order["target"], route.slice(-2), 0, true)


func _left(minutes: float) -> String:
	return "%.0f" % minutes if minutes > 0.0 else "-"
