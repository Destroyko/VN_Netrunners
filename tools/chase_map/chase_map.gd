extends Control
## Черновой прототип карты погони (M4, механика не утверждена):
##   godot --path . res://tools/chase_map/chase_map.tscn
## Живёт отдельно от игры: состояние игры не читает и не меняет, автосохранения выключены. Из игры
## взяты только окна головоломок. Правила — chase_rules.gd и chase_run.gd, числа — numbers.json.
## `-- check` — проходит пять заказов сам и кладёт снимки в tools/out/chase_*.png.

const Rules := preload("res://tools/chase_map/chase_rules.gd")
const Run := preload("res://tools/chase_map/chase_run.gd")
const ChaseView := preload("res://tools/chase_map/chase_map_view.gd")

const SIDE_WIDTH: float = 490.0
const LAYER_NAMES: Dictionary = {"dump": "дамп", "matrix": "матрица"}

var rules: Rules
var run: Run
## Цель текущего взлома; пусто — идёт подготовка.
var hacking: String = ""
var for_order: bool = false
var layers: Array = []
var files: Array = []
## Имена скачанных и удалённых файлов.
var got: Array[String] = []
## Что сейчас качается или удаляется; пусто — ничего.
var busy_file: Dictionary = {}
var busy_action: String = ""
var busy_left: float = 0.0
var folder: String = ""
var open_note: String = ""
## Сколько вскрытых архивов игроку уже показали.
var opened_seen: int = 0
var last_route: Array[String] = []
var puzzles_run: int = 0

var _top: Label
var _map: ChaseView
var _strip: HBoxContainer
var _estimate: Label
var _repeat: Button
var _side: VBoxContainer
var _card: RichTextLabel
var _card_buttons: HBoxContainer
var _card_id: String = "-"
var _noise_label: RichTextLabel
var _distance: ProgressBar
var _path_label: RichTextLabel
## Всё о погоне одним блоком: прячется, пока открыта головоломка, — там давит только её таймер.
var _chase_box: VBoxContainer
var _layers_label: Label
var _dialog: PuzzleDialog
var _file_rows: VBoxContainer
var _log: Label
var _log_lines: PackedStringArray = []


func _ready() -> void:
	SaveManager.autosave_enabled = false
	get_window().title = "Прототип: карта погони"
	_build()
	_show_intro()
	if OS.get_cmdline_user_args().has("check"):
		_check.call_deferred()


func _build() -> void:
	var back := ColorRect.new()
	back.color = Color("#0c0e12")
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	add_child(margin)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 12)
	margin.add_child(columns)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(left)
	_top = Label.new()
	left.add_child(_top)
	_map = ChaseView.new()
	_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map.clip_contents = true
	_map.node_clicked.connect(_on_node)
	left.add_child(_map)
	_strip = HBoxContainer.new()
	_strip.custom_minimum_size.y = 56
	left.add_child(_strip)
	var bottom := HBoxContainer.new()
	left.add_child(bottom)
	_estimate = Label.new()
	_estimate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_estimate.add_theme_font_size_override("font_size", 14)
	bottom.add_child(_estimate)
	_repeat = _button("Как в прошлый раз", _repeat_route, bottom)

	_side = VBoxContainer.new()
	_side.custom_minimum_size.x = SIDE_WIDTH
	_side.add_theme_constant_override("separation", 8)
	columns.add_child(_side)


# --- Общие кусочки интерфейса --------------------------------------------------------

func _clear_side() -> void:
	for child: Node in _side.get_children():
		_side.remove_child(child)
		child.queue_free()
	_card = null
	_card_buttons = null
	_noise_label = null
	_distance = null
	_path_label = null
	_chase_box = null
	_layers_label = null
	_dialog = null
	_file_rows = null
	_log = null


func _label(text: String, size_px: int = 15, color: Color = Color("#d5dae3")) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	_side.add_child(label)
	return label


func _button(text: String, action: Callable, parent: Node = null, enabled: bool = true) -> Button:
	var button := Button.new()
	button.text = text
	button.disabled = not enabled
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	(parent if parent != null else _side).add_child(button)
	return button


