extends Node
## Срочная цель в окне игры: пробный квест `side_test_urgent` проходится командами терминала, часы идут.
##   godot --path . res://tools/shot_urgent.tscn [-- late|ending]
## Нужен режим с окном. PNG в tools/out/urgent_<шаг>.png. С `late` — не отключаться, дождаться конца.
## `ending` — проигрыш в заказе 6 до главного меню (отсчёт промотан).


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
	if OS.get_cmdline_user_args().has("ending"):
		await _ending(desktop)
		return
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


## Снимки берёт узел в корне: сцена в конце сменится на главное меню.
func _ending(desktop: Desktop) -> void:
	# Неделя сразу на шестом заказе: строку цели показывает она.
	Quests.start("side_first_job")
	Quests._enter_stage("side_first_job", "job_6")
	Effects.apply({"unlock_quest": "side_job_6"})
	for e: Dictionary in Mailbox.inbox():
		Mailbox.mark_read(str(e["uid"]))
	CharacterNames.reveal("roommate")
	var view: TerminalView = (desktop.open_app("terminal") as DesktopWindow).body.get_child(0) as TerminalView
	view.submit("connect 203.0.113.61")
	view.submit("cobalt88")
	view.submit("rm /home/work/transcript*")
	view.submit("rm /home/personal/transcript*")
	while not QuestTimer.is_running("side_job_6"):
		await get_tree().process_frame
	await _snap("ending_1_warning", 1.0)
	QuestTimer.tick(60.0)
	await _snap("ending_2_last_message", 1.0)
	while not DialogueManager.is_active():
		await get_tree().process_frame
	var tree: SceneTree = get_tree()
	reparent.call_deferred(tree.root)
	await tree.process_frame
	tree.current_scene = null
	for i: int in 8:
		await _snap("ending_open_%d" % i, 0.15)
	await tree.create_timer(2.0).timeout
	while DialogueManager.is_active():
		await _snap("ending_3_" + DialogueManager.current.node_id, 3.5)
		DialogueManager.advance()
	await _snap("ending_4_menu", 1.5)
	print("сцена: ", tree.current_scene.scene_file_path)
	tree.quit()


func _snap(step: String, wait: float) -> void:
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png("res://tools/out/urgent_%s.png" % step)
	print(step)
