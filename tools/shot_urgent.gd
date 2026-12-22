extends Node
## Срочная цель в окне игры: пробный квест `side_test_urgent` проходится командами терминала, часы идут.
##   godot --path . res://tools/shot_urgent.tscn [-- late]
## Нужен режим с окном. PNG в tools/out/urgent_<шаг>.png. С `late` — не отключаться, дождаться конца.


func _ready() -> void:
	var late: bool = OS.get_cmdline_user_args().has("late")
	get_tree().root.size = Vector2i(1280, 720)
	DesktopWindow.animate = false
	GameStart.begin()
	# Новая игра начинается со сломанной системой — стола бы не было.
	GameState.set_var("pc.os", "normal")
	var desktop: Desktop = (load(Screens.DESKTOP) as PackedScene).instantiate() as Desktop
	add_child(desktop)
	await get_tree().process_frame
	# Вступительный разговор новой игры закрыл бы стол.
	DialogueManager.clear()
	await get_tree().process_frame
	Quests.start("side_test_urgent")
	Planner.track("side_test_urgent")
	var view: TerminalView = (desktop.open_app("terminal") as DesktopWindow).body.get_child(0) as TerminalView
	view.submit("connect 10.0.0.7")
	await _shoot("1_before", 1.0)
	view.submit("get /home/zametka.txt")
	# Опрос, а не сигнал: короткая загрузка меняет цель ещё внутри `submit`.
	while not QuestTimer.is_running("side_test_urgent"):
		await get_tree().process_frame
	await _shoot("2_flash", 0.12)
	await _shoot("3_reading", 2.0)
	await _shoot("4_countdown", 8.0)
	if late:
		while Quests.is_active("side_test_urgent"):
			await get_tree().process_frame
	else:
		view.submit("dc")
	await _shoot("5_late" if late else "5_done", 0.3)
	print("исход: ", GameState.quest_entry("side_test_urgent").get("outcome", ""))
	get_tree().quit()


func _shoot(step: String, wait: float) -> void:
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png("res://tools/out/urgent_%s.png" % step)
	print(step, " | ", Planner.objective_text(Quests.current_stage("side_test_urgent")["objectives"][0]), " | ", QuestTimer.left("side_test_urgent"))
