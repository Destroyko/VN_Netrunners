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


func _skip() -> TimeSkip:
	return get_tree().root.find_child("TimeSkip", true, false) as TimeSkip


func _until_clock() -> void:
	while _skip() == null:
		await get_tree().process_frame


func test_clock_runs_from_bedtime_to_wake_up() -> void:
	Clock.set_time(1, 23 * 60)
	var clock: TimeSkip = TimeSkip.of_session(Rest.sleeping(8 * 60))
	add_child_autofree(clock)
	assert_string_contains(clock.time_text(), "4 апреля 23:00")
	clock.advance(TimeSkip.APPEAR_SECONDS + TimeSkip.run_seconds(9 * 60) * 0.6)
	assert_string_contains(clock.time_text(), "5 апреля", "после полуночи дата сменилась")
	assert_false(clock.is_done())
	clock.advance(TimeSkip.run_seconds(9 * 60))
	assert_string_contains(clock.time_text(), "08:00", "время подъёма видно до конца показа")
	clock.advance(1.0)
	assert_true(clock.is_done())
	RestSession.current.finish()


func test_long_sleep_runs_longer_at_the_same_speed() -> void:
	var night: float = TimeSkip.run_seconds(8 * 60)
	assert_almost_eq(TimeSkip.run_seconds(16 * 60), night * 2.0, 0.001)
	assert_lt(TimeSkip.run_seconds(3 * 60), night)
	assert_eq(TimeSkip.run_seconds(5), TimeSkip.seconds_of("min_run"), "короткий сон успевает прочитаться")


## На экране настоящие минуты и настоящие силы; посреди промотки игру не сохранить.
func test_screen_shows_what_the_hero_gets() -> void:
	NeedsManager.always_on = true
	Clock.set_time(1, 23 * 60)
	Needs.set_energy(40.0)
	TimeSkip.fall_asleep(get_tree(), 8 * 60)
	await _until_clock()
	assert_true(Clock.is_paused())
	assert_false(SaveSystem.can_save())
	var last: String = ""
	while _skip() != null:
		var now: int = GameState.minute
		assert_string_contains(_skip().time_text(), "%02d:%02d" % [now / 60, now % 60])
		last = _skip().energy_text()
		await get_tree().process_frame
	await _clear()
	NeedsManager.always_on = false
	assert_eq(GameState.day, 2)
	assert_eq(last, str(roundi(Needs.energy())))
	assert_gt(Needs.energy(), 90.0)
	assert_false(Clock.is_paused())
	assert_true(SaveSystem.can_save())


func test_waiting_stops_the_clock_at_the_red_mark() -> void:
	NeedsManager.always_on = true
	Clock.set_time(2, 12 * 60)
	Needs.set_energy(22.0)
	TimeSkip.wait(get_tree(), 20 * 60, false)
	await _until_clock()
	var last: String = ""
	while _skip() != null:
		last = "%s %s" % [_skip().time_text(), _skip().energy_text()]
		assert_false(_skip().satiety_shown(), "голода в игре ещё нет")
		await get_tree().process_frame
	await _clear()
	NeedsManager.always_on = false
	assert_lt(GameState.minute, 14 * 60)
	assert_true(last.ends_with("%02d:%02d 20" % [GameState.minute / 60, GameState.minute % 60]), last)


func test_click_does_not_skip_the_clock() -> void:
	Clock.set_time(1, 23 * 60)
	TimeSkip.fall_asleep(get_tree(), 8 * 60)
	await _until_clock()
	_click()
	await wait_process_frames(3)
	assert_not_null(_skip(), "часы бегут дальше")
	await _clear()
	assert_eq(GameState.minute, 8 * 60)
	assert_eq(GameState.day, 2)


func test_nap_for_an_hour() -> void:
	Clock.set_time(3, 14 * 60)
	TimeSkip.fall_asleep(get_tree(), 15 * 60)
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


class LeavingScene extends Node:
	var shown: int = 0

	func leave() -> void:
		ScreenVeil.cover(get_tree(), ScreenVeil.DOOR_SECONDS, func() -> void: shown += 1)


## Сцену удалили, пока экран гаснет (ISS-033): действовать некому, но экран проясняется и часы идут.
func test_scene_removed_while_darkening_does_not_leave_the_screen_black() -> void:
	var room := LeavingScene.new()
	add_child(room)
	room.leave()
	await get_tree().process_frame
	room.free()
	for i: int in 200:
		if not ScreenVeil.is_dark() and ScreenVeil.darkness() <= 0.0:
			break
		await get_tree().process_frame
	assert_false(ScreenVeil.is_dark())
	assert_false(Clock.is_paused())
	assert_true(_cover("дальше"), "следующий переход работает")


## Загрузили игру, пока экран гаснет: прежний переход в загруженную партию не попадает (бот-хаос, 25.12.2026).
func test_loading_while_darkening_drops_the_old_action() -> void:
	_cover("старая дверь")
	await get_tree().process_frame
	EventBus.game_loaded.emit("test")
	await _clear()
	assert_eq(_done.size(), 0)
	assert_true(_cover("новая дверь"))
	await _clear()
	assert_eq(_done.size(), 1)


## Пока гаснет, управление заперто, как в разговоре (разработчик, 25.12.2026): Esc не открывает паузу, клавиши
## не достают телефон и инвентарь. Просветлело — всё снова работает.
func test_keys_do_nothing_while_darkening() -> void:
	GameStart.begin()
	DialogueManager.clear()
	Locations.enter("loc_room")
	await _clear()
	var room: Control = (load(Screens.ROOM) as PackedScene).instantiate() as Control
	get_tree().root.add_child(room)
	await get_tree().process_frame
	DialogueManager.clear()
	_cover("a")
	for code: Key in [KEY_ESCAPE, KEY_Q, KEY_J, KEY_I]:
		_press(code)
	await get_tree().process_frame
	assert_false(Clock.is_paused_by(PauseMenu.PAUSE_REASON), "Esc не открыл паузу")
	assert_false(PhoneOverlay.is_open())
	assert_false(InventoryOverlay.is_open())
	await _clear()
	_press(KEY_ESCAPE)
	await get_tree().process_frame
	assert_true(Clock.is_paused_by(PauseMenu.PAUSE_REASON), "после затемнения Esc работает")
	(room.call("pause_menu") as PauseMenu).close()
	room.free()


func _press(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	get_viewport().push_input(event)
