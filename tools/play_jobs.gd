extends Node
## Поиграть сразу с первого письма о работе, без пролога и первых двух дней:
##   godot --path . res://tools/play_jobs.tscn
## Комната, день 3, 08:59, компьютер включён; письмо отдела кадров приходит в 09:00.
## Автосохранения выключены: свои сейвы этот запуск не трогает, сохраниться вручную можно.
## `-- check` — снимки стола и почты в tools/out/play_jobs_*.png и выход.


func _ready() -> void:
	# Комната сменит эту сцену — запуск должен дожить до конца.
	_run.call_deferred()


func _run() -> void:
	SaveManager.autosave_enabled = false
	GameStart.begin()
	DialogueManager.clear()
	GameState.reset()
	GameState.day = 3
	GameState.minute = 8 * 60 + 50
	# Столько же, сколько у новой игры.
	GameState.money = 150
	GameState.set_flag("gate.room_settled", true)
	GameState.set_var("pc.os", "normal")
	GameState.set_var("hero.name", "Макс")
	CharacterNames.reveal("roommate")
	Locations.enter("loc_room_desk")
	PcPower.power_on()
	Clock.advance(9)
	GameState.set_flag("story.first_job_started", true)
	if OS.get_cmdline_user_args().has("check"):
		var root: Window = get_tree().root
		get_parent().remove_child(self)
		root.add_child(self)
		_check()
	get_tree().change_scene_to_file(Screens.ROOM)


func _check() -> void:
	await _shot("room", 1.5)
	(get_tree().current_scene.call("object_button", "monitor") as Button).pressed.emit()
	await _shot("desk", 2.0)
	Clock.advance(1)
	await _shot("letter", 1.0)
	print("писем: ", Mailbox.inbox().size(), " | цель: ", QuestTracker.goals(Planner.tracked()))
	get_tree().quit()


func _shot(step: String, wait: float) -> void:
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png("res://tools/out/play_jobs_%s.png" % step)
