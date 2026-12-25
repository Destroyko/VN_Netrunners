extends Node
## Плашка цели на столе ПК и в комнате: цели с файлом и адресом в две строки, облачка сообщений рядом.
##   python tools/shot.py res://tools/shot_goal.tscn
## PNG в tools/out/goal_<случай>.png. Печатает зазор между плашкой и верхним облачком: меньше нуля — налезли.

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
	Effects.apply({"unlock_quest": "side_first_job"})
	await _goal("job_1", "side_job_1", "copy")
	await _goal("job_4", "side_job_4", "send")
	await _goal("job_6", "side_job_6", "urgent")
	await _room()
	get_tree().quit()


func _goal(stage: String, quest: String, shot: String) -> void:
	Quests._enter_stage("side_first_job", stage)
	Quests.start(quest)
	Quests._enter_stage(quest, "do")
	if shot == "urgent":
		(GameState.quest_entry(quest) as Dictionary)["timer"] = {"stage": "do", "left": 30.0, "hold": 3.0}
	var tracker: QuestTracker = _desktop.find_child("QuestTracker", true, false) as QuestTracker
	tracker.refresh()
	_desktop.toasts().clear()
	for id: String in LONG:
		Messenger.deliver(id)
	await get_tree().create_timer(0.8).timeout
	print("%s | плашка %s | зазор до облачка %s" % [tracker.goal_text().replace("\n", " / "), tracker.get_global_rect(),
		(_desktop.toasts().get_child(0) as Control).get_global_rect().position.y - tracker.get_global_rect().end.y])
	await _save(shot)


func _room() -> void:
	_desktop.queue_free()
	await get_tree().process_frame
	GameState.reset()
	Effects.apply({"unlock_quest": "side_first_job"})
	var hud := RoomHud.new()
	add_child(hud)
	Quests._enter_stage("side_first_job", "job_1")
	Quests.start("side_job_1")
	Quests._enter_stage("side_job_1", "do")
	hud.tracker.refresh()
	await get_tree().create_timer(0.8).timeout
	print("комната: ", hud.tracker.goal_text(), " | ", hud.tracker.get_global_rect())
	await _save("room")


func _save(shot: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://tools/out/goal_%s.png" % shot)
