extends Node
## Проход пролога и первого дня в настоящем окне, со снимком каждой реплики:
##   godot --path . res://tools/shot_story.tscn [-- old]
## `old` — с прежним прологом (dlg_intro); `intro` — только пролог, до первой реплики в квартире;
## `arrival` — пролог и заселение, до обжитой комнаты.
## Клики — настоящими событиями мыши по дверям, монитору, персонажу и кнопкам, поэтому видно и то,
## чего не видят тесты: перекрытия, фокус, фоны. Кладёт PNG и список реплик в tools/out/story/.
## Нужен режим с окном (не --headless). Свои сейвы не трогать — запускать с другой папкой APPDATA.

const OUT: String = "res://tools/out/story/"
const FLASH: String = "item_flash_backup"

var _n: int = 0
var _log: PackedStringArray = []


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	# Сцены по ходу меняются — проход живёт отдельно от них.
	_run.call_deferred()


func _run() -> void:
	var root: Window = get_tree().root
	get_parent().remove_child(self)
	root.add_child(self)
	root.size = Vector2i(1280, 720)
	GameStart.begin()
	get_tree().change_scene_to_file(Screens.ROOM)
	await _wait(0.5)
	var old: bool = OS.get_cmdline_user_args().has("old")
	if old:
		DialogueManager.drop()
		DialogueManager.request("dlg_intro")
	await _read("dlg_intro" if old else "dlg_intro_short")
	if OS.get_cmdline_user_args().has("intro"):
		await _wait(1.0)
		await _shot("meet")
		_finish()
		return
	await _read("dlg_day1_meet")
	await _shot("corridor")
	await _door("loc_room")
	await _read("dlg_day1_room")
	await _shot("room")
	if OS.get_cmdline_user_args().has("arrival"):
		_finish()
		return
	await _object("bed")
	await _press("Sleep")
	await _shot("sleep_refused")
	PhoneOverlay.close()
	await _power(true)
	await _door("loc_room_desk")
	await _object("monitor")
	await _wait(0.5)
	await _shot("emergency")
	await _read("dlg_day1_pc_error")
	await _shot("after_error")
	await _leave_pc()
	await _door("loc_room")
	await _door("loc_corridor")
	await _door("loc_roommate_room")
	await _read("dlg_day1_knock")
	await _read("dlg_day1_usb")
	await _shot("jane_room")
	await _door("loc_corridor")
	await _door("loc_room")
	Room.insert(Inventory.first_uid(FLASH), Filesystem.for_node(Network.HOME_ID))
	await _power(false)
	await _power(true)
	await _read("dlg_day1_installed")
	Room.eject()
	await _read("dlg_day1_ejected")
	await _door("loc_corridor")
	await _door("loc_roommate_room")
	await _object("character")
	await _shot("topics")
	await _press("Topic_return_usb")
	await _read("dlg_day1_usb_return")
	await _door("loc_corridor")
	await _door("loc_room")
	await _read("dlg_day1_bedtime")
	await _door("loc_room_desk")
	await _object("monitor")
	await _shot("no_pc")
	await _door("loc_room")
	await _object("bed")
	await _press("Sleep")
	await _wait(1.0)
	await _shot("morning")
	_note("итог: этап «%s», закончен %s, день %d, %s" % [GameState.get_quest_stage("main_settling"),
		GameState.is_quest_completed("main_settling"), GameState.day, Locations.current()])
	_finish()


func _finish() -> void:
	var file: FileAccess = FileAccess.open(OUT + "log.txt", FileAccess.WRITE)
	file.store_string("\n".join(_log))
	file.close()
	get_tree().quit()


func _note(text: String) -> void:
	_log.append(text)
	print(text)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## Прочитать диалог, снимая реплики; дальше — кликом мыши, как игрок.