## Реальное время взлома: минуты погони в «м:сс».
func _real(minutes: float) -> String:
	var seconds: int = ceili(minutes * float(rules.cfg["seconds_per_minute"]))
	return "%d:%02d" % [seconds / 60, seconds % 60]


# --- Начало и конец ------------------------------------------------------------------

func _show_intro() -> void:
	rules = Rules.new(true)
	opened_seen = 0
	_map.rules = rules
	_clear_side()
	_label("Карта погони", 24, Color.WHITE)
	_label("Пять заказов. Погоня идёт от цели по твоему маршруту к твоему ПК, и её скорость зависит от шума. Дошла - взлом сорван, добыча пропала, самый слабый из пройденных узлов сгорел.")
	_label("• Ходить по папкам и читать тихо: погоня идёт медленно, но идёт. Ломать слои и удалять громко. Закачка тем громче, чем тяжелее файл.\n• Обычные файлы не стоят ничего. Но попадаются закрытые архивы .enc: внутри может быть ценное, а может и мусор, до вскрытия виден только размер. Дома они вскрываются сами, по одному, пока идёт время. Где искать, иногда подскажут письма.\n• Щелчок по своему узлу (зелёная рамка) ставит его в маршрут, ещё щелчок убирает. Лёгкую цель можно взять и без маршрута.\n• Офисы работают днём, домашние вечером, серверы всегда. Узел ушёл из сети - маршрут стал короче.\n• Чужой узел можно взломать для себя. Домашние и роутеры без погони.\n• На своём роутере ставится наблюдатель: он собирает часы работы соседей.\n• Время между взломами стоит, его двигаешь ты.")
	var toggle := CheckBox.new()
	toggle.text = "Засветка: пройденный погоней узел сутки держит вдвое хуже"
	toggle.button_pressed = true
	toggle.focus_mode = Control.FOCUS_NONE
	_side.add_child(toggle)
	_button("Начать", func() -> void:
		rules.exposure_on = toggle.button_pressed
		_plan("Группа дала тебе два узла и роутер квартала."))
	_refresh()


func _show_end() -> void:
	_map.target = ""
	last_route.clear()
	_clear_side()
	_label("Заказы кончились", 24, Color.WHITE)
	for result: Dictionary in rules.results:
		_label("%s %s: %s" % ["✓" if result["done"] else "✗", result["title"],
			"$%d" % result["money"] if result["done"] else "сорван"], 16,
			Color("#5fd27a") if result["done"] else Color("#ff4d4d"))
	# Дальше ждать нечего: довскрываем всё, что осталось.
	while not rules.queue.is_empty():
		rules.advance(float(rules.queue[0]["left"]) + 0.01)
	if not rules.opened.is_empty():
		_label("Архивы", 20, Color.WHITE)
	for archive: Dictionary in rules.opened:
		_label(_archive_line(archive), 14, Color("#5fd27a") if int(archive["inside"][1]) > 0 else Color("#8a93a3"))
	_label("Всего: $%d" % rules.money, 20, Color.WHITE)
	_button("Заново", _show_intro)
	_refresh()


# --- Подготовка ------------------------------------------------------------------------

func _plan(message: String = "") -> void:
	# Следующий маршрут собирают заново: старый занял бы ячейки узлами, которых уже нет в сети.
	if hacking != "":
		rules.route.clear()
	hacking = ""
	run = null
	_map.run = null
	message += _opened_text()
	while rules.expire_order():
		message += "\nВремя заказа вышло."
	if rules.order().is_empty():
		_show_end()
		return
	var order: Dictionary = rules.order()
	_map.target = str(order["target"]) if rules.minute >= rules.order_from() else ""
	_map.selected = _map.target
	_clear_side()
	if message.strip_edges() != "":
		_label(message.strip_edges(), 15, Color("#f0a53a"))
	_label("Заказ %d из 5: %s" % [rules.order_index + 1, order["title"]], 20, Color.WHITE)
	_label("%s\nЦель: %s, слоёв: %d. Оплата $%d.\nОкно: с %s до %s." % [order["text"],
		rules.nodes[order["target"]]["name"], (order["layers"] as Array).size(), int(order["pay"]),
		Rules.clock_text(rules.order_from()), Rules.clock_text(rules.order_to())])
	var row := HBoxContainer.new()
	_side.add_child(row)
	if rules.minute < rules.order_from():
		_button("Ждать начала заказа", func() -> void: _wait(rules.order_from() - rules.minute), row)
	_button("+1 час", func() -> void: _wait(60.0), row)
	_button("+20 минут", func() -> void: _wait(20.0), row)
	if not rules.queue.is_empty():
		var first: Dictionary = rules.queue[0]
		_label("Вскрывается %s: ещё %d ч %02d мин. Ждут очереди: %d." % [first["name"], int(first["left"]) / 60, int(first["left"]) % 60, rules.queue.size() - 1], 14, Color("#c9a6ff"))
	_side.add_child(HSeparator.new())
	_card = RichTextLabel.new()
	_card.bbcode_enabled = true
	_card.fit_content = true
	_card.custom_minimum_size.y = 170
	_side.add_child(_card)
	_card_buttons = HBoxContainer.new()
	_side.add_child(_card_buttons)
	_card_id = "-"
	_refresh()


