extends Node
## Переход ко сну в настоящем окне: клик по кровати вечером первого дня → часы → звонок утром.
##   godot --path . --write-movie tools/out/sleep/first.avi --fixed-fps 30 res://tools/shot_sleep.tscn -- first
## `first` — первая сюжетная ночь; `alarm` — обычный сон днём на два часа, через будильник; `click` — первая
## ночь, игрок кликает по часам: они бегут дальше. Печатает, что ожидалось. Запускать с другой папкой APPDATA: игра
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
	for word: String in ["alarm", "click"]:
		if OS.get_cmdline_user_args().has(word):
			mode = word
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
		_check("часы бегут, игра ещё стоит", get_tree().root.find_child("SleepClock", true, false) != null and GameState.day == 1)
		await _click(Vector2(640, 360))
		await _wait(0.1)
		_check("клик часы не пропускает", GameState.day == 1 and ScreenVeil.is_dark())
	while ScreenVeil.is_dark() or ScreenVeil.darkness() > 0.0:
		await get_tree().process_frame
	await _wait(1.5)
	_check("проснулся: %s" % Clock.format_now(), GameState.minute == (16 * 60 if mode == "alarm" else 8 * 60))
	if mode != "alarm":
		_check("звонит мама", DialogueManager.is_active() and DialogueManager.current.id == "dlg_day2_mom_call")
	get_tree().quit()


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
