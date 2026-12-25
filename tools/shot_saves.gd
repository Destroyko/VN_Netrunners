extends Node
## Снимки окна сохранений в настоящей игре: из паузы (запись, вопрос, «Авто») и из главного меню.
##   python tools/shot.py res://tools/shot_saves.tscn -- [hd] [from=<папка с копией сейвов>]
## Без `hd` — 2560×1440 с масштабом 150 %. `from` — копия настоящих сейвов: показать их и загрузить каждый.
## Кладёт tools/out/saves/<размер>_<что>.png.

const OUT: String = "res://tools/out/saves/"

var _size: String = "big"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_run.call_deferred()


func _run() -> void:
	var root: Window = get_tree().root
	get_parent().remove_child(self)
	root.add_child(self)
	root.borderless = true
	root.mouse_passthrough = true
	var from: String = ""
	for arg: String in OS.get_cmdline_user_args():
		if arg == "hd":
			_size = "hd"
		elif arg.begins_with("from="):
			from = arg.trim_prefix("from=")
	root.size = Vector2i(1280, 720) if _size == "hd" else Vector2i(2560, 1440)
	root.content_scale_factor = 1.0 if _size == "hd" else 1.5
	SaveSystem.dir = "user://shot_saves"
	SaveManager.autosave_enabled = false
	if from.is_empty():
		await _own()
	else:
		await _copied(from)
	get_tree().quit()


## Сейвы делает сама игра в разных местах: картинки — те, что получит игрок.
func _own() -> void:
	for day: int in [3, 4, 5]:
		LoadGame.from_day(get_tree(), day)
		await _settle()
		SaveSystem.save_day()
	var visits: Array = [["loc_room", 5, 19 * 60 + 40, 0], ["loc_kitchen", 5, 8 * 60 + 15, 1], ["loc_park", 5, 14 * 60 + 5, 2],
		["loc_room_desk", 5, 23 * 60 + 30, 3], ["loc_living", 5, 18 * 60 + 20, 4], ["loc_corridor", 5, 22 * 60 + 10, 6]]
	for visit: Array in visits:
		GameState.day = int(visit[1])
		GameState.minute = int(visit[2])
		GameState.set_var(Locations.VAR_LOCATION, str(visit[0]))
		await _room()
		var at: int = Time.get_ticks_msec()
		print("запись: '%s', %d мс, монитор: %s" % [SaveSystem.save(SaveSystem.manual_slot(int(visit[3]))), Time.get_ticks_msec() - at, Desktop.kept() != null])
	# Разговор с собеседником в кадре.
	GameState.set_var(Locations.VAR_LOCATION, "loc_kitchen")
	GameState.minute = 20 * 60
	await _room()
	DialogueManager.request("dlg_day5_night_talk" if DataLoader.dialogues().has("dlg_day5_night_talk") else "dlg_test")
	for i: int in 40:
		await _wait(0.15)
		if not DialogueOverlay.sprite_for_save().is_empty():
			break
		DialogueManager.advance()
	await _wait(1.0)
	await _shot("0_talk")
	print("разговор: '%s', собеседник: %s" % [SaveSystem.save("manual_8"), not DialogueOverlay.sprite_for_save().is_empty()])
	DialogueManager.clear()
	GameState.minute = 19 * 60 + 45
	await _room()
	SaveSystem.save(SaveSystem.SLOT_EXIT)
	var menu: PauseMenu = get_tree().current_scene.call("pause_menu") as PauseMenu
	var at: int = Time.get_ticks_msec()
	menu.open()
	print("пауза открылась за %d мс" % (Time.get_ticks_msec() - at))
	await _wait(0.5)
	at = Time.get_ticks_msec()
	menu.open_save()
	print("окно открылось за %d мс" % (Time.get_ticks_msec() - at))
	await _shot("1_pause_save")
	menu.saves_screen().cell("manual_5").pressed.emit()
	await _shot("2_pause_overwrite")
	menu.back()
	await _wait(0.4)
	menu.back()
	menu.open_load()
	menu.saves_screen().show_tab(true)
	await _shot("3_pause_auto")
	menu.close()
	await _main_menu("4_menu")


func _copied(from: String) -> void:
	DirAccess.make_dir_recursive_absolute(SaveSystem.dir)
	for file: String in DirAccess.get_files_at(from):
		DirAccess.copy_absolute(from.path_join(file), ProjectSettings.globalize_path(SaveSystem.dir.path_join(file)))
	await _main_menu("5_copy")
	for save: Dictionary in SaveSystem.list():
		var slot: String = str(save["slot"])
		var error: String = LoadGame.from_slot(get_tree(), slot)
		await _settle()
		print("загрузка %s: '%s', %s, %s, денег %d" % [slot, error, Clock.format_now(), Locations.current(), GameState.money])
		await _shot("6_loaded_" + slot)
		DialogueManager.clear()


## Главное меню и окно из него, обе вкладки.
func _main_menu(prefix: String) -> void:
	get_tree().change_scene_to_file(Screens.MAIN_MENU)
	await _settle()
	((get_tree().current_scene as Control).get_node("Rows/Load") as Button).pressed.emit()
	await _settle()
	var screen: SavesScreen = get_tree().current_scene as SavesScreen
	screen.show_tab(true)
	await _shot(prefix + "_auto")
	screen.show_tab(false)
	await _shot(prefix + "_manual")


func _room() -> void:
	get_tree().change_scene_to_file(Screens.ROOM)
	await _settle()


func _settle() -> void:
	await _wait(1.2)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(what: String) -> void:
	await _wait(0.4)
	await RenderingServer.frame_post_draw
	var path: String = OUT + "%s_%s.png" % [_size, what]
	get_tree().root.get_texture().get_image().save_png(ProjectSettings.globalize_path(path))
	print("Снято: ", path)
