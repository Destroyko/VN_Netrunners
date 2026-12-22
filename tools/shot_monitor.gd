extends Node
## Экран ПК на мониторе в комнате, в настоящем окне: герой открывает программы, отходит, возвращается.
##   godot --path . res://tools/shot_monitor.tscn
## Снимки 1920×1080 — tools/out/monitor/. Нужен режим с окном (не --headless). Свои сейвы не
## трогать — запускать с другой папкой APPDATA.

const OUT: String = "res://tools/out/monitor/"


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
	GameState.set_var(PcPower.VAR_POWER, PcPower.ON)
	GameState.set_var(Terminal.VAR_OS, Terminal.OS_NORMAL)
	GameState.set_var(Locations.VAR_LOCATION, "loc_room_desk")
	GameState.minute = 13 * 60
	get_tree().change_scene_to_file(Screens.ROOM)
	await _wait(1.0)
	DialogueManager.drop()
	await _shot("0_never_sat")
	get_tree().current_scene.call("_on_sit")
	await _wait(0.5)
	var desktop: Desktop = get_tree().current_scene as Desktop
	desktop.open_app("mail")
	var console: DesktopWindow = desktop.open_app("terminal")
	await _wait(0.5)
	var view: TerminalView = console.body.get_child(0) as TerminalView
	view.submit("ls")
	view.submit("help")
	await _shot("1_at_pc")
	desktop.leave_pc()
	await _wait(0.8)
	for time: Array in [["day", 13], ["evening", 19], ["night", 23]]:
		GameState.minute = int(time[1]) * 60 + 30
		Locations.enter("loc_room_desk")
		await _shot("2_desk_" + str(time[0]))
		Locations.enter("loc_room")
		await _shot("3_room_" + str(time[0]))
	Locations.enter("loc_room_desk")
	await _wait(0.8)
	get_tree().current_scene.call("click", "monitor")
	await _shot("4_back_at_pc")
	print("снято: ", ProjectSettings.globalize_path(OUT))
	get_tree().quit()


func _shot(title: String) -> void:
	await _wait(0.8)
	get_viewport().get_texture().get_image().save_png(OUT + title + ".png")


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
