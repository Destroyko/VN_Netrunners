extends GutTest
## Персонажи по расписанию (docs/gameplay/locations.md, «Персонажи в локациях: расписание»):
## где `roommate` в разное время, дверь с `owner`, вывод героя из закрытой комнаты.
## День 1 — суббота, день 3 — понедельник (balance.json, start_date).

const WHO: String = "roommate"
const ROOM: String = "loc_roommate_room"


func before_each() -> void:
	GameState.reset()
	CharacterSchedule.look_away()


func after_each() -> void:
	CharacterSchedule.look_away()


func test_weekend_morning_in_the_kitchen() -> void:
	Clock.set_time(1, 8 * 60)
	assert_eq(CharacterSchedule.location_of(WHO), "loc_kitchen")
	var ids: Array = CharacterSchedule.objects_in("loc_kitchen").map(func(o: Dictionary) -> String: return str(o["id"]))
	assert_true(ids.has("chr_roommate"), "стоит в кадре кухни")
	assert_true(CharacterSchedule.objects_in("loc_corridor").is_empty())


func test_character_object_carries_name_pose_and_outfit() -> void:
	Clock.set_time(1, 8 * 60)
	var object: Dictionary = CharacterSchedule.objects_in("loc_kitchen")[0] as Dictionary
	assert_eq(object["kind"], "character")
	assert_eq(object["character"], WHO)
	assert_eq(object["pose"], "sitting")
	assert_false(str(object["title"]).contains("{"), "имя подставлено")


func test_weekday_daytime_not_home_and_room_closed() -> void:
	Clock.set_time(3, 12 * 60)
	assert_false(CharacterSchedule.is_home(WHO))
	assert_false(CharacterSchedule.room_open(WHO))
	Locations.enter("loc_corridor")
	var result: Dictionary = Locations.use_door("door_neighbor")
	assert_false(bool(result["ok"]))
	assert_eq(result["text"], "Заперто.")


func test_weekend_day_home_but_room_closed() -> void:
	for day: int in [1, 2]:
		Clock.set_time(day, 13 * 60)
		assert_true(CharacterSchedule.is_home(WHO))
		Locations.enter("loc_corridor")
		var result: Dictionary = Locations.use_door("door_neighbor")
		assert_false(bool(result["ok"]), "день %d" % day)
		assert_eq(result["text"], CharacterSchedule.locked_text(WHO), "у двери — мысль из расписания")
		assert_ne(result["text"], "Заперто.")
		assert_eq(Locations.current(), "loc_corridor")


func test_room_locked_while_she_is_in_the_kitchen() -> void:
	for moment: Array in [[1, 8 * 60], [3, 7 * 60], [3, 9 * 60 + 59]]:
		Clock.set_time(int(moment[0]), int(moment[1]))
		assert_eq(CharacterSchedule.location_of(WHO), "loc_kitchen")
		Locations.enter("loc_corridor")
		var result: Dictionary = Locations.use_door("door_neighbor")
		assert_false(bool(result["ok"]), Clock.format_now())
		assert_string_contains(str(result["text"]), "на кухне")
	GameState.set_flag("quest.main_second_day.kitchen")
	Clock.set_time(2, 12 * 60)
	assert_false(CharacterSchedule.room_open(WHO), "и по сюжету дня 2")


func test_evening_room_open() -> void:
	Clock.set_time(1, 19 * 60)
	Locations.enter("loc_corridor")
	assert_true(bool(Locations.use_door("door_neighbor")["ok"]))
	assert_eq(Locations.current(), ROOM)
	assert_eq(Locations.object("chr_roommate")["character"], WHO, "хозяйка в своей комнате")


## Сюжетная строка выше распорядка открывает комнату и днём.
func test_story_row_opens_the_room_by_day() -> void:
	GameState.set_flag("quest.main_settling.roommate_home")
	Clock.set_time(1, 13 * 60)
	assert_true(CharacterSchedule.room_open(WHO))


func test_night_room_locked_even_when_home() -> void:
	Clock.set_time(1, 23 * 60 + 59)
	assert_true(CharacterSchedule.room_open(WHO), "до полуночи можно зайти")
	Clock.set_time(2, 0)
	assert_true(CharacterSchedule.is_home(WHO))
	assert_false(CharacterSchedule.room_open(WHO))
	assert_ne(CharacterSchedule.locked_text(WHO), "", "ночью у двери — та же мысль")
	Clock.set_time(2, 3 * 60)
	assert_eq(str(CharacterSchedule.entry(WHO).get("pose")), "at_pc_leisure", "ночью — за ПК")
	assert_false(CharacterSchedule.room_open(WHO))


func test_eviction_points_to_the_corridor() -> void:
	Clock.set_time(1, 19 * 60)
	assert_eq(CharacterSchedule.evict_to(ROOM), "", "вечером комната открыта")
	Clock.set_time(2, 0)
	assert_eq(CharacterSchedule.evict_to(ROOM), "loc_corridor")
	assert_eq(CharacterSchedule.evict_to("loc_room"), "", "своя комната не выгоняет")


## За ПК с 22:00: первый час отдыхает, потом работает; консоль видна только после раскрытия.
func test_night_poses_by_hour_and_reveal() -> void:
	for step: Array in [[22 * 60, "at_pc_knees"], [23 * 60, "at_pc_leisure"], [60, "at_pc_leisure"]]:
		Clock.set_time(2, int(step[0]))
		assert_eq(str(CharacterSchedule.entry(WHO)["pose"]), step[1])
		_assert_frame_exists()
	GameState.set_flag("story.roommate_revealed")
	for step: Array in [[22 * 60, "at_pc_knees"], [23 * 60, "at_pc"], [60, "at_pc"]]:
		Clock.set_time(2, int(step[0]))
		assert_eq(str(CharacterSchedule.entry(WHO)["pose"]), step[1])
		_assert_frame_exists()


## У позы есть всё: кадр с персонажем, пустой на время разговора и силуэт.
func _assert_frame_exists() -> void:
	var frame: Dictionary = CharacterSchedule.frame_in(ROOM, WHO)
	for field: String in ["image", "empty", "mask"]:
		assert_true(ResourceLoader.exists(str(frame.get(field, ""))), "%s: %s" % [frame.get("pose"), field])


func test_character_stays_put_while_watched() -> void:
	Clock.set_time(3, 9 * 60 + 58)
	CharacterSchedule.look()
	Clock.set_time(3, 10 * 60 + 5)
	assert_eq(CharacterSchedule.objects_in("loc_kitchen").size(), 1, "герой смотрит — стоит на месте")
	assert_false(CharacterSchedule.is_home(WHO), "а по часам уже ушла: дверь заперта")
	CharacterSchedule.look()
	assert_true(CharacterSchedule.objects_in("loc_kitchen").is_empty(), "вернулся — её нет")


## День 1: переустановка ОС около 21:30, свет меняется в 22:00 — соседка до сна героя на том же месте.
func test_first_evening_roommate_does_not_jump() -> void:
	GameState.set_flag("quest.main_settling.roommate_home")
	for minute: int in range(21 * 60 + 30, 23 * 60 + 1):
		Clock.set_time(1, minute)
		var row: Dictionary = CharacterSchedule.entry(WHO)
		if row["at"] != ROOM or row["pose"] != "bed" or not CharacterSchedule.room_open(WHO):
			fail_test("%s: %s" % [Clock.format_now(), row])
			return
	pass_test("с 21:30 до 23:00 на кровати, дверь открыта")
