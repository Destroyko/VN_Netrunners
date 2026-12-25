extends Node
## Бот-хаос по настоящим окнам: жмёт мышью и клавишами что попало в комнате, телефоне, инвентаре, меню паузы, на
## рабочем столе и в терминале. Ищет ошибки в журнале движка и зависания (docs/tech/testing.md, «Бот-хаос»).
## Запуск — `python tools/chaos.py --ui --seeds 1-12`: без окна и звука, со своей папкой данных.

const KEYS: Array = [KEY_ESCAPE, KEY_ESCAPE, KEY_Q, KEY_J, KEY_H, KEY_I, KEY_ENTER, KEY_SPACE, KEY_TAB, KEY_DOWN, KEY_BACKSPACE]
const LINES: Array = ["ls", "cd /home/work", "cat readme.txt", "rm *", "rm /home/work/*", "y", "n", "dc", "reboot", "help",
	"nodes", "history", "clear", "get *", "put /home/readme.txt", "mv *.txt /home/x", "cp * /home/y", "edit readme.txt",
	"rm /sys/theme.sys", "", "1234", "Макс", "qwerty", "../..", "connect 198.51.100.77", "pwd", "mkdir /home/a"]
const SCREENS: Array = [Screens.ROOM, Screens.DESKTOP, Screens.MAIN_MENU, Screens.SETTINGS, Screens.SAVES, Screens.ABOUT]
## Столько кадров подряд темно или часы стоят без причины — зависло.
const STUCK_FRAMES: int = 1500

class Errors extends Logger:
	var lines: PackedStringArray = []
	var context: String = ""
	var _lock := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _notify: bool,
			type: int, traces: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_WARNING:
			return
		_lock.lock()
		var where: String = "%s:%d %s" % [file, line, function]
		for trace: ScriptBacktrace in traces:
			where += " < " + trace.format().replace("\n", " ").left(500)
		lines.append("%s (%s) || %s" % [rationale if not rationale.is_empty() else code, where, context])
		_lock.unlock()

var _rng := RandomNumberGenerator.new()
var _errors := Errors.new()
var _hits: Dictionary = {}
var _trail: PackedStringArray = []
var _dark: int = 0
var _still: int = 0


func _ready() -> void:
	_run.call_deferred()


func _arg(key: String, fallback: int) -> int:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return int(arg.get_slice("=", 1))
	return fallback


func _run() -> void:
	var root: Window = get_tree().root
	get_parent().remove_child(self)
	root.add_child(self)
	process_mode = Node.PROCESS_MODE_ALWAYS
	root.size = Vector2i(1280, 720)
	var seed_value: int = _arg("seed", 1)
	_rng.seed = seed_value
	OS.add_logger(_errors)
	Engine.time_scale = 6.0
	# Без экрана затемнения выключены, а поломки прячутся как раз в них.
	ScreenVeil.animate = true
	PauseMenu.animate = true
	var day: int = seed_value % 6
	if day == 0:
		GameStart.begin()
		get_tree().change_scene_to_file(Screens.ROOM)
	else:
		LoadGame.from_day(get_tree(), day)
	await _frames(20)
	for i: int in _arg("steps", 600):
		if (ScreenVeil.is_dark() or NeedsManager.is_pass_out_pending()) and _rng.randi_range(0, 11) == 0:
			await _load_in_the_dark()
		else:
			_step()
		await _frames(_rng.randi_range(1, 6))
		_watch()
		if not _errors.lines.is_empty() and _errors.lines.size() > 12:
			break
	for line: String in _errors.lines:
		print("НАХОДКА ", line)
	print("HITS ", JSON.stringify(_hits))
	OS.remove_logger(_errors)
	get_tree().quit()


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame
		_dark = _dark + 1 if ScreenVeil.is_dark() else 0
		var held: bool = Clock.is_paused() and not DialogueManager.is_active() and not Clock.is_paused_by("menu") \
			and not NeedsManager.is_pass_out_pending()
		_still = _still + 1 if held else 0


