extends GutTest
## Персонажи по расписанию (docs/gameplay/locations.md, «Персонажи в локациях: расписание»):
## где `roommate` в разное время, дверь с `owner`, вывод героя из закрытой комнаты.
## День 1 — суббота, день 3 — понедельник (balance.json, start_date).

const WHO: String = "roommate"
const ROOM: String = "loc_roommate_room"


func before_each() -> void:
	GameState.reset()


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


func test_weekend_day_room_open() -> void:
	Clock.set_time(1, 13 * 60)
	assert_true(CharacterSchedule.room_open(WHO))
	Locations.enter("loc_corridor")
	assert_true(bool(Locations.use_door("door_neighbor")["ok"]))
	assert_eq(Locations.current(), ROOM)
	assert_eq(Locations.object("chr_roommate")["character"], WHO, "хозяйка в своей комнате")


func test_night_room_locked_even_when_home() -> void:
	Clock.set_time(1, 23 * 60)
	assert_true(CharacterSchedule.is_home(WHO))
	assert_false(CharacterSchedule.room_open(WHO))
	Clock.set_time(2, 3 * 60)
	assert_eq(str(CharacterSchedule.entry(WHO).get("pose")), "at_pc", "ночью — за ПК")
	assert_false(CharacterSchedule.room_open(WHO))


func test_eviction_points_to_the_corridor() -> void:
	Clock.set_time(1, 13 * 60)
	assert_eq(CharacterSchedule.evict_to(ROOM), "", "днём комната открыта")
	Clock.set_time(1, 22 * 60)
	assert_eq(CharacterSchedule.evict_to(ROOM), "loc_corridor")
	assert_eq(CharacterSchedule.evict_to("loc_room"), "", "своя комната не выгоняет")
