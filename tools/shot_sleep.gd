extends Node
## Переход ко сну в настоящем окне: клик по кровати вечером первого дня → часы → звонок утром.
##   godot --path . --write-movie tools/out/sleep/first.avi --fixed-fps 30 res://tools/shot_sleep.tscn -- first
## `first` — первая сюжетная ночь; `alarm` — обычный сон днём на два часа, через будильник; `click` — первая
## ночь, игрок кликает по часам: они бегут дальше; `letter`, `letter_wait`, `letter_bench` — сон, ожидание по телефону и
## на скамейке днём перед шестым заказом: письмо прерывает их в 22:10. Печатает, что ожидалось. Запускать с другой папкой APPDATA: игра
## автосохраняется.


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var root: Window = get_tree().root
	get_parent().remove_child(self)
	root.add_child(self)
	root.mouse_passthrough = true
	root.size = Vector2i(1280, 720)
	GameState.reset()
	Clock.reset_pauses()
	GameState.set_flag("gate.room_settled", true)
	GameState.set_var("pc.os", "normal")
	GameState.set_var("hero.name", "Макс")
	CharacterNames.reveal("roommate")
	Locations.enter("loc_room")
	var mode: String = "first"
	for word: String in ["alarm", "click", "letter", "letter_wait", "letter_bench"]:
		if OS.get_cmdline_user_args().has(word):
			mode = word
	if mode.begins_with("letter"):
		await _run_letter(mode)
		get_tree().quit()
		return
	if mode == "alarm":
		Clock.set_time(3, 14 * 60)
	else:
		Clock.set_time(1, 22 * 60 + 40)
		Quests.start("main_settling")
		DialogueManager.clear()
		GameState.set_quest_stage("main_settling", "sleep")
		# Эффекты этапа — из данных, вместе с воротами; его реплика перед сном здесь не нужна.
		Effects.apply_all(Quests.current_stage("main_settling").get("effects", []) as Array)
		DialogueManager.clear()
	get_tree().change_scene_to_file(Screens.ROOM)
	await _wait(1.2)
	var bed: Button = get_tree().current_scene.call("object_button", "bed") as Button
	await _click(_point_of(bed))
	if mode == "alarm":
		await _wait(0.8)
		(PhoneOverlay.app_node() as AlarmApp).set_alarm(16, 0)
		await _wait(0.4)
		await _click((get_tree().root.find_child("Sleep", true, false) as Button).get_global_rect().get_center())
	_check("экран гаснет", ScreenVeil.is_dark())
	_check("телефон с будильником только в обычную ночь", PhoneOverlay.is_open() == (mode == "alarm"))
	if mode == "click":
		await _wait(1.4)
		_check("часы бегут", get_tree().root.find_child("TimeSkip", true, false) != null)
		await _click(Vector2(640, 360))
		await _wait(0.1)
		_check("клик часы не пропускает", ScreenVeil.is_dark())
	while ScreenVeil.is_dark() or ScreenVeil.darkness() > 0.0:
		await get_tree().process_frame
	await _wait(1.5)
	_check("проснулся: %s" % Clock.format_now(), GameState.minute == (16 * 60 if mode == "alarm" else 8 * 60))
	if mode != "alarm":
		_check("звонит мама", DialogueManager.is_active() and DialogueManager.current.id == "dlg_day2_mom_call")
	get_tree().quit()


## Герой ждёт шестой заказ: до письма несколько часов, будильник стоит позже него.
func _run_letter(mode: String) -> void:
	Clock.set_time(5, 17 * 60)
	Needs.set_energy(60.0)
	NeedsManager.always_on = true
	Quests.start("side_first_job")
	GameState.set_var(Schedule.VAR_QUEUE, [])
	GameState.set_quest_stage("side_first_job", "wait_evening")
	DialogueManager.clear()
	if mode == "letter_bench":
		Locations.enter("loc_park")
	get_tree().change_scene_to_file(Screens.ROOM)
	await _wait(1.2)
	if mode == "letter_wait":
		PhoneOverlay.open_alarm(PackedStringArray([Rest.MODE_WAIT]))
	else:
		var place: String = "bench" if mode == "letter_bench" else "bed"
		await _click(_point_of(get_tree().current_scene.call("object_button", place) as Button))
	await _wait(0.8)
	(PhoneOverlay.app_node() as AlarmApp).set_alarm(23, 55)
	await _wait(0.4)
	var button: String = "Sleep" if mode == "letter" else "Wait"
	await _click((get_tree().root.find_child(button, true, false) as Button).get_global_rect().get_center())
	_check("экран гаснет", ScreenVeil.is_dark())
	var seen: bool = false
	while ScreenVeil.is_dark():
		await get_tree().process_frame
		var clock: Node = get_tree().root.find_child("TimeSkip", true, false)
		if not seen and clock != null and Rest.is_running() and GameState.minute == 22 * 60 + 10:
			seen = true
			await _shoot(mode + "_1_clock")
	while ScreenVeil.darkness() > 0.0:
		await get_tree().process_frame
	await _wait(0.5)
	await _shoot(mode + "_2_awake")
	_check("разбудило письмо: %s, сил %d" % [Clock.format_now(), Needs.energy()], GameState.minute == 22 * 60 + 10)
	_check("конверт виден", PhoneOverlay.banner().visible)
	_check("телефон убран", not PhoneOverlay.is_open())


func _shoot(shot: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://tools/out/sleep_%s.png" % shot)


func _check(what: String, ok: bool) -> void:
	print("%s %s" % ["ок    " if ok else "ОШИБКА", what])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## Кровать кликается по маске: ищем точку, которая ловит клик.
func _point_of(button: Button) -> Vector2:
	var rect: Rect2 = button.get_global_rect()
	for i: int in 1600:
		var at: Vector2 = rect.size * Vector2((i % 40 + 0.5) / 40.0, ((i / 40 + 20) % 40 + 0.5) / 40.0)
		if button._has_point(at):
			return rect.position + at
	return rect.get_center()


func _click(at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		get_viewport().push_input(event)
		await get_tree().process_frame
