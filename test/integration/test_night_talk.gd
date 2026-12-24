extends GutTest
## Ночь после заказа 6, на настоящих данных: запрет включать ПК → кухня → мысли в комнате → сон, конец
## главы 1 (docs/story/script/act1-day5-night-talk.md). Сам заказ — в test_first_job.gd.

const QUEST: String = "main_night_talk"

var room: Node
var _thoughts: PackedStringArray = []


func before_each() -> void:
	DialogueManager.clear()
	GameState.reset()
	Clock.reset_pauses()
	GameState.day = 5
	GameState.minute = 22 * 60 + 40
	Locations.enter("loc_room")
	PcPower.shut_down()
	GameState.set_flag("gate.room_settled", true)
	GameState.set_flag("story.first_job_done")
	Effects.apply({"unlock_quest": QUEST})
	room = (load(Screens.ROOM) as PackedScene).instantiate()
	add_child_autofree(room)
	Clock.stop()
	_thoughts = []
	EventBus.hero_thought.connect(_on_thought)


func after_each() -> void:
	EventBus.hero_thought.disconnect(_on_thought)
	DialogueManager.clear()
	GameState.reset()
	Clock.reset_pauses()


func _on_thought(text: String) -> void:
	_thoughts.append(text)


func _playing() -> String:
	return DialogueManager.current.id if DialogueManager.is_active() else ""


func _read(id: String, choice: int = 0) -> void:
	assert_eq(_playing(), id)
	for i: int in 200:
		if _playing() != id:
			return
		if DialogueManager.current.has_choices():
			DialogueManager.choose(choice)
		else:
			DialogueManager.advance()
	fail_test("диалог %s не кончается" % id)


func _to_bedtime(choice: int = 0) -> void:
	Locations.enter("loc_corridor")
	Locations.enter("loc_kitchen")
	_read("dlg_day5_night_talk", choice)
	assert_eq(GameState.get_quest_stage(QUEST), "sleep")
	Locations.enter("loc_corridor")
	assert_eq(_playing(), "", "мысли — только у себя")
	Locations.enter("loc_room")
	_read("dlg_day5_night_room")


func test_pc_and_bed_wait_for_the_talk() -> void:
	PcSwitch.turn_on()
	assert_false(PcSwitch.is_running())
	assert_eq(_thoughts[-1], "Джейн просила пока его не трогать.")
	DialogueManager.clear()
	assert_false(SleepClock.fall_asleep(get_tree(), 8 * 60))
	assert_eq(_thoughts[-1], "Джейн просила прийти на кухню.")
	DialogueManager.clear()
	assert_eq(CharacterSchedule.location_of("roommate"), "loc_kitchen")
	assert_false(CharacterSchedule.room_open("roommate"), "в её комнате пусто")


func test_night_from_kitchen_to_the_end(choice: int = use_parameters([0, 1])) -> void:
	_to_bedtime(choice)
	assert_true(GameState.has_flag("story.roommate_revealed"))
	assert_eq(CharacterSchedule.location_of("roommate"), "loc_roommate_room")
	Locations.enter("loc_corridor")
	Locations.enter("loc_room")
	assert_eq(_playing(), "", "мысли звучат один раз")
	PcSwitch.turn_on()
	assert_false(PcSwitch.is_running(), "просьба в силе")
	DialogueManager.clear()
	var said: int = _thoughts.size()
	SleepClock.fall_asleep(get_tree(), 8 * 60)
	assert_eq(_thoughts.size(), said, "без мысли")
	assert_true(GameState.is_quest_completed(QUEST))
	assert_eq(_playing(), "dlg_chapter1_end")
	assert_true(GameEnding.ends_with("dlg_chapter1_end"))
	DialogueManager.drop()


func test_passing_out_also_ends_the_chapter() -> void:
	_to_bedtime()
	Rest.pass_time(60, Rest.MODE_SLEEP)
	assert_true(GameEnding.is_running())
	DialogueManager.drop()
