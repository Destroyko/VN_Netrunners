extends GutTest
## Разовые звуки, клавиши и далёкие звуки квартиры: когда звучат и когда молчат. Записи проверяет человек на слух.

var room: Control


func before_each() -> void:
	GameState.reset()
	DialogueManager.clear()
	Clock.reset_pauses()
	Clock.stop()
	Locations.enter("loc_room")
	EventBus.game_loaded.emit("test")
	room = (load(Screens.ROOM) as PackedScene).instantiate() as Control
	get_tree().root.add_child(room)
	get_tree().current_scene = room
	await wait_process_frames(2)
	GameSound._since_notice = GameSound.PACK_SECONDS
	GameSound.played.clear()


func after_each() -> void:
	DialogueManager.clear()
	get_tree().current_scene = null
	room.queue_free()
	GameState.reset()
	await wait_process_frames(2)


func _count(id: String) -> int:
	return GameSound.played.count(id)


func test_every_sound_loads() -> void:
	for id: String in DataLoader.load_json(GameSound.DATA) as Dictionary:
		if id != "_note":
			assert_gt(GameSound.seconds_of(id), 0.0, id)


func test_loops_are_loops() -> void:
	for name: String in ["street_day", "street_night", "park_day", "park_night"]:
		var loop: AudioStreamWAV = load("res://assets/audio/amb_%s.wav" % name) as AudioStreamWAV
		assert_eq(loop.loop_mode, AudioStreamWAV.LOOP_FORWARD, name)


func test_door_sounds_only_where_there_is_a_door() -> void:
	Locations.enter("loc_room_desk")
	Locations.enter("loc_room")
	assert_eq(_count("door"), 0, "сел за стол и встал")
	Locations.enter("loc_corridor")
	assert_eq(_count("door"), 1)
	Locations.enter("loc_kitchen")
	Locations.enter("loc_corridor")
	assert_eq(_count("door"), 1, "на кухню — арка")
	Locations.enter("loc_roommate_room")
	assert_eq(_count("door"), 2)


## Звук — в момент клика, а не когда экран погас (разработчик, 25.12.2026); и только один.
func test_door_sounds_at_the_click() -> void:
	ScreenVeil.animate = true
	room.call("click", "back")
	assert_eq(_count("door"), 1, "сразу")
	assert_eq(Locations.current(), "loc_room", "экран ещё гаснет")
	await wait_until(func() -> bool: return Locations.current() == "loc_corridor", 3.0)
	assert_eq(_count("door"), 1, "второй раз на входе не звучит")
	ScreenVeil.animate = false
	await wait_until(func() -> bool: return ScreenVeil.darkness() == 0.0, 3.0)
	Locations.enter("loc_room")
	assert_eq(_count("door"), 2, "перешёл не кликом - на входе")


## «Спустя полтора часа» приводит героя домой в темноте: двери он не открывал (разработчик, 25.12.2026).
func test_no_door_sound_on_a_black_screen() -> void:
	Locations.enter("loc_park")
	var before: int = _count("door")
	DialogueManager.request("dlg_day2_jogging")
	while DialogueManager.is_active():
		DialogueManager.advance()
	assert_eq(Locations.current(), "loc_corridor")
	assert_eq(_count("door"), before)
	assert_eq(Needs.energy(), 20.0, "последствия — после промотки")


func test_knock_is_heard_once() -> void:
	DialogueManager.request("dlg_day1_knock")
	assert_eq(_count("knock"), 1)
	DialogueManager.advance()
	assert_eq(_count("knock"), 1)


func test_neighbour_opens_the_door_once() -> void:
	DialogueManager.request("dlg_day1_meet")
	DialogueManager.advance()
	assert_eq(_count("door"), 1)


func test_pack_of_notices_is_one_sound() -> void:
	for i: int in 4:
		EventBus.notification_shown.emit("message")
	EventBus.notification_shown.emit("mail")
	assert_eq(_count("message_in") + _count("mail"), 1)


func test_notices_during_sleep_sound_once_after_it() -> void:
	GameState.set_var(Rest.VAR_ASLEEP, true)
	EventBus.notification_shown.emit("message")
	EventBus.notification_shown.emit("mail")
	assert_eq(GameSound.played.size(), 0)
	GameState.set_var(Rest.VAR_ASLEEP, false)
	EventBus.rested.emit(Rest.MODE_SLEEP, 480, "")
	assert_eq(Array(GameSound.played), ["mail"])


func test_notice_waits_for_the_end_of_a_talk() -> void:
	DialogueManager.request("dlg_day1_knock")
	GameSound.played.clear()
	EventBus.notification_shown.emit("message")
	assert_eq(_count("message_in"), 0)
	DialogueManager.clear()
	assert_eq(_count("message_in"), 1)


func test_flash_drive_in_and_out() -> void:
	var uid: String = Inventory.add(Inventory.HERO, "item_flash_backup", "", true)
	assert_eq(_count("usb"), 0, "в кармане — молча")
	assert_eq(Inventory.move(uid, Inventory.PC), "")
	assert_eq(_count("usb"), 1)
	Inventory.rename(uid, "ключ")
	assert_eq(_count("usb"), 1, "переименовал — не вынул")
	assert_eq(Inventory.move(uid, Inventory.HERO), "")
	assert_eq(_count("usb"), 2)