## Что вскрылось с прошлого раза.
func _opened_text() -> String:
	var text: String = ""
	while opened_seen < rules.opened.size():
		text += "\n" + _archive_line(rules.opened[opened_seen])
		opened_seen += 1
	return text


func _archive_line(archive: Dictionary) -> String:
	var price: int = int(archive["inside"][1])
	return "%s вскрыт. Внутри: %s. %s" % [archive["name"], archive["inside"][0], "Продано за $%d." % price if price > 0 else "Не стоит ничего."]


func _wait(minutes: float) -> void:
	rules.advance(minutes)
	_plan()


func _on_node(id: String) -> void:
	if hacking != "" or _card == null:
		return
	_map.selected = id
	if id != _map.target and rules.can_relay(id) and not rules.toggle(id):
		_map.note(id, "не в сети" if not rules.is_online(id) else "ячейки заняты")
	_card_id = "-"
	_refresh()


## Карточка узла: наведённый важнее выбранного, кнопки всегда у выбранного.
func _refresh_card() -> void:
	if _card == null:
		return
	var id: String = _map.hovered if _map.hovered != "" else _map.selected
	if id == _card_id:
		return
	_card_id = id
	_card.text = _card_text(id) if id != "" else "[color=#6b7280]Наведи на узел, чтобы увидеть, что о нём известно.[/color]"
	for child: Node in _card_buttons.get_children():
		child.queue_free()
	var chosen: String = _map.selected
	if chosen == "":
		return
	var node: Dictionary = rules.nodes[chosen]
	var reason: String = rules.block_reason(chosen)
	if reason != "уже твой":
		_button("Взломать: %s%s" % [node["name"], "" if reason == "" else " (%s)" % reason],
			_start_hack.bind(chosen), _card_buttons, reason == "")
	if node["type"] == "router" and node["owned"] and not node["tracker"]:
		_button("Поставить наблюдателя", func() -> void:
			node["tracker"] = true
			_card_id = "-", _card_buttons)


func _card_text(id: String) -> String:
	var node: Dictionary = rules.nodes[id]
	var text: String = "[b]%s[/b], %s\n" % [node["name"], ChaseView.TYPE_NAMES[node["type"]]]
	if node["type"] != "router":
		text += "Держит погоню: %s мин" % String.num(rules.hold(id), 1).trim_suffix(".0")
		if rules.exposure(id) > 0:
			text += " [color=#f0a53a](засвечен ×%d)[/color]" % rules.exposure(id)
		text += "\n"
	if not node["owned"] or rules.is_order_target(id):
		var names: PackedStringArray = []
		for layer: String in rules.layers(id):
			names.append(_layer_name(layer))
		text += "Защита: %s. %s\n" % [", ".join(names), "Есть погоня." if rules.has_chase(id) else "Без погони."]
		if int(node["opened"]) > 0:
			text += "Уже вскрыто слоёв: %d\n" % node["opened"]
	if node["type"] == "router":
		return text + ("Наблюдатель собирает часы работы соседей." if node["tracker"] else "")
	return text + _schedule(node["known"])


