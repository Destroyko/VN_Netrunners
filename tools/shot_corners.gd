extends Node
## Снимки окон вне ПК для проверки углов (docs/art/themes.md, «Углы»):
##   godot --path . res://tools/shot_corners.tscn -- [приставка]
## Кладёт tools/out/corners/<приставка>_<окно>.png, 1920×1080. Запускать с другой папкой APPDATA.

const OUT: String = "res://tools/out/corners/"

var _prefix: String = "now"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	if not OS.get_cmdline_user_args().is_empty():
		_prefix = OS.get_cmdline_user_args()[0]
	_run.call_deferred()


func _run() -> void:
	var root: Window = get_tree().root
	get_parent().remove_child(self)
	root.add_child(self)
	root.borderless = true
	root.mouse_passthrough = true
	root.size = Vector2i(1920, 1080)
	root.content_scale_factor = 1.5
	root.theme = GameTheme.build()
	GameState.reset()
	Clock.reset_pauses()
	GameState.minute = 21 * 60
	for day: int in [3, 4, 5]:
		Clock.set_time(day, 8 * 60)
		SaveSystem.save_day()
	Clock.set_time(5, 21 * 60)
	SaveSystem.save(SaveSystem.SLOT_MANUAL)
	for screen: Array in [[Screens.MAIN_MENU, "main_menu"], [Screens.SAVES, "load"], ["res://src/ui/settings_screen.tscn", "settings"], ["res://src/ui/new_game.tscn", "new_game"], [Screens.ABOUT, "about"]]:
		get_tree().change_scene_to_file(str(screen[0]))
		await _wait(0.4)
		await _shot(str(screen[1]))
	get_tree().change_scene_to_file(Screens.ROOM)
	await _wait(1.0)
	Effects.apply({"unlock_quest": "side_first_job"})
	await _wait(0.3)
	await _shot("room")
	(get_tree().current_scene.call("pause_menu") as PauseMenu).open()
	await _wait(0.2)
	await _shot("pause")
	(get_tree().current_scene.call("pause_menu") as PauseMenu).open_settings()
	await _wait(0.2)
	await _shot("pause_settings")
	(get_tree().current_scene.call("pause_menu") as PauseMenu).close_over()
	(get_tree().current_scene.call("pause_menu") as PauseMenu).open_load()
	await _wait(0.2)
	await _shot("pause_load")
	(get_tree().current_scene.call("pause_menu") as PauseMenu).close()
	Messenger.deliver("msg_test")
	Mailbox.deliver("mail_job_1")
	Mailbox.deliver("mail_rent_reminder")
	for app: String in ["messages", "mail", "bank", "shop", "alarm", "tasks", "news", "home"]:
		PhoneOverlay.open(app)
		await _wait(0.4)
		await _shot("phone_" + app)
	PhoneOverlay.open_chat("roommate")
	await _wait(0.2)
	await _shot("phone_chat")
	Economy.earn(150, "Заказ")
	PhoneOverlay.open("bank")
	await _wait(0.2)
	await _shot("phone_bank_history")
	PhoneOverlay.close()
	await _wait(0.4)
	var book: String = "item_book_test_1"
	Inventory.add(Inventory.HERO, book)
	Inventory.add(Inventory.HERO, "item_book_test_2")
	var reading: ReadingOverlay = get_tree().current_scene.call("open_reading") as ReadingOverlay
	await _wait(0.2)
	await _shot("reading_pick")
	reading.choose(book)
	await _wait(0.2)
	await _shot("reading_chosen")
	reading.start(book, 60)
	await _wait(1.0)
	await _shot("reading")
	reading.stop("")
	reading.queue_free()
	await _wait(0.2)
	DialogueManager.request("dlg_day1_usb")
	DialogueOverlay.set_speed(0.0)
	DialogueOverlay.show_node()
	while not DialogueOverlay.is_settled():
		await _wait(0.05)
	await _wait(0.8)
	DialogueOverlay.toggle_journal()
	await _wait(0.2)
	await _shot("history")
	get_tree().quit()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(what: String) -> void:
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(OUT + "%s_%s.png" % [_prefix, what])
