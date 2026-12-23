extends Node
## Живой фон главного меню в настоящем окне. Свои сейвы и настройки не трогать: запускать с другой папкой APPDATA.
##   godot --path . --write-movie tools/out/city/menu.avi --fixed-fps 30 res://tools/shot_city.tscn -- menu
## `menu` — меню с середины пролёта, 24 секунды; `blackout` — кварталы гаснут по одному, без меню;
## `still` — снимки: разные размеры окна и выключенная анимация; `load` — сколько тратит видеокарта;
## `panel` — проба панели меню: нынешняя, полупрозрачная и уходящая в прозрачность.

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
	get_tree().change_scene_to_file(Screens.MAIN_MENU)
	await _wait(0.5)
	var city: CityBackdrop = get_tree().root.find_child("City", true, false) as CityBackdrop
	city.seek(40.0)
	match mode:
		"menu":
			await _wait(24.0)
		"blackout":
			for part: String in ["MenuPanel", "Rows"]:
				(get_tree().current_scene.get_node(part) as Control).hide()
			await _wait(3.0)
			city.black_out(["home", "trade", "slums", "study", "center"], 3.5)
			await _wait(20.0)
		"panel":
			await _panels(city)
		"load":
			await _measure(city)
		_:
			await _stills(city)
	get_tree().quit()


func _stills(city: CityBackdrop) -> void:
	for size: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(1900, 800)]:
		get_tree().root.size = size
		await _wait(0.4)
		_save("menu_%dx%d" % [size.x, size.y])
		get_tree().change_scene_to_file(Screens.SETTINGS)
		await _wait(0.4)
		_save("settings_%dx%d" % [size.x, size.y])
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
		_save("city_%d" % int(second_of_pan))


## Проба вида: в игре пока нынешняя панель, выбирает разработчик. Два места пролёта: башни справа и под текстом.
func _panels(city: CityBackdrop) -> void:
	city.animated = false
	var panel: MenuPanel = get_tree().current_scene.get_node("MenuPanel") as MenuPanel
	for look: String in ["now", "glass", "fade"]:
		panel.fit()
		var tone: Color = DialogueSkin.color("panel")
		if look == "glass":
			var style: StyleBoxFlat = panel.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
			style.bg_color = Color(tone, 0.72)
			style.shadow_size = 0
			panel.add_theme_stylebox_override("panel", style)
		elif look == "fade":
			panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
			var ramp := Gradient.new()
			ramp.offsets = PackedFloat32Array([0.0, 0.45, 0.72, 1.0])
			ramp.colors = PackedColorArray([Color(tone, 0.90), Color(tone, 0.76), Color(tone, 0.38), Color(tone, 0.0)])
			var texture := GradientTexture2D.new()
			texture.gradient = ramp
			texture.width = 512
			texture.height = 4
			var veil := TextureRect.new()
			veil.texture = texture
			veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
			panel.add_child(veil)
			veil.size = Vector2(panel.size.x * 1.25, panel.size.y)
		for second_of_pan: float in [40.0, 100.0]:
			city.seek(second_of_pan)
			await _wait(0.3)
			_save("panel_%s_%d" % [look, int(second_of_pan)])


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


func _save(file: String) -> void:
	get_viewport().get_texture().get_image().save_png(OUT + file + ".png")


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
