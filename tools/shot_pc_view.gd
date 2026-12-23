extends Node
## Снимки размытого экрана ПК под разговором (`PcView`) — вся сцена dlg_day2_job_search по репликам:
##   godot --path . res://tools/shot_pc_view.tscn [-- [2560x1440] [film] [l06,l15]]
## Список узлов — снять только их. `film` — без снимков, реплики листаются сами: для записи `--write-movie`. PNG — в tools/out/pc_view/.
## Нужен режим с окном (не --headless).

const OUT: String = "res://tools/out/pc_view/"
const DIALOGUE: String = "dlg_day2_job_search"
const ROOM: String = "res://assets/backgrounds/room/bg_room_pc_day_pc_on.png"


func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var film: bool = args.has("film")
	var only: PackedStringArray = []
	for arg: String in args:
		if arg.begins_with("l"):
			only = arg.split(",")
	var root: Window = get_tree().root
	root.size = Vector2i(1280, 720)
	if args.has("2560x1440"):
		root.size = Vector2i(2560, 1440)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	GameState.reset()
	GameState.minute = 12 * 60
	var back := TextureRect.new()
	back.texture = load(ROOM) as Texture2D
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	back.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(back)
	root.theme = GameTheme.build()
	var pc := PcView.new()
	add_child(pc)
	if film and not only.is_empty():
		_cut(only)
	DialogueManager.request(DIALOGUE)
	if not film:
		DialogueOverlay.set_speed(0.0)
		DialogueOverlay.show_node()
	while DialogueManager.is_active():
		var node_id: String = DialogueManager.current.node_id
		var text: String = str(DialogueManager.current.node().get("text", ""))
		await get_tree().create_timer(0.1).timeout
		while not (DialogueOverlay.is_settled() and pc.is_settled()) or DialogueOverlay.is_typing():
			await get_tree().process_frame
		if film:
			await get_tree().create_timer(0.7 + text.length() * 0.018).timeout
		elif only.is_empty() or only.has(node_id):
			for i: int in 3:
				await get_tree().process_frame
			root.get_texture().get_image().save_png(OUT + node_id + ".png")
			print("saved ", node_id)
		DialogueManager.advance()
	await get_tree().create_timer(0.8).timeout
	get_tree().quit()


## Оставить в диалоге (только в памяти) узлы `kept` подряд: ролик короче сцены.
func _cut(kept: PackedStringArray) -> void:
	var def: Dictionary = DialogueRun.definition(DIALOGUE)
	var nodes: Dictionary = def["nodes"] as Dictionary
	def["start"] = kept[0]
	for i: int in kept.size():
		var node: Dictionary = nodes[kept[i]] as Dictionary
		node.erase("next")
		if i + 1 < kept.size():
			node["next"] = kept[i + 1]
		else:
			node["end"] = true
