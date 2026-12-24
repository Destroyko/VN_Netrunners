extends Control
## Карта прототипа: квадратики узлов, линии сети, маршрут и погоня. Только рисует и сообщает о
## щелчках, правил здесь нет.

const Rules := preload("res://tools/chase_map/chase_rules.gd")
const Run := preload("res://tools/chase_map/chase_run.gd")

signal node_clicked(id: String)

const BOX: Vector2 = Vector2(124, 46)
const HOME_AT: Vector2 = Vector2(0.09, 0.90)
const TYPE_NAMES: Dictionary = {"home": "домашний", "office": "офис", "server": "сервер", "router": "роутер"}
const C_BACK: Color = Color("#12151b")
const C_LINK: Color = Color("#2b313c")
const C_TEXT: Color = Color("#d5dae3")
const C_DIM: Color = Color("#6b7280")
const C_OWNED: Color = Color("#5fd27a")
const C_ROUTE: Color = Color("#4bb8e8")
const C_TARGET: Color = Color("#f0a53a")
const C_CHASE: Color = Color("#ff4d4d")
## Доля отрезка, за которую точка погони доезжает до узла; остальное время узел её держит.
const TRAVEL: float = 0.18

var rules: Rules
var run: Run
var target: String = ""
var selected: String = ""
var hovered: String = ""
## id → сколько секунд ещё подписывать событие у узла.
var _notes: Dictionary = {}
var _pulse: float = 0.0


func _ready() -> void:
	mouse_exited.connect(func() -> void: hovered = "")


func note(id: String, text: String) -> void:
	_notes[id] = {"text": text, "left": 3.0}


func _process(delta: float) -> void:
	_pulse += delta
	for id: String in _notes.keys():
		_notes[id]["left"] -= delta
		if float(_notes[id]["left"]) <= 0.0:
			_notes.erase(id)
	queue_redraw()


func center(id: String) -> Vector2:
	if id == "":
		return HOME_AT * size
	return Vector2(float(rules.nodes[id]["x"]), float(rules.nodes[id]["y"])) * size


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		hovered = _hit((event as InputEventMouseMotion).position)
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
		var id: String = _hit(button.position)
		if id != "":
			node_clicked.emit(id)


func _hit(at: Vector2) -> String:
	for id: String in rules.nodes:
		if Rect2(center(id) - BOX / 2.0, BOX).has_point(at):
			return id
	return ""


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), C_BACK)
	if rules == null:
		return
	for id: String in rules.nodes:
		var router: String = str(rules.nodes[id].get("router", ""))
		if router != "":
			draw_line(center(id), center(router), C_LINK, 1.0, true)
	_draw_route()
	_draw_home()
	for id: String in rules.nodes:
		_draw_node(id)
	_draw_chase()
	for id: String in _notes:
		_text(center(id) - Vector2(0, BOX.y / 2.0 + 8.0), str(_notes[id]["text"]), 13, C_CHASE)


## Точки маршрута от игрока к цели.
func _path() -> Array[String]:
	var path: Array[String] = [""]
	if run != null:
		for id: String in run.chain:
			path.append(id)
		# Узел, который погоня уже прошла, из цепочки выбыл.
		if run.stage == Run.AT_TARGET:
			path.append(run.target)
	else:
		path.append_array(rules.live_route(target))
		if target != "":
			path.append(target)
	return path


func _draw_route() -> void:
	var path: Array[String] = _path()
	for index: int in path.size() - 1:
		draw_line(center(path[index]), center(path[index + 1]), C_ROUTE, 3.0, true)
	if run == null:
		return
	var trail: Array[String] = [run.target]
	for id: String in run.passed:
		if not run.dropped.has(id) or id == run.current:
			trail.append(id)
	for index: int in trail.size() - 1:
		if trail[index + 1] != run.current:
			draw_line(center(trail[index]), center(trail[index + 1]), C_CHASE, 3.0, true)