func test_loaded_system_greets_and_broken_one_complains() -> void:
	Locations.enter("loc_room_desk")
	PcPower.shut_down()
	GameState.set_var("pc.os", Terminal.OS_OLD)
	PcPower.power_on()
	assert_eq(_count("error"), 1)
	assert_eq(_count("login"), 0)
	PcPower.shut_down()
	GameState.set_var("pc.os", "normal")
	PcPower.power_on()
	assert_eq(_count("login"), 1)


func test_shutdown_has_its_own_sound_and_reboot_does_not() -> void:
	Locations.enter("loc_room_desk")
	for i: int in 200:
		if PcSound.is_sounding():
			break
		await wait_process_frames(1)
	Clock.start()
	PcPower.reboot()
	await wait_process_frames(3)
	assert_false(PcSound.is_stopping(), "перезагрузка: вентиляторы не останавливались")
	PcPower.abort_boot()
	await wait_process_frames(3)
	assert_true(PcSound.is_stopping())
	Clock.cancel_fast_forward()
	Clock.stop()


func _key(code: Key, echo: bool = false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	event.echo = echo
	get_viewport().push_input(event)


func test_keys_sound_only_in_a_field() -> void:
	var before: int = KeySound.presses
	_key(KEY_A)
	assert_eq(KeySound.presses, before, "поля нет — клавиши молчат")
	var field := LineEdit.new()
	room.add_child(field)
	field.grab_focus()
	_key(KEY_A)
	assert_eq(KeySound.presses, before + 1)
	_key(KEY_A, true)
	_key(KEY_SHIFT)
	assert_eq(KeySound.presses, before + 1, "удержание и Shift — без звука")
	field.editable = false
	_key(KEY_A)
	assert_eq(KeySound.presses, before + 1, "поле закрыто")


func test_keys_go_round_without_repeats() -> void:
	var previous: int = -1
	var heard: Dictionary = {}
	for i: int in KeySound.COUNT * 6:
		KeySound.press()
		assert_ne(KeySound.last, previous)
		previous = KeySound.last
		heard[previous] = true
	assert_eq(heard.size(), KeySound.COUNT)


func test_window_sound_replaces_the_click() -> void:
	await wait_process_frames(2)
	UiSound.clicks = 0
	UiSound.window(true)
	UiSound.click()
	assert_eq(UiSound.clicks, 0, "щелчок того же нажатия молчит")
	assert_eq(_count("window"), 1)


func test_park_sounds_by_time_of_day() -> void:
	GameState.minute = 12 * 60
	Locations.enter("loc_park")
	await wait_process_frames(5)
	assert_eq(AmbientSound.playing(), "res://assets/audio/amb_park_day.wav")
	GameState.minute = 20 * 60
	await wait_seconds(2.5)
	assert_eq(AmbientSound.playing(), "res://assets/audio/amb_park_night.wav")
	Locations.enter("loc_room")
	await wait_seconds(1.5)
	assert_eq(AmbientSound.playing(), "", "в квартире круга нет")


func test_pause_menu_holds_the_sounds_and_lets_them_go_on() -> void:
	GameState.minute = 12 * 60
	Locations.enter("loc_park")
	GameSound.play("phone_ring")
	await wait_seconds(0.6)
	var park: AudioStreamPlayer = AmbientSound._player
	var ring: AudioStreamPlayer = GameSound._players["phone_ring"]
	Clock.pause(PauseMenu.PAUSE_REASON)
	await wait_process_frames(3)
	assert_true(park.stream_paused)
	assert_true(ring.stream_paused)
	var at: float = park.get_playback_position()
	GameSound.play("knock")
	await wait_seconds(0.5)
	assert_almost_eq(park.get_playback_position(), at, 0.1, "стоит на месте")
	assert_false((GameSound._players["knock"] as AudioStreamPlayer).stream_paused, "образец в настройках слышно")
	Clock.resume(PauseMenu.PAUSE_REASON)
	await wait_seconds(0.4)
	assert_false(park.stream_paused)
	assert_false(ring.stream_paused)
	assert_between(park.get_playback_position(), at + 0.1, at + 1.5, "продолжилось, а не началось заново")
	GameSound.stop("phone_ring")


## Птицы в квартире нет: одинокий писк в полсекунды принимается за звук игры (багрепорт 25.12.2026).
func test_far_sounds_in_the_flat_only_and_no_birds() -> void:
	GameState.minute = 9 * 60
	for i: int in 12:
		AmbientSound.hurry_rare()
		await wait_process_frames(1)
		assert_eq(AmbientSound.rare_last, "res://assets/audio/sfx_far_car.wav")
	Locations.enter("loc_corridor")
	var before: int = AmbientSound.rare_count
	AmbientSound.hurry_rare()
	await wait_process_frames(3)
	assert_eq(AmbientSound.rare_count, before, "в коридоре окна нет")


func test_toast_on_the_empty_desk_is_silent() -> void:
	var screen := PcScreen.new()
	add_child_autofree(screen)
	var toasts := MessageToasts.new()
	screen.add_child(toasts)
	toasts.on_system("Готово", "файл")
	assert_eq(_count("message_in"), 0, "герой в комнате")
	var near := MessageToasts.new()
	add_child_autofree(near)
	near.on_system("Готово", "файл")
	assert_eq(_count("message_in"), 1, "герой за столом")