## Две строки по 12 часов: зелёный - был в сети, красный - не был, точка - неизвестно.
func _schedule(known: Dictionary) -> String:
	if known.is_empty():
		return "[color=#6b7280]Когда в сети, неизвестно: нужен наблюдатель на роутере.[/color]"
	var text: String = "Часы в сети по данным наблюдателя:\n[font_size=13]"
	for part: int in 2:
		for hour: int in range(part * 12, part * 12 + 12):
			var color: String = "#4b5260"
			if known.has(hour):
				color = "#5fd27a" if known[hour] else "#a04040"
			text += "[color=%s]%02d%s[/color]  " % [color, hour, "■" if known.has(hour) else "·"]
		text += "\n"
	return text + "[/font_size]"


func _layer_name(layer: String) -> String:
	var kind: String = layer.rstrip("0123456789")
	return "%s %d" % [LAYER_NAMES[kind], int(layer.trim_prefix(kind)) - 1]


# --- Маршрут -----------------------------------------------------------------------------

func _refresh_strip() -> void:
	for child: Node in _strip.get_children():
		_strip.remove_child(child)
		child.queue_free()
	var busy: bool = hacking != ""
	_strip_text("МОЙ ПК")
	for index: int in rules.slots():
		_strip_text("◄")
		if index >= rules.route.size():
			_button("пусто", func() -> void: pass, _strip, false)
			continue
		var id: String = rules.route[index]
		if index > 0 and not busy:
			_button("⇄", _swap.bind(index), _strip).tooltip_text = "Поменять местами с соседом слева"
		var slot: Button = _button(str(rules.nodes[id]["name"]), _on_node.bind(id), _strip, not busy)
		# Пять ячеек должны влезать и в узкое окно: имена обрезаются, а не раздвигают карту.
		slot.clip_text = true
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.add_theme_font_size_override("font_size", 13)
		slot.tooltip_text = slot.text
		if not rules.is_online(id):
			slot.modulate = Color(1.0, 0.5, 0.5)
	_strip_text("◄ ЦЕЛЬ")
	_repeat.visible = not busy and not last_route.is_empty()


func _strip_text(text: String) -> void:
	var label := Label.new()
	label.text = text
	_strip.add_child(label)


func _swap(index: int) -> void:
	var id: String = rules.route[index]
	rules.route[index] = rules.route[index - 1]
	rules.route[index - 1] = id
	_refresh()


func _repeat_route() -> void:
	rules.route.clear()
	for id: String in last_route:
		rules.toggle(id)
	_refresh()


func _refresh() -> void:
	var target: String = _map.target
	_refresh_strip()
	var sum: float = float(rules.cfg["final_minutes"])
	for id: String in rules.live_route(target):
		sum += rules.hold(id)
	if target != "":
		sum += rules.target_hold(target)
		_estimate.text = "Погоня идёт справа налево. Запас %d мин при шуме ×1, если никто не выпадет." % roundi(sum)
	else:
		_estimate.text = "Погоня идёт справа налево. Заказ ещё не начался."
	_card_id = "-"


# --- Взлом -------------------------------------------------------------------------------

func _start_hack(id: String) -> void:
	hacking = id
	for_order = rules.is_order_target(id)
	layers = rules.layers(id)
	files = rules.order()["files"] if for_order else []
	got.clear()
	busy_file = {}
	busy_action = ""
	folder = ""
	open_note = ""
	_map.target = id
	_map.selected = id
	last_route = rules.route.duplicate()
	run = Run.new(rules, id) if rules.has_chase(id) else null
	_map.run = run
	_log_lines.clear()
	_clear_side()
	if run != null:
		_chase_box = VBoxContainer.new()
		_side.add_child(_chase_box)
		_noise_label = _rich(_chase_box)
		_distance = ProgressBar.new()
		_distance.max_value = run.minutes_left()
		_distance.show_percentage = false
		_distance.custom_minimum_size.y = 14
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color("#ff4d4d")
		_distance.add_theme_stylebox_override("fill", fill)
		_chase_box.add_child(_distance)
		_path_label = _rich(_chase_box)
		_refresh_path()
	else:
		_label("Здесь за тобой никто не гонится", 18)
	_layers_label = _label("", 15)
	_log = _label("", 13, Color("#f0a53a"))
	_log.custom_minimum_size.y = 40
	_button("Отключиться", _leave)
	_refresh_strip()
	_estimate.text = "Погоня идёт справа налево." if run != null else ""
	_next_layer()


