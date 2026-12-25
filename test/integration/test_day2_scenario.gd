extends GutTest
## День 2 целиком, на настоящих данных: звонок мамы → кухня → поиск работы → пробежка → сон
## (docs/story/script/act1-day2-*.md). Утро ставится сразу, день 1 — в test_day1_scenario.gd.

const QUEST: String = "main_second_day"

var room: Node


func before_each() -> void:
	DialogueManager.clear()
	GameState.reset()
	Clock.reset_pauses()
	GameState.day = 2
	GameState.minute = 8 * 60
	Locations.enter("loc_room")
	PcPower.power_on()
	GameState.set_flag("gate.room_settled", true)
	Effects.apply({"unlock_quest": QUEST})
	room = (load(Screens.ROOM) as PackedScene).instantiate()
	add_child_autofree(room)
	Clock.stop()


func after_each() -> void:
	DialogueManager.clear()
	GameState.reset()
	Clock.reset_pauses()


func _stage() -> String:
	return GameState.get_quest_stage(QUEST)


func _playing() -> String:
	return DialogueManager.current.id if DialogueManager.is_active() else ""


func _read(id: String) -> void:
	assert_eq(_playing(), id)
	for i: int in 200:
		if _playing() != id:
			return
		DialogueManager.advance()
	fail_test("диалог %s не кончается" % id)


func _go(to: String) -> void:
	for object: Dictionary in Locations.objects(Locations.current()):
		if str(object.get("to", "")) == to:
			room.call("click", str(object["id"]))
			return
	fail_test("из %s нет двери в %s" % [Locations.current(), to])


## Разговор на кухне начинает игрок: клик по соседке, сразу сцена.
func _talk() -> void:
	assert_false(DialogueManager.is_active(), "сам разговор не начинается")
	assert_eq(_stage(), "greet")
	room.call("click", "chr_roommate")
	_read("dlg_day2_kitchen")


func _until_job() -> void:
	_read("dlg_day2_mom_call")
	_go("loc_corridor")
	_go("loc_kitchen")
	_talk()
	assert_eq(_stage(), "breakfast")
	room.call("click", "fridge_breakfast")
	_read("dlg_day2_fridge")


func _until_jog() -> void:
	_until_job()
	_go("loc_corridor")
	_go("loc_room")
	_go("loc_room_desk")
	room.call("click", "monitor")
	_read("dlg_day2_job_search")
	_read("dlg_day2_jog_idea")


func _to_door() -> void:
	_go("loc_room")
	_go("loc_corridor")


## Дверь ведёт в парк, пробежку начинает клик по дорожке.
func _jog() -> void:
	_go("loc_park")
	assert_eq(_stage(), "run")
	room.call("click", "path")
	DialogueManager.choose(0)
	_read("dlg_day2_jogging")


func test_second_day() -> void:
	assert_true(DialogueManager.current.is_call(), "мама звонит")
	_until_job()
	assert_eq(_stage(), "job")
	assert_false(Inventory.has("drink_coffee"), "кофе выпит в разговоре")
	_go("loc_corridor")
	room.call("click", "door_street")
	_read(DialogueRun.THOUGHT_ID)
	assert_false(DialogueManager.is_active(), "до пробежки дверь никуда не ведёт: только мысль")
	assert_eq(Locations.current(), "loc_corridor")
	_go("loc_room")
	_go("loc_room_desk")
	room.call("click", "monitor")
	assert_eq(_playing(), "dlg_day2_job_search", "вместо стола — поиск работы")
	_read("dlg_day2_job_search")
	_read("dlg_day2_jog_idea")
	assert_eq(_stage(), "jog")
	assert_eq(GameState.minute, 16 * 60 + 30, "полтора часа резюме и семь часов у почты")
	_to_door()
	assert_gt((room.call("object_button", "door_jog") as Button).get_index(),
		(room.call("object_button", "door_street") as Button).get_index(), "клик ловит верхняя")
	_go("loc_park")
	assert_eq(_stage(), "run")
	room.call("click", "path")
	DialogueManager.choose(1)
	assert_eq(_stage(), "run", "передумал — цель на месте")
	_go("loc_corridor")
	_jog()
	assert_eq(_stage(), "sleep")
	assert_eq(Locations.current(), "loc_corridor")
	assert_eq(GameState.minute, 18 * 60, "дома к вечеру")
	assert_eq(int(Needs.energy()), 20, "сил почти не осталось")
	assert_true(Needs.is_energy_red(), "полоска красная")
	assert_false(GameState.has_flag("gate.jogging"), "второй раз за день не выйти")
	Rest.sleep_until(8 * 60)
	assert_true(GameState.is_quest_completed(QUEST))
	assert_eq(GameState.day, 3)
	assert_true(GameState.has_flag("story.first_job_started"))
	assert_false(GameState.quest_entry("side_first_job").is_empty(), "подработка началась")


## До разговора на кухне можно только поздороваться: холодильник и выход — мысль, остальное не нажать.
func test_greet_her_first() -> void:
	_read("dlg_day2_mom_call")
	_go("loc_corridor")
	_go("loc_kitchen")
	for id: String in ["coffee", "stove", "turn_living"]:
		assert_true(Locations.object(id).is_empty(), id)
	assert_gt((room.call("object_button", "fridge_shy") as Button).get_index(),
		(room.call("object_button", "fridge") as Button).get_index(), "клик ловит верхний")
	room.call("click", "fridge_shy")
	_read("dlg_day2_fridge_shy")
	_go("loc_corridor")
	_read(DialogueRun.THOUGHT_ID)
	assert_eq(Locations.current(), "loc_kitchen", "молча не уйти")
	_talk()
	for id: String in ["coffee", "stove", "turn_living"]:
		assert_false(Locations.object(id).is_empty(), id)
	assert_true(Locations.object("fridge_shy").is_empty())
	_go("loc_corridor")
	assert_eq(Locations.current(), "loc_corridor")


