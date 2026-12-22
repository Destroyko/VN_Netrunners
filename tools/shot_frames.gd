extends Node
## Фоны локаций в настоящем окне: кадр, обводка каждого объекта под мышью и рамка экрана монитора.
##   godot --path . res://tools/shot_frames.tscn -- loc_corridor@1290 loc_room@1290@on …
## Аргумент — локация@минута_суток[@on|off[@поза]] (питание ПК; поза — из `background.with`: персонаж встаёт
## в неё с открытой дверью, что бы ни говорило расписание, — ночью чужая комната заперта). Снимки 1920×1080 — tools/out/frames/, по листу на
## аргумент: сверху чистый кадр, дальше по одному на объект. Проверка после рендера (docs/art/render-list.md).
## Нужен режим с окном (не --headless). Свои сейвы не трогать — запускать с другой папкой APPDATA.

const OUT: String = "res://tools/out/frames/"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_run.call_deferred()


func _run() -> void:
	var root: Window = get_tree().root
	get_parent().remove_child(self)
	root.add_child(self)
	root.size = Vector2i(1920, 1080)
	GameStart.begin()
	DialogueManager.drop()
	for argument: String in OS.get_cmdline_user_args():
		await _location(argument.split("@"))
	get_tree().quit()


func _location(parts: PackedStringArray) -> void:
	GameState.minute = int(parts[1])
	GameState.set_var(PcPower.VAR_POWER, parts[2] if parts.size() > 2 else PcPower.OFF)
	GameState.set_var(Locations.VAR_LOCATION, parts[0])
	if parts.size() > 3:
		_force_pose(parts[0], parts[3])
	get_tree().change_scene_to_file(Screens.ROOM)
	await _wait(0.6)
	DialogueManager.drop()
	await _wait(0.8)
	var scene: Node = get_tree().current_scene
	var file: String = OUT + "_".join(parts)
	print("%s фон %s" % [parts[0], str(scene.call("background_path")).get_file()])
	await _move(Vector2(640, 4))
	_save(file + "_0")
	var quad: PackedVector2Array = scene.call("monitor_screen_quad") as PackedVector2Array
	if not quad.is_empty():
		var line := Line2D.new()
		line.points = quad
		line.closed = true
		line.width = 2.0
		line.default_color = Color(1, 0, 0.3)
		scene.add_child(line)
		await _wait(0.1)
		_save(file + "_screen")
		line.queue_free()
	for object: Dictionary in Locations.objects(parts[0]):
		var button: Button = scene.call("object_button", str(object["id"])) as Button
		if button == null:
			print("ОШИБКА: нет кнопки %s" % object["id"])
			continue
		await _move(_point_of(button))
		_save("%s_%s" % [file, object["id"]])
		print("  %s: %s, наведено %s" % [object["id"], "маска" if button is MaskButton else "прямоугольник", button.is_hovered()])


func _force_pose(location: String, pose: String) -> void:
	for variant: Dictionary in (Locations.def_of(location)["background"] as Dictionary).get("with", []) as Array:
		if str(variant["pose"]) == pose:
			var who: Dictionary = DataLoader.characters()[variant["character"]] as Dictionary
			(who["schedule"] as Array).push_front({"when": [], "at": location, "pose": pose})


func _point_of(button: Button) -> Vector2:
	var rect: Rect2 = button.get_global_rect()
	# С середины экрана: наверху предмет закрывают значки интерфейса.
	for i: int in 400:
		var at: Vector2 = rect.size * Vector2((i % 20 + 0.5) / 20.0, ((i / 20 + 10) % 20 + 0.5) / 20.0)
		if not button is MaskButton or button._has_point(at):
			return rect.position + at
	return rect.get_center()


func _move(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	# Точка — в координатах интерфейса, а не окна: при 1920×1080 они в полтора раза мельче.
	get_viewport().push_input(event, true)
	await _wait(0.35)


func _save(path: String) -> void:
	get_viewport().get_texture().get_image().save_png(path + ".png")


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