func _next_layer() -> void:
	_close_dialog()
	var opened: int = int(rules.nodes[hacking]["opened"])
	if opened >= layers.size():
		if files.is_empty():
			_win()
		else:
			_show_files()
		return
	var layer: String = layers[opened]
	var level: int = mini(int(layer[-1]) + int(rules.nodes[hacking]["alert"]), PuzzleLevels.MAX_LEVEL)
	puzzles_run += 1
	var seed_value: int = hash("%s %d %d" % [hacking, puzzles_run, Time.get_ticks_msec()])
	var request: Dictionary = {"node": "", "difficulty": level, "seed": seed_value}
	if layer.begins_with("dump"):
		request["puzzle"] = DumpPuzzle.generate(level, seed_value)
	else:
		request["puzzle"] = MatrixPuzzle.generate_round(level, seed_value, 0)
	_dialog = PuzzleDialog.new()
	_dialog.setup(request)
	# Выход из взлома здесь один — «Отключиться».
	(_dialog.get_node("Exit") as Button).hide()
	_dialog.finished.connect(_on_puzzle)
	_side.add_child(_dialog)
	if _chase_box != null:
		_chase_box.hide()
	_log.hide()


func _on_puzzle(gained: int) -> void:
	if hacking == "":
		return
	if gained > 0:
		rules.nodes[hacking]["opened"] += 1
		if run != null:
			run.pause()
			_say("Слой вскрыт, погоня сбилась на %d мин." % int(rules.cfg["layer_pause"]))
	else:
		_say("Не вышло, защита сменилась.")
	_between_layers.call_deferred()


## Головоломка закрылась: видно погоню, и игрок решает, ломать дальше или уйти.
func _between_layers() -> void:
	if hacking == "":
		return
	_close_dialog()
	var opened: int = int(rules.nodes[hacking]["opened"])
	if opened >= layers.size():
		_next_layer()
		return
	var button: Button = _button("Ломать слой: %s" % _layer_name(layers[opened]), func() -> void: pass)
	button.custom_minimum_size.y = 48
	button.pressed.connect(func() -> void:
		button.queue_free()
		_next_layer())


func _close_dialog() -> void:
	if _dialog != null:
		_dialog.queue_free()
		_dialog = null
	if _chase_box != null:
		_chase_box.show()
	_log.show()


func _show_files() -> void:
	folder = str(files[0]["dir"])
	_file_rows = VBoxContainer.new()
	_side.add_child(_file_rows)
	_refresh_files()


## Папки, файлы открытой папки и записка. Перерисовываем целиком: файлов единицы.
func _refresh_files() -> void:
	for child: Node in _file_rows.get_children():
		_file_rows.remove_child(child)
		child.queue_free()
	var goal: Array = rules.order()["goal"]
	var tabs := HFlowContainer.new()
	_file_rows.add_child(tabs)
	var seen: PackedStringArray = []
	for file: Dictionary in files:
		var dir: String = file["dir"]
		if not seen.has(dir):
			seen.append(dir)
			var tab: Button = _button(("▼ " if dir == folder else "▶ ") + dir, _open_folder.bind(dir), tabs)
			tab.modulate = Color.WHITE if dir == folder else Color(0.7, 0.7, 0.7)
	for file: Dictionary in files:
		if file["dir"] == folder:
			_file_row(file, goal)
	if not busy_file.is_empty():
		var row := HBoxContainer.new()
		row.name = "Busy"
		_file_rows.add_child(row)
		var bar := ProgressBar.new()
		bar.name = "Bar"
		bar.max_value = _busy_total()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(bar)
		_button("Прервать", _stop_busy, row)
	_button("Уйти с добычей" if got.has(goal[1]) else "Уйти (сначала заказ: %s %s)" % [
		"скачать" if goal[0] == "get" else "удалить", goal[1]], _win, _file_rows, got.has(goal[1]) and busy_file.is_empty())
	for file: Dictionary in files:
		if file.has("text") and file["name"] == open_note:
			var note := Label.new()
			note.text = "%s\n\n%s" % [file["name"], file["text"]]
			note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			note.add_theme_color_override("font_color", Color("#e8dfc0"))
			_file_rows.add_child(note)


