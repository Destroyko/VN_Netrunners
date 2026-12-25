extends Node
## Стопка из трёх облачков рядом со срочной целью и экран прерванной установки.
## Облачко сообщения за ПК поверх окон: активное окно под ним, окно на весь экран, окно с вопросом поверх стола.
##   python tools/shot.py res://tools/shot_toast.tscn
## PNG в tools/out/toast_<случай>.png. Печатает, что клик по облачку достаётся ему, а не окну.

const LONG: PackedStringArray = ["msg_mom_school", "msg_test_after", "msg_test"]

var _desktop: Desktop


func _ready() -> void:
	get_tree().root.size = Vector2i(1920, 1080)
	DesktopWindow.animate = false
	GameStart.begin()
	GameState.set_var("pc.os", "normal")
	GameState.set_var("hero.name", "Алекс")
	CharacterNames.reveal("roommate")
	_desktop = (load(Screens.DESKTOP) as PackedScene).instantiate() as Desktop
	add_child(_desktop)
	await get_tree().process_frame
	DialogueManager.clear()
	var window: DesktopWindow = _desktop.open_app("mail")
	await get_tree().process_frame
	window.position = _desktop.windows_area() - window.size
	_desktop.focus(window)
	await _shoot("active")
	window.toggle_maximize()
	await _shoot("maximized")
	_desktop.open_app("terminal").toggle_maximize()
	await _shoot("terminal")
	DesktopDialog.ask_command(_desktop.window_of("terminal"), "rm", "Удалить файл?", func(_yes: bool) -> void: pass)
	await _shoot("dialog")
	await _stack()
	await _broken()
	get_tree().quit()


func _shoot(shot: String) -> void:
	_desktop.toasts().clear()
	Messenger.deliver("msg_job6_warn")
	await get_tree().create_timer(0.8).timeout
	var bubble: Control = _desktop.toasts().get_child(0) as Control
	var at: Vector2 = bubble.get_global_rect().get_center()
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	# Координаты интерфейса, без масштаба окна.
	get_viewport().push_input(move, true)
	await get_tree().process_frame
	var under: Control = get_viewport().gui_get_hovered_control()
	var ours: bool = under != null and (under == bubble or bubble.is_ancestor_of(under))
	print("%s %s: под мышкой %s" % ["ок    " if ours else "ОШИБКА", shot, under])
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://tools/out/toast_%s.png" % shot)


func _stack() -> void:
	for window: DesktopWindow in _desktop.open_windows():
		window.close()
	await get_tree().process_frame
	_desktop.open_app("mail").toggle_maximize()
	Effects.apply({"unlock_quest": "side_first_job"})
	Quests._enter_stage("side_first_job", "job_6")
	Quests.start("side_job_6")
	Quests._enter_stage("side_job_6", "do")
	(GameState.quest_entry("side_job_6") as Dictionary)["timer"] = {"stage": "do", "left": 30.0, "hold": 3.0}
	var tracker: QuestTracker = _desktop.find_child("QuestTracker", true, false) as QuestTracker
	tracker.refresh()
	_desktop.toasts().clear()
	for id: String in LONG:
		Messenger.deliver(id)
	await get_tree().create_timer(0.8).timeout
	print("облачков: ", _desktop.toasts().count(), ", до строки цели: ",
		(_desktop.toasts().get_child(0) as Control).get_global_rect().position.y - tracker.get_global_rect().end.y)
	await _save("stack")


func _broken() -> void:
	Inventory.give("item_flash_backup")
	Room.insert(Inventory.first_uid("item_flash_backup"), Filesystem.for_node(Network.HOME_ID))
	GameState.set_var(PcPower.VAR_POWER, PcPower.ON)
	GameState.set_var(PcPower.VAR_BROKEN, true)
	_desktop.apply_mode()
	await get_tree().create_timer(1.5).timeout
	print("на экране: ", Room.failed_screen())
	await _save("broken")


func _save(shot: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://tools/out/toast_%s.png" % shot)