## Загрузил день, пока экран гаснет или герой вырубается: прежнее действие в новую партию попасть не должно.
func _load_in_the_dark() -> void:
	var what: String = "затемнения" if ScreenVeil.is_dark() else "вырубания"
	var day: int = _rng.randi_range(1, 5)
	_did("загрузка дня %d посреди %s" % [day, what])
	_hit("загрузка посреди " + what)
	LoadGame.from_day(get_tree(), day)
	var place: String = Locations.current()
	var minute: int = Clock.total_minutes()
	var energy: float = Needs.energy()
	for i: int in 400:
		await get_tree().process_frame
		if not ScreenVeil.is_dark() and i > 30:
			break
	if ScreenVeil.is_dark():
		_note("НАХОДКА после загрузки экран остался чёрным")
	if Locations.current() != place or absi(Clock.total_minutes() - minute) > 60 or Needs.energy() > energy + 1.0:
		_note("НАХОДКА прежнее действие попало в загруженную игру: %s -> %s, минут %d, силы %.0f -> %.0f" % [place, Locations.current(),
			Clock.total_minutes() - minute, energy, Needs.energy()])


func _watch() -> void:
	if _dark > STUCK_FRAMES:
		_note("НАХОДКА экран остался чёрным")
		_dark = 0
	if _still > STUCK_FRAMES:
		_note("НАХОДКА часы стоят без причины: %s" % [Clock._pauses.keys()])
		_still = 0


func _note(text: String) -> void:
	print("%s | %s" % [text, _errors.context])


func _hit(what: String) -> void:
	_hits[what] = int(_hits.get(what, 0)) + 1


func _scene() -> String:
	var scene: Node = get_tree().current_scene
	return scene.scene_file_path.get_file().get_basename() if scene != null else "-"


func _did(what: String) -> void:
	_trail.append(what)
	_errors.context = "%s, %s, %s: %s" % [_scene(), Locations.current(), Clock.format_now(), " > ".join(_trail.slice(-14))]


func _step() -> void:
	# Мимо игры не уходим: новой партии и выхода из программы бот не просит.
	_hit("экран " + _scene())
	var roll: int = _rng.randi_range(0, 99)
	if DialogueManager.is_active() and roll < 60:
		_did("пробел")
		_key(KEY_SPACE)
	elif roll < 30 and get_tree().root.gui_get_focus_owner() is LineEdit:
		_type()
	elif roll < 62:
		_press_button()
	elif roll < 72:
		_did("клик наугад")
		_click(Vector2(_rng.randf() * 1280.0, _rng.randf() * 720.0), _rng.randi_range(0, 3) == 0)
	elif roll < 76:
		_drag()
	elif roll < 82:
		var key: int = KEYS[_rng.randi_range(0, KEYS.size() - 1)]
		_did("клавиша " + OS.get_keycode_string(key))
		_key(key)
	elif roll < 92:
		_type()
	elif roll < 95:
		_did("Ctrl+C")
		_key(KEY_C, true)
	elif roll < 97:
		_did("устал")
		Needs.set_energy(_rng.randf_range(0.2, 25.0))
	else:
		_did("прошёл час")
		Clock.tick(240.0 if not Clock.is_paused() else 0.0)


func _buttons(from: Node, list: Array[BaseButton]) -> void:
	for child: Node in from.get_children():
		# Экран ПК на мониторе в комнате — своя картинка: мышью до его кнопок не достать.
		if (child is Window and not (child as Window).visible) or child is SubViewport or child is PcScreen:
			continue
		if child is BaseButton and (child as BaseButton).is_visible_in_tree() and not (child as BaseButton).disabled \
				and not child.name in ["Quit", "NewGame"] and not child is LinkButton:
			list.append(child as BaseButton)
		_buttons(child, list)


## Куда тянет: к компьютеру, а за ним к окнам, где есть что сломать.
func _wanted() -> Array:
	if _scene() == "desktop":
		return ["Icon_terminal", "Icon_files", "Icon_mail", "Compose", "Reply", "Send", "Task_terminal"]
	if not PcSwitch.is_running():
		return ["Obj_to_desk", "Obj_system_block", "Power", "Continue"]
	return ["Obj_to_desk", "Obj_monitor", "Continue"]