func _file_row(file: Dictionary, goal: Array) -> void:
	var row := HBoxContainer.new()
	_file_rows.add_child(row)
	var name_label := Label.new()
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.text = ("✓ " if got.has(file["name"]) else "") + str(file["name"])
	if file["name"] == goal[1]:
		name_label.add_theme_color_override("font_color", Color("#f0a53a"))
	row.add_child(name_label)
	if file.has("text"):
		_button("Читать", _read.bind(str(file["name"])), row)
		return
	var weight := Label.new()
	weight.text = "%d МБ " % int(file["mb"])
	weight.add_theme_color_override("font_color", Color("#8a93a3"))
	row.add_child(weight)
	# Обычный файл: герой его не откроет, группа не купит.
	if not file.has("inside") and file["name"] != goal[1]:
		name_label.add_theme_color_override("font_color", Color("#6b7280"))
		return
	weight.text += " %s " % _real(rules.load_minutes(file))
	if file.has("inside"):
		name_label.add_theme_color_override("font_color", Color("#c9a6ff"))
	var free: bool = busy_file.is_empty() and not got.has(file["name"])
	if goal[0] == "del" and file["name"] == goal[1]:
		_button("Удалить", _begin.bind(file, "delete"), row, free)
	else:
		_button("Скачать", _begin.bind(file, "load"), row, free)


func _open_folder(dir: String) -> void:
	folder = dir
	_refresh_files()


func _read(file_name: String) -> void:
	open_note = file_name
	_refresh_files()


func _begin(file: Dictionary, action: String) -> void:
	busy_file = file
	busy_action = action
	busy_left = _busy_total()
	_refresh_files()


func _stop_busy() -> void:
	busy_file = {}
	_refresh_files()


func _busy_total() -> float:
	return float(rules.cfg["delete_minutes"]) if busy_action == "delete" else rules.load_minutes(busy_file)


## Самое громкое из того, что происходит сейчас.
func _noise() -> float:
	if _dialog != null:
		return rules.noise("puzzle")
	if busy_file.is_empty():
		return rules.noise("read")
	return rules.noise("delete") if busy_action == "delete" else rules.load_noise(busy_file)


func _rich(parent: Node) -> RichTextLabel:
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


## Строка над головоломкой: где погоня и кто ещё между ней и игроком.
func _refresh_path() -> void:
	var parts: PackedStringArray = []
	var here: String = {Run.AT_TARGET: "цель", Run.AT_NODE: "", Run.AT_FINAL: "идёт к тебе"}.get(run.stage, "")
	if run.stage == Run.AT_NODE:
		here = str(rules.nodes[run.current]["name"])
	parts.append("[color=#ff4d4d]● %s[/color]" % here)
	for index: int in range(run.chain.size() - 1, -1, -1):
		if run.chain[index] != run.current:
			parts.append("[color=#4bb8e8]%s[/color]" % rules.nodes[run.chain[index]]["name"])
	parts.append("мой ПК")
	_path_label.text = "[font_size=13]%s[/font_size]" % " ▸ ".join(parts)


func _say(text: String) -> void:
	_log_lines.append(text)
	if _log != null:
		_log.text = "\n".join(_log_lines.slice(-2))


func _win() -> void:
	var id: String = hacking
	var taken: PackedStringArray = []
	for file: Dictionary in files:
		if file.has("inside") and got.has(file["name"]):
			rules.add_archive(file)
			taken.append(str(file["name"]))
	rules.finish_success(id, _passed(), for_order)
	var text: String = "%s теперь твой." % rules.nodes[id]["name"]
	if for_order:
		text = "Заказ выполнен: $%d. " % rules.results[-1]["money"] + text
	if not taken.is_empty():
		text += "\nАрхивы у тебя: %s." % ", ".join(taken)
	_plan(text + _exposed_text())


