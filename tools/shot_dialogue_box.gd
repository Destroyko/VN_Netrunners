extends Node
## Окно диалога на настоящих репликах: обычная, самая длинная, мысль, ввод имени, варианты ответа.
##   godot --path . res://tools/shot_dialogue_box.tscn -- <метка>
## Кладёт tools/out/box_<метка>_<что>.png.

const SHOTS: Array = [["short", "dlg_day1_usb", "l09"], ["long", "dlg_day1_usb", "l25"], ["jane_long", "dlg_day1_usb", "l40"],
	["input", "dlg_day1_meet", "l03_name"], ["choices", "dlg_test", "ask"], ["thought", "dlg_intro_short", "l14"],
	["name_long", "dlg_day1_usb", "l25"], ["black", "dlg_intro_short", "l12"], ["black_long", "dlg_intro_short", "l16"]]
const BACK: String = "res://assets/backgrounds/%s"


func _ready() -> void:
	var root: Window = get_tree().root
	# Второй аргумент — `big`: экран 2560×1440 с масштабом интерфейса 150 %, как у разработчика.
	if OS.get_cmdline_user_args().has("fhd"):
		root.borderless = true
		root.size = Vector2i(1920, 1080)
	elif OS.get_cmdline_user_args().has("big"):
		root.borderless = true
		root.size = Vector2i(2560, 1440)
		root.content_scale_factor = 1.5
	else:
		root.size = Vector2i(1280, 720)
	GameState.reset()
	GameState.minute = 21 * 60
	var back := TextureRect.new()
	back.texture = load(BACK % "room/bg_room_main_evening_pc_off.png") as Texture2D
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(back)
	root.theme = GameTheme.build()
	for shot: Array in SHOTS:
		if shot[0] == "short":
			GameState.set_var("hero.name", "Макс")
		if shot[0] == "name_long":
			GameState.set_var("hero.name", "Константин-Мария")
		if shot[0] == "input":
			GameState.set_var("hero.name", "")
		DialogueManager.drop()
		DialogueManager.request(str(shot[1]))
		while DialogueManager.current.node_id != str(shot[2]):
			DialogueManager.advance()
		await get_tree().create_timer(1.5).timeout
		DialogueOverlay.set_speed(0.0)
		DialogueOverlay.show_node()
		while not DialogueOverlay.is_settled():
			await get_tree().process_frame
		await get_tree().create_timer(0.2).timeout
		root.get_texture().get_image().save_png("res://tools/out/box_%s_%s.png" % [OS.get_cmdline_user_args()[0], shot[0]])
	get_tree().quit()
