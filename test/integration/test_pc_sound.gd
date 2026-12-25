extends GutTest
## Звук своего ПК и фон палаты: когда слышно и когда тихо. Сами записи проверяет человек на слух.

var room: Control


func before_each() -> void:
	GameState.reset()
	DialogueManager.clear()
	Clock.reset_pauses()
	Clock.cancel_fast_forward()
	Clock.stop()
	Locations.enter("loc_room_desk")
	room = (load(Screens.ROOM) as PackedScene).instantiate() as Control
	get_tree().root.add_child(room)
	get_tree().current_scene = room


func after_each() -> void:
	DialogueManager.clear()
	Clock.stop()
	Clock.cancel_fast_forward()
	PcPower.abort_boot()
	get_tree().current_scene = null
	room.queue_free()
	GameState.reset()
	await wait_seconds(0.1)


func _wait_until_sounds(on: bool) -> void:
	await wait_process_frames(2)
	for i: int in 200:
		if PcSound.is_sounding() == on:
			return
		await wait_process_frames(2)


func test_hum_is_heard_in_the_room_only() -> void:
	await _wait_until_sounds(true)
	assert_true(PcSound.is_sounding(), "ПК включён, герой у стола")
	Locations.enter("loc_kitchen")
	await _wait_until_sounds(false)
	assert_false(PcSound.is_sounding(), "на кухне не слышно")
	Locations.enter("loc_room")
	await _wait_until_sounds(true)
	assert_true(PcSound.is_sounding())


func test_power_off_silences_it() -> void:
	await _wait_until_sounds(true)
	PcPower.shut_down()
	await _wait_until_sounds(false)
	assert_false(PcSound.is_sounding())


func test_power_on_beeps_once() -> void:
	PcPower.shut_down()
	await _wait_until_sounds(false)
	Clock.start()
	var before: int = PcSound.beeps
	PcPower.power_on()
	assert_true(PcSound.is_sounding(), "раскрутка — сразу по кнопке")
	assert_eq(PcSound.beeps, before, "писк — чуть позже кнопки")
	await wait_seconds(PcSound.BEEP_DELAY + 0.3)
	assert_eq(PcSound.beeps, before + 1)


func test_reboot_keeps_the_hum_and_beeps_after_shutdown() -> void:
	await _wait_until_sounds(true)
	Clock.start()
	var before: int = PcSound.beeps
	PcPower.reboot()
	await wait_process_frames(3)
	assert_true(PcSound.is_sounding(), "вентиляторы не останавливались")
	assert_eq(PcSound.beeps, before, "ПК ещё выключается")
	for i: int in 400:
		if PcSound.beeps > before:
			break
		await wait_process_frames(2)
	assert_eq(PcSound.beeps, before + 1)
	assert_true(PcPower.is_booting(), "пискнуло во время проверки железа")


func test_pause_menu_holds_the_hum() -> void:
	await _wait_until_sounds(true)
	await wait_seconds(0.5)
	Clock.pause(PauseMenu.PAUSE_REASON)
	await wait_process_frames(3)
	var at: float = PcSound._run.get_playback_position()
	assert_true(PcSound._run.stream_paused)
	await wait_seconds(0.5)
	assert_almost_eq(PcSound._run.get_playback_position(), at, 0.1)
	Clock.resume(PauseMenu.PAUSE_REASON)
	await wait_seconds(0.4)
	assert_between(PcSound._run.get_playback_position(), at + 0.1, at + 1.5, "гул продолжился")


func test_no_beep_when_power_is_cut_at_once() -> void:
	PcPower.shut_down()
	await _wait_until_sounds(false)
	Clock.start()
	var before: int = PcSound.beeps
	PcPower.power_on()
	PcPower.abort_boot()
	await wait_seconds(PcSound.BEEP_DELAY + 0.3)
	assert_eq(PcSound.beeps, before)


func test_hum_loops_without_the_start() -> void:
	var run: AudioStreamWAV = load(PcSound.RUN_SOUND) as AudioStreamWAV
	assert_eq(run.loop_mode, AudioStreamWAV.LOOP_FORWARD)
	assert_almost_eq(float(run.loop_begin) / run.mix_rate, PcSound.HUM_FROM, 0.001)


func test_ward_sounds_only_on_its_picture() -> void:
	DialogueManager.request("dlg_intro_short")
	await wait_process_frames(5)
	assert_eq(AmbientSound.playing(), "", "пролог начинается на чёрном экране")
	_step_to("l08")
	await wait_process_frames(5)
	assert_eq(AmbientSound.playing(), "res://assets/audio/amb_ward.wav")
	_step_to("l13")
	await wait_seconds(1.5)
	assert_eq(AmbientSound.playing(), "", "у двери при выписке приборов нет")
	DialogueManager.clear()


func _step_to(node: String) -> void:
	for i: int in 40:
		if DialogueManager.current == null or DialogueManager.current.node_id == node:
			return
		DialogueManager.advance()