func _leave() -> void:
	var id: String = hacking
	if run == null:
		_plan("Ты отключился. Вскрытые слои остались.")
		return
	rules.finish_left(id, _passed())
	_plan("Ты отключился. Вскрытые слои остались, цель закрылась до %s." % Rules.clock_text(rules.nodes[id]["locked_until"]) + _exposed_text())


func _caught() -> void:
	var id: String = hacking
	var burned: String = rules.finish_caught(id, _passed())
	var text: String = "Погоня дошла, взлом сорван. Цель закрыта до %s, защита стала злее." % Rules.clock_text(rules.nodes[id]["locked_until"])
	if burned != "":
		text += "\nСгорел узел: %s. Брать его придётся с нуля." % rules.nodes[burned]["name"]
	_plan(text)


func _passed() -> Array[String]:
	return run.passed if run != null else ([] as Array[String])


func _exposed_text() -> String:
	if not rules.exposure_on or _passed().is_empty():
		return ""
	var names: PackedStringArray = []
	for id: String in _passed():
		names.append(str(rules.nodes[id]["name"]))
	return "\nЗасветились: %s." % ", ".join(names)


func _process(delta: float) -> void:
	_top.text = "%s    $%d    заказ %d из 5    засветка %s" % [Rules.clock_text(rules.minute), rules.money,
		mini(rules.order_index + 1, 5), "включена" if rules.exposure_on else "выключена"]
	if hacking == "":
		_refresh_card()
		return
	var minutes: float = delta / float(rules.cfg["seconds_per_minute"])
	if run != null:
		var noise: float = _noise()
		for event: String in run.advance(minutes, noise):
			_on_chase(event)
		if run.is_caught():
			_caught()
			return
		_distance.max_value = maxf(_distance.max_value, run.minutes_left())
		_distance.value = run.minutes_left()
		if noise <= rules.noise("read"):
			_noise_label.text = "[color=#5fd27a]Тихо, погоня идёт медленно, до тебя %s[/color]" % _real(run.minutes_left() / noise)
		else:
			_noise_label.text = "[color=#ff4d4d]Шум ×%.1f, до тебя %s[/color]" % [noise, _real(run.minutes_left() / noise)]
	else:
		rules.advance(minutes)
	_layers_label.text = "%s. Слоёв вскрыто: %d из %d" % [rules.nodes[hacking]["name"], int(rules.nodes[hacking]["opened"]), layers.size()]
	if not rules.is_online(hacking):
		_leave()
		_map.note(_map.target, "цель выключили")
		return
	if not busy_file.is_empty():
		busy_left -= minutes
		(_file_rows.get_node("Busy/Bar") as ProgressBar).value = _busy_total() - busy_left
		if busy_left <= 0.0:
			got.append(str(busy_file["name"]))
			busy_file = {}
			_refresh_files()


func _on_chase(event: String) -> void:
	var parts: PackedStringArray = event.split(":")
	match parts[0]:
		"dropped":
			_map.note(parts[1], "ушёл из сети")
			_say("%s ушёл из сети, маршрут короче." % rules.nodes[parts[1]]["name"])
			_refresh_strip()
		"final":
			_say("Узлов больше нет, погоня идёт прямо к тебе!")
		"caught", "passed":
			return
	_refresh_path()


# --- Самопроверка (`-- check`) ---------------------------------------------------------------

