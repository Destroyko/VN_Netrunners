extends GutTest
## Время прохода: пауза и меню не считаются, переигранный день считается один раз.

var play: PlayTime
var lines: PackedStringArray


func before_each() -> void:
	SaveSystem.dir = "user://test_saves_play_time"
	GameState.reset()
	Clock.reset_pauses()
	lines = []
	play = PlayTime.new()
	play.sink = func(text: String) -> void: lines.append(text)
	add_child_autofree(play)
	play.set_process(false)
	Clock.start()


func after_each() -> void:
	Clock.stop()
	Clock.reset_pauses()
	SaveSystem.delete(SaveSystem.SLOT_MANUAL)
	SaveSystem.dir = SaveSystem.DEFAULT_DIR
	GameState.reset()


func _total() -> String:
	return PlayTime.summary(GameState.get_var_or(PlayTime.VAR_DAYS, {}) as Dictionary)


func test_pause_and_main_menu_do_not_count_but_dialogue_does() -> void:
	play.tick(10.0)
	Clock.pause(PauseMenu.PAUSE_REASON)
	play.tick(500.0)
	Clock.resume(PauseMenu.PAUSE_REASON)
	Clock.pause(DialogueManager.PAUSE_REASON)
	play.tick(5.0)
	Clock.resume(DialogueManager.PAUSE_REASON)
	Clock.stop()
	play.tick(500.0)
	assert_eq(_total(), "0:15 (день 1 — 0:15)")
	assert_string_contains(lines[-1], "стоит; 0:15")


func test_replayed_day_counts_once() -> void:
	play.tick(60.0)
	GameState.day = 2
	assert_eq(SaveSystem.save(SaveSystem.SLOT_MANUAL), "")
	play.tick(100.0)
	SaveSystem.load_slot(SaveSystem.SLOT_MANUAL)
	assert_string_contains(lines[-1], "загрузка: было 2:40")
	play.tick(30.0)
	assert_eq(_total(), "1:30 (день 1 — 1:00, день 2 — 0:30)")
	assert_eq(play.session, 190.0, "с повтором — отдельно")
