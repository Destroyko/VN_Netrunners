extends Node
## Перетекание света на границе времени суток в настоящем окне: комната в 21:59, часы идут на минуту вперёд,
## снимки каждые две секунды — tools/out/light/. Запуск: godot --path . res://tools/shot_light.tscn
## Свои сейвы не трогать — запускать с другой папкой APPDATA.

const OUT: String = "res://tools/out/light/"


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
	GameState.minute = 21 * 60 + 59
	GameState.set_var(Locations.VAR_LOCATION, "loc_room")
	get_tree().change_scene_to_file(Screens.ROOM)
	await get_tree().create_timer(1.0).timeout
	DialogueManager.drop()
	Clock.advance(1)
	for i: int in 6:
		get_viewport().get_texture().get_image().save_png("%slight_%d.png" % [OUT, i])
		await get_tree().create_timer(2.0).timeout
	get_tree().quit()
