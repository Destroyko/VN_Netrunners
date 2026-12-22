extends SceneTree
## Сколько строк занимает каждая реплика в окне диалога — настоящим шрифтом и шириной окна.
##   godot --headless --path . -s tools/line_lengths.gd -- [размер шрифта] [ширина текста, px]
## Без аргументов — как в игре. Считает data/dialogues/ и сценарий docs/story/script/, печатает
## распределение и реплики, которые не помещаются (docs/story/voice.md, «Длина реплики»).

const SPEAKER: String = "^([А-ЯЁ?][А-ЯЁ? ]*)(?: \\(([^)]*)\\))?: (.+)$"
const SCRIPT_DIR: String = "res://docs/story/script/"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var overlay: GDScript = load("res://src/ui/dialogue/dialogue_overlay.gd")
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var size: int = int(args[0]) if args.size() > 0 else int(overlay.TEXT_FONT_SIZE)
	var width: float = float(args[1]) if args.size() > 1 else 1280.0 * float(overlay.BOX_RIGHT) - 60.0
	var label := RichTextLabel.new()
	label.theme = load("res://src/ui/dialogue/dialogue_skin.gd").theme()
	label.add_theme_font_override("italics_font", load("res://src/ui/theme/game_theme.gd").font("italic"))
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.custom_minimum_size.x = width
	label.size.x = width
	for role: String in ["normal_font_size", "italics_font_size"]:
		label.add_theme_font_size_override(role, size)
	root.add_child(label)
	await process_frame
	print("шрифт %d, ширина %d" % [size, width])
	for source: Array in [["игра", _game()], ["сценарий", _script()]]:
		var lengths: Array[int] = []
		var by_lines: Dictionary = {}
		var long: Array = []
		for item: Dictionary in source[1] as Array:
			var text: String = item["text"]
			lengths.append(text.length())
			label.text = "[i]%s[/i]" % text if item["thought"] else text
			await process_frame
			var count: int = label.get_line_count()
			by_lines[count] = int(by_lines.get(count, 0)) + 1
			if count > 2:
				long.append([count, text.length(), item["at"], text])
		lengths.sort()
		var n: int = lengths.size()
		print("%s: реплик %d, знаков: половина до %d, 90 %% до %d, самая длинная %d; по строкам %s" % [
			source[0], n, lengths[n / 2], lengths[n * 9 / 10], lengths[n - 1], by_lines])
		long.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
		for row: Array in long:
			print("  %d стр., %d зн. | %s | %s" % row)
	quit()


## Реплики игры: узлы с текстом, кроме строк на чёрном экране — у них своё место.
func _game() -> Array:
	var found: Array = []
	for file: String in DirAccess.get_files_at("res://data/dialogues"):
		if not file.ends_with(".json") or file.begins_with("dlg_test"):
			continue
		var nodes: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string("res://data/dialogues/" + file)) as Dictionary)["nodes"]
		for id: String in nodes:
			var node: Dictionary = nodes[id]
			if node.has("text") and not node.has("fade"):
				found.append({"text": str(node["text"]), "thought": bool(node.get("thought", false)), "at": "%s %s" % [file.get_basename(), id]})
	return found


func _script() -> Array:
	var found: Array = []
	var regex := RegEx.create_from_string(SPEAKER)
	for file: String in DirAccess.get_files_at(SCRIPT_DIR):
		if not file.ends_with(".md"):
			continue
		var text: String = FileAccess.get_file_as_string(SCRIPT_DIR + file).replace("\r\n", "\n")
		for block: String in text.split("\n\n"):
			var m: RegExMatch = regex.search(block.strip_edges().replace("\n", " "))
			if m != null and m.get_start() == 0:
				found.append({"text": m.get_string(3), "thought": m.get_string(2).begins_with("мысли"), "at": file})
	return found
