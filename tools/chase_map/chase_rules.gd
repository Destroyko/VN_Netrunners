extends RefCounted
## Правила прототипа карты погони: узлы, расписание, маршрут, засветка, заказы. Без сцен, поэтому
## их же гоняет симуляция (chase_sim.gd). Все числа — numbers.json.

const NUMBERS: String = "res://tools/chase_map/numbers.json"
const DAY: float = 1440.0

var cfg: Dictionary
## id → узел: поля из numbers.json плюс owned, tracker, known, exposed_at, locked_until, opened, alert.
var nodes: Dictionary = {}
var minute: float = 0.0
## Маршрут: первый — ближе к игроку, последний — ближе к цели, его погоня встретит первым.
var route: Array[String] = []
var order_index: int = 0
var money: int = 0
var exposure_on: bool = true
## Итоги заказов для последнего экрана: {title, done, money}.
var results: Array[Dictionary] = []
## Скачанные архивы: очередь на вскрытие (первый вскрывается) и то, что уже вскрыто.
var queue: Array[Dictionary] = []
var opened: Array[Dictionary] = []


func _init(with_exposure: bool = true) -> void:
	exposure_on = with_exposure
	cfg = JSON.parse_string(FileAccess.get_file_as_string(NUMBERS)) as Dictionary
	for raw: Dictionary in cfg["nodes"]:
		var node: Dictionary = raw.duplicate(true)
		node.merge({"owned": false, "tracker": false, "known": {}, "exposed_at": [],
			"locked_until": -1.0, "opened": 0, "alert": 0})
		nodes[node["id"]] = node
	for id: String in cfg["start_owned"]:
		nodes[id]["owned"] = true
	var start: Dictionary = cfg["start"]
	minute = at(int(start["day"]), float(start["hour"]))


static func at(day: int, hour: float) -> float:
	return (day - 1) * DAY + hour * 60.0


static func clock_text(value: float) -> String:
	var total: int = int(value)
	return "день %d, %02d:%02d" % [total / 1440 + 1, total / 60 % 24, total % 60]


# --- Узлы ----------------------------------------------------------------------

func online_at(id: String, when: float) -> bool:
	var hour: float = fposmod(when, DAY) / 60.0
	for span: Array in nodes[id]["online"]:
		if (hour >= span[0] and hour < span[1]) or hour + 24.0 < span[1]:
			return true
	return false


func is_online(id: String) -> bool:
	return online_at(id, minute)


## Сколько засветок ещё не сошло.
func exposure(id: String) -> int:
	if not exposure_on:
		return 0
	var cool: float = float(cfg["exposure"]["cool_hours"]) * 60.0
	var count: int = 0
	for when: float in nodes[id]["exposed_at"]:
		if minute - when < cool:
			count += 1
	return mini(count, int(cfg["exposure"]["max"]))


func hold(id: String) -> float:
	return float(cfg["hold"].get(nodes[id]["type"], 0)) * pow(float(cfg["exposure"]["factor"]), exposure(id))


func target_hold(id: String) -> float:
	return float(cfg["target_hold"][nodes[id]["type"]])


func can_relay(id: String) -> bool:
	return bool(nodes[id]["owned"]) and nodes[id]["type"] != "router"


func slots() -> int:
	var list: Array = cfg["slots"]
	return int(list[mini(order_index, list.size() - 1)])


## Щелчок по узлу: добавить в маршрут со стороны цели или убрать.
func toggle(id: String) -> bool:
	if route.has(id):
		route.erase(id)
		return true
	if not can_relay(id) or not is_online(id) or route.size() >= slots():
		return false
	route.append(id)
	return true


## Узлы маршрута, которые сейчас работают и не совпадают с целью.
func live_route(target: String) -> Array[String]:
	var live: Array[String] = []
	for id: String in route:
		if id != target and can_relay(id) and is_online(id):
			live.append(id)
	return live


# --- Время -----------------------------------------------------------------------

## Час виден в расписании, когда он закончился (docs/gameplay/network.md, «программа-наблюдатель»).
func advance(minutes: float) -> void:
	var from_hour: int = floori(minute / 60.0)
	minute += minutes
	_decrypt(minutes)
	for hour: int in range(from_hour, floori(minute / 60.0)):
		for id: String in nodes:
			var router: String = str(nodes[id].get("router", ""))
			if router != "" and bool(nodes[router]["tracker"]):
				nodes[id]["known"][hour % 24] = online_at(id, hour * 60.0)