func _check() -> void:
	await _shot("intro")
	Engine.time_scale = 12.0
	_press("Начать")
	await _click_node("router_home")
	_press("Поставить наблюдателя")
	await _shot("plan")
	var hacks: int = 0
	while not rules.order().is_empty() and hacks < 20:
		hacks += 1
		if rules.minute < rules.order_from():
			# Перед ночным заказом берём ночной узел, как подсказывает текст заказа.
			if rules.order_index == 3 and not rules.nodes["home_d"]["owned"]:
				rules.advance(maxf(0.0, Rules.at(2, 22.5) - rules.minute))
				_plan()
				await _shot("decrypt")
				await _click_node("home_d")
				await _hack("Взломать", 0)
				continue
			_press("Ждать начала")
		# Готовимся, как внимательный игрок: свободные домашние ПК берутся без погони.
		if rules.order_index >= 2:
			for id: String in rules.nodes:
				if id != rules.order()["target"] and rules.nodes[id]["type"] == "home" and rules.block_reason(id) == "":
					await _click_node(id)
					await _hack("Взломать", 0)
		if hacks == 1:
			await _click_node(_map.target)
			_press("Взломать")
			await get_tree().create_timer(5.0).timeout
			_press("Отключиться")
			print("отключился: ", rules.block_reason(_map.target))
		if not rules.is_online(rules.order()["target"]) or rules.block_reason(rules.order()["target"]) != "":
			_press("+1 час")
			continue
		for id: String in rules.nodes:
			if id != _map.target and rules.can_relay(id) and rules.is_online(id) and not rules.route.has(id):
				await _click_node(id)
		await _click_node(_map.target)
		await _shot("route%d" % (rules.order_index + 1))
		await _hack("Взломать", rules.order_index + 1)
	Engine.time_scale = 1.0
	await _shot("end")
	print("архивы: ", rules.opened.map(func(a: Dictionary) -> String: return "%s $%d" % [a["name"], int(a["inside"][1])]))
	print("итоги: ", rules.results, " $", rules.money)
	get_tree().quit()


## Головоломки «решает» ожиданием средней длины, добычу берёт, пока есть запас.
func _hack(button: String, number: int) -> void:
	_press(button)
	var solve: Dictionary = {"dump2": 38, "dump3": 46, "dump4": 56, "matrix2": 25, "matrix3": 30, "matrix4": 40}
	while hacking != "":
		if _dialog != null:
			var layer: String = layers[int(rules.nodes[hacking]["opened"])]
			await get_tree().create_timer(float(solve[layer])).timeout
			if hacking == "":
				break
			if number > 0:
				await _shot("hack%d_%s" % [number, layer])
			if hacking != "" and _dialog != null:
				_dialog.finished.emit(1)
				await get_tree().process_frame
				await get_tree().process_frame
				if _dialog == null and _file_rows == null and hacking != "":
					if number == 3:
						await _shot("between")
					_press("Ломать слой")
		elif _file_rows != null and busy_file.is_empty():
			var next: Dictionary = _bot_file()
			if next.is_empty():
				_win()
			else:
				if got.is_empty():
					for file: Dictionary in files:
						if file.has("text"):
							_open_folder(str(file["dir"]))
							_read(str(file["name"]))
							await get_tree().create_timer(45.0).timeout
					await _shot("read%d" % number)
				if hacking == "":
					break
				var action: String = "delete" if next["name"] == rules.order()["goal"][1] and rules.order()["goal"][0] == "del" else "load"
				_open_folder(str(next["dir"]))
				_begin(next, action)
				await get_tree().create_timer(2.0).timeout
				if next.has("inside"):
					await _shot("load%d" % number)
		await get_tree().process_frame
	print("заказ %d: %s | $%d" % [number, Rules.clock_text(rules.minute), rules.money])
	for child: Node in _side.get_children():
		if child is Label:
			print("   ", (child as Label).text.replace("\n", " / "))
			break


## Сначала заказ, потом архивы, что по запасу ещё влезает.
func _bot_file() -> Dictionary:
	for file: Dictionary in files:
		if file["name"] == rules.order()["goal"][1] and not got.has(file["name"]):
			return file
	for file: Dictionary in files:
		if file.has("inside") and not got.has(file["name"]) \
				and rules.load_minutes(file) * rules.load_noise(file) + 2.0 < run.minutes_left():
			return file
	return {}


func _press(text: String) -> void:
	for button: Node in find_children("*", "Button", true, false):
		if (button as Button).text.begins_with(text) and not button.is_queued_for_deletion() and not (button as Button).disabled:
			(button as Button).pressed.emit()
			return
	push_error("нет кнопки: " + text)


## Настоящий щелчок мышью по карте.
func _click_node(id: String) -> void:
	await get_tree().process_frame
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = _map.global_position + _map.center(id)
		event.global_position = event.position
		get_viewport().push_input(event, true)
	await get_tree().process_frame
	await get_tree().process_frame


func _shot(step: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://tools/out/chase_%s.png" % step)
