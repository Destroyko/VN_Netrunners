extends Node
## Живой фон главного меню в настоящем окне. Свои сейвы и настройки не трогать: запускать с другой папкой APPDATA.
##   godot --path . --write-movie tools/out/city/menu.avi --fixed-fps 30 res://tools/shot_city.tscn -- menu
## `credits` — черновые титры целиком.
## Второе слово `night` — меню с ночным городом (по ночному сейву).
## `finish` — один кадр до обработки и с двумя силами.
## `dark` — меню с городом без света.
## `menu` — меню с середины пролёта, 24 секунды; `blackout` — кварталы гаснут по одному на ночных слоях (`blackout dusk` — на закате), без меню;
## `still` — снимки: разные размеры окна и выключенная анимация; `load` — сколько тратит видеокарта.

## Черновой порядок для ролика: от края кадра к башням.
const NIGHT_ORDER: Array = [["far_left", "far_right"], ["side_left", "side_right"], "front_left", "front_right",
	["front_mid", "slopes"], ["bridge_left", "bridge_right", "embankment"], "center_west", "center_east", "center_mid", 2.4, "center"]
const OUT: String = "res://tools/out/city/"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_run.call_deferred()


func _run() -> void:
	var root: Window = get_tree().root
	get_parent().remove_child(self)
	root.add_child(self)
	root.size = Vector2i(1920, 1080)
	root.theme = GameTheme.build()
	var mode: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "still"
	# Ночное меню — от ночного сейва в отдельной папке.
	SaveSystem.dir = "user://shot_saves"
	SaveSystem.delete(SaveSystem.SLOT_MANUAL)
	if OS.get_cmdline_user_args().has("night"):
		Clock.set_time(2, 23 * 60)
		SaveSystem.save(SaveSystem.SLOT_MANUAL)
	CityOutage.turn(OS.get_cmdline_user_args().has("dark"))
	get_tree().change_scene_to_file(Screens.MAIN_MENU)
	await _wait(0.5)
	var city: CityBackdrop = get_tree().root.find_child("City", true, false) as CityBackdrop
	city.seek(40.0)
	match mode:
		"credits":
			get_tree().current_scene.queue_free()
			# Сцены финала ещё нет — реплика-заглушка, с которой стартует музыка.
			var night := ColorRect.new()
			night.color = GameTheme.color("background")
			night.set_anchors_preset(Control.PRESET_FULL_RECT)
			root.add_child(night)
			var stub := Label.new()
			stub.text = "[сцена финала]\n\nДжейн: Мы справились."
			stub.add_theme_font_size_override("font_size", 40)
			stub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			stub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			stub.set_anchors_preset(Control.PRESET_FULL_RECT)
			root.add_child(stub)
			await _wait(2.0)
			var credits := CreditsScreen.new()
			root.add_child(credits)
			city = credits.get_node("City") as CityBackdrop
			city.seek(40.0)
			print("чёрный экран на %.1f с, вся длина %.1f с" % [credits.black_at(), credits.length()])
			await credits.finished
		"menu":
			await _wait(24.0)
		"blackout":
			var args: PackedStringArray = OS.get_cmdline_user_args()
			var folder: String = CityBackdrop.FOLDER_MENU if args.has("dusk") else CityBackdrop.FOLDER_NIGHT
			if not CityBackdrop.has_set(folder):
				push_error("Слоёв ещё нет: " + folder)
				get_tree().quit(1)
				return
			get_tree().current_scene.queue_free()
			CityBackdrop.release()
			city = CityBackdrop.create(folder)
			root.add_child(city)
			city.seek(40.0)
			await _wait(3.0)
			# Центр с башнями последним.
			var order: Array = NIGHT_ORDER if folder == CityBackdrop.FOLDER_NIGHT else ["home", "trade", "slums", "study", "center"]
			city.black_out(order, 2.6)
			await _wait(order.size() * 2.6 + 3.0)
		"finish":
			await _finish(city)
		"load":
			await _measure(city)
		_:
			await _stills(city)
	get_tree().quit()