## Она ушла, а герой так и не заговорил: из кухни можно выйти, цель ждёт до утра.
func test_no_dead_end_when_she_leaves() -> void:
	_read("dlg_day2_mom_call")
	_go("loc_corridor")
	_go("loc_kitchen")
	Clock.advance(18 * 60 - GameState.minute)
	_go("loc_corridor")
	assert_eq(Locations.current(), "loc_corridor")
	assert_false(GameState.has_flag("gate.kitchen_greet"))
	_go("loc_kitchen")
	assert_false(Locations.object("coffee").is_empty(), "без неё кухня обычная")
	assert_eq(_stage(), "greet")
	_go("loc_corridor")
	Clock.advance(14 * 60)
	_go("loc_kitchen")
	_talk()


## Герой голоден: после разговора холодильник кормит один раз, потом это снова обычный контейнер.
func test_breakfast_from_the_fridge() -> void:
	_read("dlg_day2_mom_call")
	_go("loc_corridor")
	assert_true(Locations.object("fridge_breakfast").is_empty())
	_go("loc_kitchen")
	assert_true(Locations.object("fridge_breakfast").is_empty(), "до разговора еды нет")
	_talk()
	_go("loc_corridor")
	_go("loc_kitchen")
	assert_false(DialogueManager.is_active(), "разговор не повторяется")
	assert_gt((room.call("object_button", "fridge_breakfast") as Button).get_index(),
		(room.call("object_button", "fridge") as Button).get_index(), "клик ловит верхний")
	room.call("click", "fridge_breakfast")
	_read("dlg_day2_fridge")
	assert_eq(_stage(), "job")
	assert_false(GameState.has_flag("gate.breakfast"))
	assert_true(Locations.object("fridge_breakfast").is_empty(), "второй раз не поесть")


## Мама разбудила невыспавшимся; кофе прибавляет, и до пробежки сил хватает с запасом.
func test_energy_through_the_day() -> void:
	NeedsManager.always_on = true
	assert_almost_eq(Needs.energy(), 85.0, 0.01, "звонок разбудил")
	_until_job()
	assert_almost_eq(Needs.energy(), 90.0, 0.5, "кофе на кухне")
	_go("loc_corridor")
	_go("loc_room")
	_go("loc_room_desk")
	room.call("click", "monitor")
	_read("dlg_day2_job_search")
	_read("dlg_day2_jog_idea")
	gut.p("перед пробежкой: %.1f" % Needs.energy())
	assert_gt(Needs.energy(), 50.0, "после поиска работы силы есть")
	_to_door()
	_jog()
	assert_eq(_stage(), "sleep", "на пробежку сил хватило")
	NeedsManager.always_on = false


func test_nap_does_not_end_the_day() -> void:
	_until_jog()
	_to_door()
	_jog()
	Rest.sleep_until(22 * 60)
	assert_eq(_stage(), "sleep")


func test_no_jogging_at_night() -> void:
	_until_jog()
	_to_door()
	Clock.advance(22 * 60 - GameState.minute)
	assert_true(Locations.object("door_jog").is_empty())


## В парке можно досидеть до ночи: домой пускает в любой час, и пробежка не теряется.
func test_night_in_the_park() -> void:
	_until_jog()
	_to_door()
	_go("loc_park")
	Rest.wait_until(23 * 60)
	assert_true(Locations.background_image("loc_park", GameState.minute).ends_with("bg_park_night.png"))
	assert_false(Locations.object("path").is_empty())
	_go("loc_corridor")
	assert_eq(Locations.current(), "loc_corridor")
	assert_eq(_stage(), "run", "цель ждёт")
	Rest.sleep_until(8 * 60)
	_jog()
	assert_eq(_stage(), "sleep")


## Скамейка — как кровать, но без сна.
func test_bench_has_no_sleep() -> void:
	GameState.set_flag("gate.jogging")
	Locations.enter("loc_park")
	room.call("click", "bench")
	assert_true(PhoneOverlay.is_open())
	var alarm: Node = PhoneOverlay.app_node()
	assert_false((alarm.get_node("Sleep") as Button).visible)
	assert_true((alarm.get_node("Wait") as Button).visible)
	assert_true((alarm.get_node("Read") as Button).visible)
	PhoneOverlay.close()


func test_late_riser_still_meets_her_in_the_kitchen() -> void:
	_read("dlg_day2_mom_call")
	Clock.advance(6 * 60)
	assert_eq(str(CharacterSchedule.frame_in("loc_kitchen").get("character", "")), "roommate")
	_go("loc_corridor")
	_go("loc_kitchen")
	_talk()


func test_no_job_search_on_a_dark_screen() -> void:
	_until_job()
	PcPower.shut_down()
	Clock.advance(5)
	_go("loc_corridor")
	_go("loc_room")
	_go("loc_room_desk")
	room.call("click", "monitor")
	_read(DialogueRun.THOUGHT_ID)
	assert_false(DialogueManager.is_active(), "только мысль о чёрном экране")
	assert_eq(_stage(), "job")