## Клик мышью: достанется тому, что сверху, как у игрока.
func _press_button() -> void:
	var list: Array[BaseButton] = []
	_buttons(get_tree().root, list)
	if list.is_empty():
		return
	var button: BaseButton = list[_rng.randi_range(0, list.size() - 1)]
	# Половину времени тянет к компьютеру: там больше всего того, что можно сломать.
	var favourites: Array = list.filter(func(b: BaseButton) -> bool: return str(b.name) in _wanted())
	if not favourites.is_empty() and _rng.randi_range(0, 1) == 0:
		button = favourites[_rng.randi_range(0, favourites.size() - 1)]
	elif str(button.name) == "Leave" and _rng.randi_range(0, 2) > 0:
		return
	var rect: Rect2 = button.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, button.size)
	var at: Vector2 = rect.get_center()
	for i: int in 40:
		var local: Vector2 = Vector2(_rng.randf(), _rng.randf()) * button.size
		if button._has_point(local) if button.has_method("_has_point") else true:
			at = button.get_global_transform_with_canvas() * local
			break
	var label: String = str(button.name) if not str(button.name).begins_with("@") else str(button.get("text")).left(20)
	_did("[%s]" % label)
	_hit("кнопка " + label.rstrip("0123456789"))
	_click(at, _rng.randi_range(0, 11) == 0)


func _click(at: Vector2, right: bool) -> void:
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	get_tree().root.push_input(move)
	var under: Control = get_tree().root.gui_get_hovered_control()
	if under != null and under.name in ["Quit", "NewGame"]:
		return
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_RIGHT if right else MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = at
		event.global_position = at
		event.double_click = down and _rng.randi_range(0, 2) == 0
		get_tree().root.push_input(event)


func _controls(from: Node, list: Array[Control]) -> void:
	for child: Node in from.get_children():
		if (child is Window and not (child as Window).visible) or child is SubViewport or child is PcScreen:
			continue
		if (child is ItemCell or child is Tree or child is ItemList or child is AttachZone or child is DesktopWindow or child.name == "Wallpaper" \
				or str(child.name).begins_with("File_") or str(child.name) == "Obj_system_block") and (child as Control).is_visible_in_tree():
			list.append(child as Control)
		_controls(child, list)


## Перетащить: взять одно, бросить на другое.
func _drag() -> void:
	var list: Array[Control] = []
	_controls(get_tree().root, list)
	if list.size() < 2:
		return
	var ends: Array[Vector2] = []
	for i: int in 2:
		var control: Control = list[_rng.randi_range(0, list.size() - 1)]
		ends.append(control.get_global_transform_with_canvas() * (Vector2(_rng.randf(), _rng.randf()) * control.size))
		_did("тащит от " + str(control.name) if i == 0 else "бросает на " + str(control.name))
	_mouse(ends[0], true)
	for i: int in 6:
		var move := InputEventMouseMotion.new()
		move.position = ends[0].lerp(ends[1], i / 5.0)
		move.global_position = move.position
		move.relative = (ends[1] - ends[0]) / 5.0
		move.button_mask = MOUSE_BUTTON_MASK_LEFT
		get_tree().root.push_input(move)
	if get_tree().root.gui_is_dragging():
		_hit("перетаскивание")
	_mouse(ends[1], false)
	if get_tree().root.gui_is_drag_successful():
		_hit("перетаскивание принято")


func _mouse(at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = at
	event.global_position = at
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	get_tree().root.push_input(event)


func _key(code: int, ctrl: bool = false) -> void:
	# «Выход» и «Новая игра» под клавишей закончили бы партию.
	var focused: Control = get_tree().root.gui_get_focus_owner()
	if focused != null and focused.name in ["Quit", "NewGame"] and code in [KEY_ENTER, KEY_SPACE]:
		return
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code as Key
		event.physical_keycode = code as Key
		event.ctrl_pressed = ctrl
		event.pressed = down
		if code == KEY_SPACE:
			event.unicode = 32
		get_tree().root.push_input(event)


## Набрать строку там, где стоит курсор; консоли — ещё и адреса с паролями из заказов.
func _type() -> void:
	var field: LineEdit = get_tree().root.gui_get_focus_owner() as LineEdit
	if field == null or not field.editable:
		return
	var lines: Array = LINES.duplicate()
	for login: Array in WeekWalker.LOGINS.values():
		lines.append_array(["connect " + str((DataLoader.nodes()[str(login[0])] as Dictionary)["address"]), str(login[1])])
	var line: String = lines[_rng.randi_range(0, lines.size() - 1)]
	_did("набрал «%s»" % line)
	_hit("набор строки")
	field.text = line
	field.text_changed.emit(line)
	field.text_submitted.emit(line)