## Один кадр без обработки, помягче и посильнее; каждый — с меню и без него.
func _finish(city: CityBackdrop) -> void:
	const NONE: Dictionary = {"soft": 0.0, "grain": 0.0, "black": 0.0, "contrast": 0.0, "saturation": 1.0}
	var dusk: bool = city.folder == CityBackdrop.FOLDER_MENU
	var strong: Dictionary = {"soft": 1.25, "grain": 0.012}
	strong.merge({"black": 0.06, "contrast": 0.55, "saturation": 1.28} if dusk else {"black": 0.0, "contrast": 0.0, "saturation": 1.1})
	var gentle: Dictionary = CityBackdrop.FINISH.duplicate()
	gentle.merge(CityBackdrop.FINISH_DUSK if dusk else CityBackdrop.FINISH_NIGHT)
	var kind: String = "dark" if city.moonlit else "dusk" if dusk else "night"
	city.animated = false
	city.seek(70.0)
	for variant: Array in [["before", NONE], ["soft", gentle], ["strong", strong]]:
		city.set_finish(variant[1] as Dictionary)
		await _wait(0.3)
		_save("fin_%s_%s" % [kind, variant[0]])


func _stills(city: CityBackdrop) -> void:
	city.seek(100.0)
	for size: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(1900, 800)]:
		get_tree().root.size = size
		await _wait(0.4)
		_save(_name("menu_%dx%d") % [size.x, size.y])
		get_tree().change_scene_to_file(Screens.SETTINGS)
		await _wait(0.4)
		_save(_name("settings_%dx%d") % [size.x, size.y])
		get_tree().change_scene_to_file(Screens.MAIN_MENU)
		await _wait(0.4)
	get_tree().root.size = Vector2i(1920, 1080)
	city = get_tree().root.find_child("City", true, false) as CityBackdrop
	city.animated = false
	await _wait(0.4)
	var first: Image = get_viewport().get_texture().get_image()
	await _wait(1.0)
	var second: Image = get_viewport().get_texture().get_image()
	print("без анимации картинка стоит: ", first.get_data() == second.get_data())
	for part: String in ["MenuPanel", "Rows"]:
		(get_tree().current_scene.get_node(part) as Control).hide()
	for second_of_pan: float in [0.0, 55.0, 110.0]:
		city.seek(second_of_pan)
		await _wait(0.2)
		_save(_name("city_%d") % int(second_of_pan))


## Время кадра без ожидания монитора: город рисуется в каждом кадре и не рисуется вовсе, разница — его цена.
func _measure(city: CityBackdrop) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	city.animated = false
	var buffer: SubViewport = city.get_child(0) as SubViewport
	var cost: Array[float] = []
	for update: SubViewport.UpdateMode in [SubViewport.UPDATE_DISABLED, SubViewport.UPDATE_ALWAYS] as Array[SubViewport.UpdateMode]:
		buffer.render_target_update_mode = update
		await _wait(1.0)
		var start: int = Time.get_ticks_usec()
		for i: int in 3000:
			await get_tree().process_frame
		cost.append((Time.get_ticks_usec() - start) / 3000000.0)
	print("кадр без города %.3f мс, с городом %.3f мс; в игре город рисуется 30 раз в секунду" % cost)
	var before: float = Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)
	get_tree().current_scene.queue_free()
	CityBackdrop.release()
	await _wait(0.5)
	print("картинки города в памяти: %.0f МБ" % ((before - Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)) / 1048576.0))


func _name(file: String) -> String:
	return ("dark_" if OS.get_cmdline_user_args().has("dark") else "night_" if OS.get_cmdline_user_args().has("night") else "") + file


func _save(file: String) -> void:
	get_viewport().get_texture().get_image().save_png(OUT + file + ".png")


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
