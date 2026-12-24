class_name DebugConsole
extends CanvasLayer
## Интерфейс отладочной консоли: поле ввода, журнал, история команд.
## Открывается и закрывается клавишей F1. Только в отладочной сборке.
##
## Логики игры здесь нет: строка уходит в DebugCommands, ответ печатается в журнал.

const SCENE: String = "res://src/debug/debug_console.tscn"
const TOGGLE_KEY: Key = KEY_F1
const HISTORY_LIMIT: int = 50

@onready var _panel: PanelContainer = $Panel
@onready var _log: RichTextLabel = $Panel/Rows/Log
@onready var _entry: LineEdit = $Panel/Rows/Input

var _history: PackedStringArray = []
var _history_pos: int = -1


## Консоль на экране `to`: главное меню, комната, рабочий стол.
static func attach(to: Node) -> void:
	if OS.is_debug_build():
		to.add_child((load(SCENE) as PackedScene).instantiate())


func _ready() -> void:
	# Консоль работает и когда игра на паузе.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel.visible = false
	_entry.text_submitted.connect(_on_submitted)
	_print_line("Консоль разработчика. F1 — закрыть, help — список команд.")


func _input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	# У стола и у комнаты консоль своя: пока экран спрятан, она молчит.
	var owner_ui: CanvasItem = get_parent() as CanvasItem
	if owner_ui != null and not owner_ui.is_visible_in_tree():
		return

	if key_event.keycode == TOGGLE_KEY:
		_toggle()
		get_viewport().set_input_as_handled()
		return

	if not _panel.visible:
		return

	# Стрелки вверх-вниз — история команд.
	if key_event.keycode == KEY_UP:
		_step_history(-1)
		get_viewport().set_input_as_handled()
	elif key_event.keycode == KEY_DOWN:
		_step_history(1)
		get_viewport().set_input_as_handled()


func _toggle() -> void:
	_panel.visible = not _panel.visible
	if _panel.visible:
		_entry.grab_focus()
	else:
		_entry.release_focus()


func _on_submitted(text: String) -> void:
	_entry.clear()
	if text.strip_edges().is_empty():
		return
	_remember(text)
	_print_line("> " + text)
	SessionLog.write("f1", text)
	var output: String = _run(text)
	if not output.is_empty():
		_print_line(output)


func _print_line(text: String) -> void:
	_log.append_text(text + "\n")


func _remember(text: String) -> void:
	_history.append(text)
	if _history.size() > HISTORY_LIMIT:
		_history = _history.slice(_history.size() - HISTORY_LIMIT)
	_history_pos = _history.size()


func _step_history(delta: int) -> void:
	if _history.is_empty():
		return
	_history_pos = clampi(_history_pos + delta, 0, _history.size())
	if _history_pos == _history.size():
		_entry.clear()
	else:
		_entry.text = _history[_history_pos]
		_entry.caret_column = _entry.text.length()


## `play` нужен рабочий стол, а не чистая логика, поэтому команда обрабатывается здесь:
## консоль — ребёнок стола и просит его открыть окно головоломки.
func _play(text: String) -> String:
	var desktop: Desktop = get_parent() as Desktop
	if desktop == null:
		return "play работает только на рабочем столе"
	var args: PackedStringArray = text.split(" ", false).slice(1)
	var kind: String = args[0].to_lower() if args.size() > 0 else "password"
	if not ["password", "matrix", "dump"].has(kind):
		return str(DebugCommands.HELP["play"])
	var level: int = int(args[1]) if args.size() > 1 and args[1].is_valid_int() else 2
	level = clampi(level, PuzzleLevels.MIN_LEVEL, PuzzleLevels.MAX_LEVEL)
	var seed_value: int = int(args[2]) if args.size() > 2 and args[2].is_valid_int() else Rng.stream("debug").randi()
	if not desktop.play_puzzle(kind, level, seed_value):
		return "головоломка уже открыта"
	if not desktop.practice_finished.is_connected(_on_practice_finished):
		desktop.practice_finished.connect(_on_practice_finished)
	_toggle()
	return "%s, уровень %d, сид %d" % [kind, level, seed_value]


## Команды, которым нужен не чистый разбор, а живая игра: окно на столе, снимок экрана.
func _run(text: String) -> String:
	var command: String = text.strip_edges().to_lower()
	if command.begins_with("play"):
		return _play(text)
	if command.begins_with("day "):
		var error: String = LoadGame.from_day(get_tree(), int(command.trim_prefix("day ")))
		return error if not error.is_empty() else "утро дня"
	if command == "bug" or command.begins_with("bug "):
		var folder: String = SessionLog.snapshot(text.strip_edges().substr(3).strip_edges())
		return "снимок: %s" % folder if not folder.is_empty() else "журнал выключен (не отладочная сборка)"
	return DebugCommands.run(text)


func _on_practice_finished(gained: int) -> void:
	_print_line("тренировка закончена: слоёв %d" % gained)