func add_archive(file: Dictionary) -> void:
	queue.append({"name": file["name"], "inside": file["inside"],
		"left": float(file["mb"]) / float(cfg["decrypt_mb_per_hour"]) * 60.0})


func _decrypt(minutes: float) -> void:
	while not queue.is_empty() and minutes > 0.0:
		var first: Dictionary = queue[0]
		var spent: float = minf(minutes, float(first["left"]))
		first["left"] = float(first["left"]) - spent
		minutes -= spent
		if float(first["left"]) <= 0.0:
			queue.pop_front()
			opened.append(first)
			money += int(first["inside"][1])


# --- Заказы и цели -----------------------------------------------------------------

func order() -> Dictionary:
	var list: Array = cfg["orders"]
	return list[order_index] if order_index < list.size() else {}


func order_from() -> float:
	return at(int(order()["from"][0]), float(order()["from"][1]))


func order_to() -> float:
	return at(int(order()["to"][0]), float(order()["to"][1]))


func is_order_target(id: String) -> bool:
	return not order().is_empty() and order()["target"] == id and minute >= order_from() and minute < order_to()


## Заказ не успели: следующий.
func expire_order() -> bool:
	if order().is_empty() or minute < order_to():
		return false
	_close_order(false, 0)
	return true


func _close_order(done: bool, earned: int) -> void:
	results.append({"title": order()["title"], "done": done, "money": earned})
	order_index += 1


func layers(id: String) -> Array:
	if is_order_target(id):
		return order()["layers"]
	return cfg["optional"][nodes[id]["type"]]["layers"]


func has_chase(id: String) -> bool:
	return is_order_target(id) or bool(cfg["optional"][nodes[id]["type"]]["chase"])


## Почему узел нельзя взломать; пусто — можно.
func block_reason(id: String) -> String:
	var node: Dictionary = nodes[id]
	if bool(node["owned"]) and not is_order_target(id):
		return "уже твой"
	if not is_online(id):
		return "не в сети"
	if minute < float(node["locked_until"]):
		return "закрыт до %s" % clock_text(node["locked_until"])
	return ""


# --- Шум ------------------------------------------------------------------------------

func noise(action: String) -> float:
	return float(cfg["noise"][action])


func load_minutes(file: Dictionary) -> float:
	return float(cfg["load"]["start"]) + float(file["mb"]) / float(cfg["load"]["mb_per_minute"])


## Тяжёлый файл качается и дольше, и громче, поэтому цена веса растёт быстрее самого веса.
func load_noise(file: Dictionary) -> float:
	return minf(noise("load_base") + float(file["mb"]) / noise("load_mb"), noise("load_max"))


# --- Итоги взлома ----------------------------------------------------------------

## `passed` — узлы, до которых погоня дошла.
func _expose(passed: Array[String]) -> void:
	for id: String in passed:
		(nodes[id]["exposed_at"] as Array).append(minute)


## `for_order` запоминают на старте: окно заказа могло кончиться, пока шёл взлом.
func finish_success(target: String, passed: Array[String], for_order: bool) -> void:
	_expose(passed)
	nodes[target]["owned"] = true
	nodes[target]["opened"] = 0
	if for_order:
		var earned: int = int(order()["pay"])
		money += earned
		_close_order(true, earned)


## Ушёл сам или цель пропала из сети: вскрытое остаётся.
func finish_left(target: String, passed: Array[String]) -> void:
	_expose(passed)
	nodes[target]["locked_until"] = minute + float(cfg["leave_lock_hours"]) * 60.0


## Погоня дошла. Возвращает id сгоревшего узла: самый слабый в маршруте.
func finish_caught(target: String, passed: Array[String]) -> String:
	_expose(passed)
	nodes[target]["opened"] = 0
	nodes[target]["alert"] += 1
	nodes[target]["locked_until"] = minute + float(cfg["caught_lock_hours"]) * 60.0
	var burned: String = ""
	for id: String in passed:
		if burned == "" or hold(id) < hold(burned):
			burned = id
	if burned != "":
		nodes[burned]["owned"] = false
		nodes[burned]["opened"] = 0
		route.erase(burned)
	return burned
