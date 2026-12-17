extends Node
## Снимки окна диалога 1280×720 для проверки вёрстки (макет B, art/characters-in-scenes.md):
##   godot --path . res://tools/shot_dialogue.tscn -- [day|evening|night] [id диалога]
## Второй аргумент — другой диалог (например dlg_test_call — звонок): только первая реплика;
## `direct` — панель режиссёра диалогов.
## Под окном — кадр комнаты героя, диалог dlg_test: реплика, выборы, мысль героя (собеседник остаётся).
## Нужен обычный режим с окном (не --headless). Кладёт PNG в tools/out/.

const MINUTES: Dictionary = {"day": 13 * 60, "evening": 19 * 60 + 30, "night": 23 * 60 + 30}


func _ready() -> void:
	var root: Window = get_tree().root
	var phase: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "night"
	root.size = Vector2i(1280, 720)
	GameState.reset()
	GameState.minute = int(MINUTES.get(phase, MINUTES["night"]))
	var back := TextureRect.new()
	back.texture = load("res://assets/backgrounds/room/bg_room_main_%s_pc_off.png" % phase) as Texture2D
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	back.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(back)
	root.theme = GameTheme.build()
	var dialogue: String = OS.get_cmdline_user_args()[1] if OS.get_cmdline_user_args().size() > 1 else "dlg_test"
	# «direct» — снимок панели режиссёра на dlg_test (файл диалога не меняется: только смотрим).
	if dialogue == "direct":
		DialogueManager.direct("dlg_test")
		DialogueOverlay.set_speed(0.0)
		DialogueOverlay.show_node()
		await _shot("director_%s" % phase)
		DialogueManager.advance()
		await _shot("director_%s_choices" % phase)
		get_tree().quit()
		return
	DialogueManager.request(dialogue)
	# Скорость из настроек ставится при старте диалога — для снимка текст сразу целиком.
	DialogueOverlay.set_speed(0.0)
	DialogueOverlay.show_node()
	if dialogue != "dlg_test":
		await _shot("%s_%s" % [dialogue, phase])
		get_tree().quit()
		return
	await _shot("dialogue_%s_line" % phase)
	DialogueManager.advance()
	await _shot("dialogue_%s_choices" % phase)
	DialogueManager.choose(0)
	DialogueManager.advance()
	await _shot("dialogue_%s_thought" % phase)
	# Все позы подряд — проверить, что персонаж стоит на одном месте (талия по центру картинки).
	var run: DialogueRun = DialogueManager.current
	for pose: String in ["calm", "cross", "hold"]:
		run._looks[run.stage] = {"pose": pose, "emotion": "neutral"}
		DialogueOverlay.show_node()
		await _shot("dialogue_%s_pose_%s" % [phase, pose])
	get_tree().quit()


func _shot(file: String) -> void:
	# Дождаться выезда и смены спрайта (DialogueSpriteSwap), иначе снимок посреди перехода.
	await get_tree().create_timer(DialogueSpriteSwap.SWAP_OTHER_SECONDS + 0.15).timeout
	for i: int in 3:
		await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png("res://tools/out/%s.png" % file)
	print("saved ", file)