func _read(id: String) -> void:
	for i: int in 40:
		if DialogueManager.is_active():
			break
		await _wait(0.1)
	if not DialogueManager.is_active() or DialogueManager.current.id != id:
		_note("ОШИБКА: ждал %s, идёт %s" % [id, DialogueManager.current.id if DialogueManager.is_active() else "ничего"])
		await _shot("error")
		_finish()
		return
	while DialogueManager.is_active() and DialogueManager.current.id == id:
		var at: String = DialogueManager.current.node_id
		DialogueOverlay.set_speed(0.0)
		DialogueOverlay.show_node()
		await _wait(DialogueSpriteSwap.SWAP_OTHER_SECONDS + 0.1)
		while not DialogueOverlay.is_settled():
			await _wait(0.05)
		var shown: Dictionary = DialogueManager.current.node()
		await _shot("%s_%s" % [id, at], "%s | %s | спрайт: %s | фон: %s" % [DialogueOverlay.speaker_text(),
			DialogueOverlay.shown_text() if not shown.has("fade") else DialogueOverlay.fade_text(),
			DialogueOverlay.sprite_path().get_file() if DialogueOverlay.portrait_shown() else "—", DialogueOverlay.backdrop_visible()])
		if shown.has("input"):
			DialogueOverlay.input_field().text = "Макс"
			DialogueOverlay.submit_input()
		else:
			await _click(Vector2(640, 250))
		for i: int in 60:
			if not DialogueManager.is_active() or DialogueManager.current.id != id or DialogueManager.current.node_id != at:
				break
			await _wait(0.05)
			if i == 40:
				_note("ОШИБКА: клик не двигает %s/%s" % [id, at])
				DialogueManager.advance()
	await _wait(0.2)


func _click(at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		get_viewport().push_input(event)
		await get_tree().process_frame


func _object(kind: String, to: String = "") -> void:
	for object: Dictionary in Locations.objects(Locations.current()):
		if str(object.get("kind", "")) == kind or (kind == "door" and str(object.get("kind", "")) in ["turn", "back"]):
			if to.is_empty() or str(object.get("to", "")) == to:
				var button: Button = get_tree().current_scene.call("object_button", str(object["id"])) as Button
				if button != null:
					await _click_button(button)
					return
	_note("ОШИБКА: в %s нет объекта %s %s" % [Locations.current(), kind, to])


func _click_button(button: Button) -> void:
	# У объектов по маске середина прямоугольника бывает пустой — ищем точку, которая ловит клик.
	var rect: Rect2 = button.get_global_rect()
	var at: Vector2 = rect.get_center()
	for i: int in 100:
		if button._has_point(at - rect.position) if button.has_method("_has_point") else true:
			break
		at = rect.position + rect.size * Vector2((i % 10 + 0.5) / 10.0, (i / 10 + 0.5) / 10.0)
	await _click(at)
	await _wait(0.3)


func _door(to: String) -> void:
	await _object("door", to)
	await _wait(0.3)
	_note("дверь %s → %s, этап %s" % [to, Locations.current(), GameState.get_quest_stage("main_settling")])


func _press(node_name: String) -> void:
	var button: Button = get_tree().root.find_child(node_name, true, false) as Button
	if button == null or not button.is_visible_in_tree():
		_note("ОШИБКА: кнопки %s не видно" % node_name)
		return
	await _click(button.get_global_rect().get_center())
	await _wait(0.3)


## Питание — правилом: кнопка корпуса проверена своими тестами. Заставка идёт в реальном времени.
func _power(on: bool) -> void:
	if on:
		PcPower.power_on()
	else:
		PcPower.shut_down()
	for i: int in 900:
		await _wait(0.1)
		if PcPower.is_on() == on and not PcPower.is_booting() and DialogueOverlay.box.visible == DialogueManager.is_active() and BootOverlay.mode().is_empty():
			break
	await _wait(0.3)


func _leave_pc() -> void:
	get_tree().change_scene_to_file(Screens.ROOM)
	await _wait(0.5)


func _shot(file: String, info: String = "") -> void:
	for i: int in 3:
		await get_tree().process_frame
	_n += 1
	get_viewport().get_texture().get_image().save_png("%s%03d_%s.png" % [OUT, _n, file])
	_note("%03d %s %s" % [_n, file, info])
