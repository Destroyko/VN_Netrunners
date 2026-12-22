extends GutTest
## Затемнение при смене кадра (docs/gameplay/locations.md, «Затемнение при смене кадра»).

var _done: Array[String] = []


func before_each() -> void:
	GameState.reset()
	_done.clear()
	ScreenVeil.animate = true


func after_each() -> void:
	await _clear()
	ScreenVeil.animate = false


func _clear() -> void:
	while ScreenVeil.darkness() > 0.0 or ScreenVeil.is_dark():
		await get_tree().process_frame


func _cover(tag: String) -> bool:
	return ScreenVeil.cover(get_tree(), ScreenVeil.DOOR_SECONDS, func() -> void:
		_done.append("%s %.1f" % [tag, ScreenVeil.darkness()]))


func test_action_runs_only_in_full_darkness() -> void:
	assert_true(_cover("a"))
	assert_eq(_done, [] as Array[String])
	await _clear()
	assert_eq(_done, ["a 1.0"] as Array[String])


func test_second_click_while_darkening_is_ignored() -> void:
	_cover("a")
	assert_false(_cover("b"), "вторая дверь не срабатывает")
	await _clear()
	assert_eq(_done, ["a 1.0"] as Array[String])


func test_next_door_while_clearing_goes_on_from_there() -> void:
	_cover("a")
	while ScreenVeil.is_dark():
		await get_tree().process_frame
	await get_tree().process_frame
	assert_true(_cover("b"), "ждать полного просветления не нужно")
	assert_gt(ScreenVeil.darkness(), 0.3, "без рывка: темнеет с того же места")
	await _clear()
	assert_eq(_done, ["a 1.0", "b 1.0"] as Array[String])


func test_clock_stands_while_darkening() -> void:
	_cover("a")
	assert_true(Clock.is_paused())
	await _clear()
	assert_false(Clock.is_paused())


func test_change_asked_in_darkness_happens_at_once() -> void:
	ScreenVeil.cover(get_tree(), ScreenVeil.DOOR_SECONDS, func() -> void: _cover("inner"))
	await _clear()
	assert_eq(_done, ["inner 1.0"] as Array[String])


func test_door_and_quick_clicks() -> void:
	Locations.enter("loc_corridor")
	var room: Control = (load(Screens.ROOM) as PackedScene).instantiate() as Control
	add_child_autofree(room)
	room.call("click", "door_kitchen")
	assert_eq(Locations.current(), "loc_corridor", "пока темнеет — на месте")
	room.call("click", "door_room")
	room.call("click", "door_kitchen")
	await _clear()
	assert_eq(Locations.current(), "loc_kitchen")


func test_sleep_goes_through_the_dark() -> void:
	Clock.set_time(1, 23 * 60)
	var alarm := AlarmApp.new()
	add_child_autofree(alarm)
	alarm.set_alarm(8, 0)
	(alarm.find_child("Sleep", true, false) as Button).pressed.emit()
	assert_eq(GameState.minute, 23 * 60, "экран ещё не погас")
	await _clear()
	assert_eq(GameState.minute, 8 * 60)
