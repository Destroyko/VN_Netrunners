extends Node
## Замер кадра в шестом заказе: до отсчёта и во время него, окно на месте, окно тащат, герой отошёл от ПК.
##   python tools/shot.py res://tools/shot_lag.tscn
## Печатает среднее и худшее время кадра и цену расчёта строки цели.

var _desktop: Desktop


func _ready() -> void:
	get_tree().root.size = Vector2i(2560, 1440)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	GameStart.begin()
	GameState.set_var("pc.os", "normal")
	_build.call_deferred()


func _build() -> void:
	var tree: SceneTree = get_tree()
	tree.current_scene = null
	reparent(tree.root)
	get_tree().change_scene_to_file(Screens.DESKTOP)
	await get_tree().create_timer(0.5).timeout
	_desktop = get_tree().current_scene as Desktop
	DialogueManager.clear()
	Clock.set_time(5, 22 * 60 + 10)
	GameState.set_flag("story.first_job_started")
	Quests.start("side_first_job")
	Quests._enter_stage("side_first_job", "job_6")
	Quests.start("side_job_6")
	for app: String in ["mail", "terminal", "files", "messenger"]:
		_desktop.open_app(app)
	await _measure("цель без отсчёта, окно на месте", false)
	await _measure("цель без отсчёта, окно тащат", true)
	Quests._enter_stage("side_job_6", "do")
	(_desktop.window_of("terminal").body.get_child(0) as TerminalView).submit("connect 203.0.113.61")
	await get_tree().create_timer(1.5).timeout
	print((_desktop.window_of("terminal").body.get_child(0) as TerminalView).output_text().right(200))
	if _desktop.window_of("remote") == null:
		get_tree().quit(1)
		return
	var form: LoginForm = (_desktop.window_of("remote").body.get_child(0) as RemoteSession).lock_form()
	form.field().text = "cobalt88"
	form.field().text_submitted.emit("cobalt88")
	await get_tree().process_frame
	print("подключён: ", _desktop.terminal.session.has_connection())
	Quests._enter_stage("side_job_6", "leave")
	DialogueManager.clear()
	print("этап: ", GameState.get_quest_stage("side_job_6"), " ", Quests.active(), " часы: ", Clock.running, Clock.is_paused())
	print("отсчёт идёт: ", QuestTimer.any_running())
	await _measure("отсчёт, окно на месте", false)
	await _measure("отсчёт, окно тащат", true)
	_cost()
	_desktop.leave_pc()
	await get_tree().create_timer(1.0).timeout
	await _measure("отсчёт, в комнате", false)
	get_tree().quit()


func _measure(title: String, drag: bool) -> void:
	var window: DesktopWindow = _desktop.window_of("mail")
	await get_tree().create_timer(0.5).timeout
	var worst: int = 0
	var frames: int = 0
	var from: int = Time.get_ticks_usec()
	var last: int = from
	var process: float = 0.0
	while Time.get_ticks_usec() - from < 2000000:
		if drag:
			window.position = Vector2(300 + 200 * sin(frames * 0.05), 100 + 80 * cos(frames * 0.05))
		await get_tree().process_frame
		var now: int = Time.get_ticks_usec()
		worst = maxi(worst, now - last)
		last = now
		frames += 1
		process += Performance.get_monitor(Performance.TIME_PROCESS)
	print("%-36s кадр %.2f мс, худший %.2f мс, скрипты %.2f мс" % [title, (last - from) / 1000.0 / frames, worst / 1000.0, process * 1000.0 / frames])


func _cost() -> void:
	for pair: Array in [["Planner.tracked", func() -> void: Planner.tracked()], ["QuestTimer.any_running", func() -> void: QuestTimer.any_running()],
			["DataLoader.quests", func() -> void: DataLoader.quests()], ["DataLoader.nodes", func() -> void: DataLoader.nodes()],
			["Quests.active", func() -> void: Quests.active()]]:
		var from: int = Time.get_ticks_usec()
		for i: int in 200:
			(pair[1] as Callable).call()
		print("%s: %.3f мс" % [pair[0], (Time.get_ticks_usec() - from) / 200000.0])
