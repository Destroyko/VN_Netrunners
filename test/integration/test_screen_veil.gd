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


func _click() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	get_viewport().push_input(event)


func _sleep_clock() -> SleepClock:
	return get_tree().root.find_child("SleepClock", true, false) as SleepClock


func _until_clock() -> void:
	while _sleep_clock() == null:
		await get_tree().process_frame


func test_clock_runs_from_bedtime_to_wake_up() -> void:
	Clock.set_time(1, 23 * 60)
	var clock := SleepClock.new(9 * 60, 2.0)
	add_child_autofree(clock)
	assert_string_contains(clock.time_text(), "4 апреля 23:00")
	clock.advance(1.2)
	assert_string_contains(clock.time_text(), "5 апреля", "после полуночи дата сменилась")
	assert_false(clock.is_done())
	clock.advance(1.2)
	assert_string_contains(clock.time_text(), "08:00", "время подъёма видно до конца показа")
	clock.advance(0.5)
	assert_true(clock.is_done())


func test_long_sleep_runs_longer_at_the_same_speed() -> void:
	var night: float = SleepClock.run_seconds(8 * 60)
	assert_almost_eq(SleepClock.run_seconds(16 * 60), night * 2.0, 0.001)
	assert_lt(SleepClock.run_seconds(3 * 60), night)
	assert_eq(SleepClock.run_seconds(5), SleepClock.seconds_of("min_run"), "короткий сон успевает прочитаться")


func test_game_does_not_change_while_the_clock_runs() -> void:
	Clock.set_time(1, 23 * 60)
	SleepClock.fall_asleep(get_tree(), 8 * 60)
	await _until_clock()
	assert_eq(Clock.total_minutes(), 23 * 60, "вышел из игры посреди показа — сохранение цело")
	assert_false(Rest.is_asleep())
	assert_true(Clock.is_paused())
	await _clear()
	assert_eq(GameState.day, 2)
	assert_false(Clock.is_paused())
	assert_null(_sleep_clock())


func test_click_does_not_skip_the_clock() -> void:
	Clock.set_time(1, 23 * 60)
	SleepClock.fall_asleep(get_tree(), 8 * 60)
	await _until_clock()
	_click()
	await wait_process_frames(3)
	assert_not_null(_sleep_clock(), "часы бегут дальше")
	assert_eq(GameState.minute, 23 * 60)
	await _clear()
	assert_eq(GameState.minute, 8 * 60)
	assert_eq(GameState.day, 2)


func test_nap_for_an_hour() -> void:
	Clock.set_time(3, 14 * 60)
	SleepClock.fall_asleep(get_tree(), 15 * 60)
	await _clear()
	assert_eq(GameState.day, 3)
	assert_eq(GameState.minute, 15 * 60)


func test_bed_with_the_gate_open_needs_no_alarm() -> void:
	Clock.set_time(1, 23 * 60)
	GameState.set_flag(Gates.SLEEP_NOW, true)
	var room: Control = (load(Screens.ROOM) as PackedScene).instantiate() as Control
	add_child_autofree(room)
	room.call("click", "bed")
	assert_false(PhoneOverlay.is_open(), "будильник не спрашивают")
	assert_true(ScreenVeil.is_dark())
	await _clear()
	assert_eq(GameState.minute, Rest.default_alarm())
	assert_eq(GameState.day, 2)
