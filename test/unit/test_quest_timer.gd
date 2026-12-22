extends "res://test/unit/terminal_fixture.gd"
## Срочная цель (docs/tech/quest-format.md): событие меняет цель посреди этапа, у новой — отсчёт в
## реальных секундах, у него свой исход. Квест — пробный `side_test_urgent`.

const QUEST: String = "side_test_urgent"
const NODE: String = "node_training_pc"
const LIMIT: float = 30.0

var _autosave_was: bool


func before_each() -> void:
	super.before_each()
	Clock.reload_config()
	Clock.reset_pauses()
	_autosave_was = SaveManager.autosave_enabled
	SaveManager.autosave_enabled = false
	SaveSystem.dir = "user://test_saves_timer"
	StoryEngine.set_process(false)
	Clock.set_process(false)
	Clock.start()


func after_each() -> void:
	Clock.stop()
	Clock.reset_pauses()
	StoryEngine.set_process(true)
	Clock.set_process(true)
	SaveManager.autosave_enabled = _autosave_was
	for slot: String in [SaveSystem.SLOT_AUTO, SaveSystem.SLOT_MANUAL]:
		SaveSystem.delete(slot)
	SaveSystem.dir = SaveSystem.DEFAULT_DIR


## Герой на узле, цель только что сменилась на «отключиться».
func _interrupted() -> void:
	Quests.start(QUEST)
	enter(NODE)
	EventBus.file_downloaded.emit(NODE, "/home/zametka.txt")


func _outcome() -> String:
	return str(GameState.quest_entry(QUEST).get("outcome", ""))


# --- Смена цели -----------------------------------------------------------------

func test_event_replaces_the_goal() -> void:
	Quests.start(QUEST)
	enter(NODE)
	assert_eq(QuestTimer.left(QUEST), -1.0, "пока не срочно")
	EventBus.file_downloaded.emit("node_home_router", "/x")
	assert_eq(GameState.get_quest_stage(QUEST), "work", "не тот узел")
	watch_signals(EventBus)
	EventBus.file_downloaded.emit(NODE, "/home/zametka.txt")
	assert_eq(GameState.get_quest_stage(QUEST), "leave")
	assert_signal_emitted_with_parameters(EventBus, "quest_interrupted", [QUEST])
	assert_eq(Messenger.unread_count("roommate"), 1, "сообщение пришло вместе со сменой цели")
	assert_eq(QuestTimer.left(QUEST), LIMIT)


func test_already_disconnected_closes_at_once() -> void:
	Quests.start(QUEST)
	EventBus.file_downloaded.emit(NODE, "/home/zametka.txt")
	assert_eq(_outcome(), "done", "соединения нет — цель выполнена, отсчёта нет")


# --- Успел ----------------------------------------------------------------------

func test_dc_in_time() -> void:
	_interrupted()
	StoryEngine.tick(20.0)
	run("dc")
	assert_eq(_outcome(), "done")
	StoryEngine.tick(60.0)
	assert_false(GameState.has_flag("world.test_urgent_caught"))


## Выключил сам ПК вместо разрыва сеанса — тоже отключился, тупика нет.
func test_pc_shutdown_counts_too() -> void:
	_interrupted()
	PcPower.shut_down()
	assert_eq(_outcome(), "done")


# --- Отсчёт ---------------------------------------------------------------------

func test_time_runs_out() -> void:
	_interrupted()
	StoryEngine.tick(QuestTimer.notice_seconds())
	assert_eq(QuestTimer.left(QUEST), LIMIT, "пока читает — отсчёт стоит")
	StoryEngine.tick(LIMIT - 0.5)
	assert_almost_eq(QuestTimer.left(QUEST), 0.5, 0.001)
	assert_true(Quests.is_active(QUEST))
	StoryEngine.tick(1.0)
	assert_eq(_outcome(), "failed")
	assert_true(GameState.has_flag("world.test_urgent_caught"))


func test_pause_and_menu_stop_the_countdown() -> void:
	_interrupted()
	Clock.pause("dialog")
	StoryEngine.tick(100.0)
	assert_eq(QuestTimer.left(QUEST), LIMIT)
	Clock.resume("dialog")
	Clock.stop()
	StoryEngine.tick(100.0)
	assert_eq(QuestTimer.left(QUEST), LIMIT)


func test_sleep_does_not_dodge_the_countdown() -> void:
	_interrupted()
	Rest.pass_time(60, Rest.MODE_WAIT)
	assert_eq(_outcome(), "failed")


func test_abandon_and_save_are_closed_during_countdown() -> void:
	_interrupted()
	assert_false(Quests.abandon(QUEST))
	assert_eq(SaveSystem.save(SaveSystem.SLOT_MANUAL), SaveSystem.URGENT_ERROR)
	run("dc")
	assert_eq(SaveSystem.save(SaveSystem.SLOT_MANUAL), "")


func test_autosave_waits_for_the_end() -> void:
	_interrupted()
	assert_eq(SaveManager.autosave(), SaveSystem.URGENT_ERROR)
	await wait_process_frames(2)
	assert_false(SaveSystem.exists(SaveSystem.SLOT_AUTO))
	run("dc")
	await wait_process_frames(2)
	assert_true(SaveSystem.exists(SaveSystem.SLOT_AUTO))


func test_clock_text() -> void:
	assert_eq(QuestTimer.text(30.0), "00:30")
	assert_eq(QuestTimer.text(0.2), "00:01", "пока время есть, нуля нет")
	assert_eq(QuestTimer.text(75.0), "01:15")


# --- Строка цели ----------------------------------------------------------------

## Срочная цель выходит вперёд, даже если игрок следил за другой задачей, и потом уступает место.
func test_goal_line_shows_urgent_goal_first() -> void:
	Quests.start("side_test_courier")
	Planner.track("side_test_courier")
	var line := QuestTracker.new()
	add_child_autofree(line)
	assert_eq(line.time_text(), "")
	_interrupted()
	assert_eq(line.goal_text(), "Отключиться от учебного ПК")
	assert_eq(line.time_text(), "осталось 00:30")
	run("dc")
	line.refresh()
	assert_eq(Planner.tracked(), "side_test_courier")
	assert_eq(line.time_text(), "")


## Провал: задача пропадает с экрана молча.
func test_failed_goal_line_just_disappears() -> void:
	var line := QuestTracker.new()
	add_child_autofree(line)
	_interrupted()
	assert_true(line.visible)
	StoryEngine.tick(LIMIT + 10.0)
	assert_false(line.visible)


# --- Данные ---------------------------------------------------------------------

func test_validator_catches_broken_moves() -> void:
	var v := Validator.new()
	var stage := {"id": "b", "next": {"to": "a"}, "time_limit": {"seconds": 0, "outcome": "nope"},
		"interrupts": [{"on": "no_such_signal", "to": "c"}, {"on": "file_read"}]}
	v._validate_stage_moves("x", stage, [{"id": "a"}, stage], {}, {})
	var all: String = "\n".join(v.errors)
	for part: String in ["ведёт не вперёд", "seconds", "нет исхода 'nope'", "no_such_signal", "нет этапа 'c'", "нужно одно из двух"]:
		assert_string_contains(all, part)