func _draw_home() -> void:
	var rect := Rect2(center("") - BOX / 2.0, BOX)
	draw_rect(rect, Color("#1d3a4a"))
	draw_rect(rect, C_ROUTE, false, 2.0)
	_text(center("") + Vector2(0, 5), "МОЙ ПК", 15, Color.WHITE)


func _draw_node(id: String) -> void:
	var node: Dictionary = rules.nodes[id]
	var on: bool = rules.is_online(id)
	var rect := Rect2(center(id) - BOX / 2.0, BOX)
	var fill := Color("#1c2029")
	if node["type"] == "server":
		fill = Color("#2a2440")
	elif node["type"] == "office":
		fill = Color("#1d2b3a")
	elif node["type"] == "home":
		fill = Color("#2b2a20")
	draw_rect(rect, fill if on else Color("#15171c"))
	var border: Color = C_LINK
	if id == target:
		border = C_TARGET
	elif rules.route.has(id):
		border = C_ROUTE
	elif node["owned"]:
		border = C_OWNED
	draw_rect(rect, border if on else Color(border, 0.4), false, 3.0 if id == target or id == selected else 2.0)
	if id == hovered:
		draw_rect(rect.grow(3.0), Color(1, 1, 1, 0.35), false, 1.0)
	_text(center(id) - Vector2(0, 5), str(node["name"]), 12, C_TEXT if on else C_DIM)
	_text(center(id) + Vector2(0, 14), _status(id, on), 11, _status_color(id, on))


func _status(id: String, on: bool) -> String:
	if not on:
		return "не в сети"
	if id == target:
		return "ЦЕЛЬ"
	if rules.nodes[id]["type"] == "router":
		if rules.nodes[id]["tracker"]:
			return "наблюдатель стоит"
		return "роутер, твой" if rules.nodes[id]["owned"] else "роутер"
	if not rules.nodes[id]["owned"]:
		return str(TYPE_NAMES[rules.nodes[id]["type"]]) + ", чужой"
	var minutes: String = String.num(rules.hold(id), 1).trim_suffix(".0")
	return minutes + " мин, засвечен" if rules.exposure(id) > 0 else "держит %s мин" % minutes


func _status_color(id: String, on: bool) -> Color:
	if not on:
		return C_DIM
	if id == target or (rules.nodes[id]["owned"] and rules.exposure(id) > 0):
		return C_TARGET
	return C_OWNED if rules.nodes[id]["owned"] else C_DIM


## Точка едет к узлу, потом узел её держит: рамка вокруг него заполняется красным.
func _draw_chase() -> void:
	if run == null:
		return
	var share: float = run.progress()
	var from: Vector2 = center(run.target)
	for id: String in run.passed:
		if id != run.current and not run.dropped.has(id):
			from = center(id)
	var dot: Vector2 = from
	match run.stage:
		Run.AT_TARGET:
			_ring(run.target, share)
		Run.AT_NODE:
			var goal: Vector2 = center(run.current)
			dot = from.lerp(goal, clampf(share / TRAVEL, 0.0, 1.0))
			draw_line(from, dot, C_CHASE, 3.0, true)
			_ring(run.current, clampf((share - TRAVEL) / (1.0 - TRAVEL), 0.0, 1.0))
		_:
			dot = from.lerp(center(""), share if run.stage == Run.AT_FINAL else 1.0)
			draw_line(from, dot, C_CHASE, 3.0, true)
	draw_circle(dot, 7.0 + 2.0 * sin(_pulse * 8.0), C_CHASE)


func _ring(id: String, share: float) -> void:
	var rect := Rect2(center(id) - BOX / 2.0, BOX).grow(5.0)
	draw_rect(rect, Color(C_CHASE, 0.3), false, 2.0)
	draw_rect(Rect2(rect.position + Vector2(0, rect.size.y), Vector2(rect.size.x * share, 5.0)), C_CHASE)


func _text(at: Vector2, text: String, font_size: int, color: Color) -> void:
	var font: Font = get_theme_default_font()
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, at - Vector2(width / 2.0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
