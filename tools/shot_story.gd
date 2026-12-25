extends Node
## Проход пролога и первого дня в настоящем окне, со снимком каждой реплики:
##   godot --path . res://tools/shot_story.tscn [-- intro]
## `intro` — только пролог, до первой реплики в квартире;
## `arrival` — пролог и заселение, до обжитой комнаты; `visit` — сразу визит к соседке за флешкой;
## `day2` — сразу второй день, от звонка мамы до сна; `night` — ночь после заказа 6, до конца главы 1; `caught` — концовка с задержанием; `evening` — от расстановки вещей до сна первого дня.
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
	if OS.get_cmdline_user_args().has("visit"):
		_skip_to_visit()
	if OS.get_cmdline_user_args().has("day2"):
		_skip_to_day2()
	var night: bool = OS.get_cmdline_user_args().has("night")
	if night:
		_skip_to_night()
	var evening: bool = OS.get_cmdline_user_args().has("evening")
	if evening:
		_drain()
	get_tree().change_scene_to_file(Screens.ROOM)
	await _wait(0.5)
	if OS.get_cmdline_user_args().has("caught"):
		DialogueManager.clear()
		DialogueManager.request("dlg_day5_caught")
		await _read("dlg_day5_caught")
		_finish()
		return
	if night:
		await _night()
		_finish()
		return
	if OS.get_cmdline_user_args().has("day2"):
		await _day2()
		_finish()
		return
	if OS.get_cmdline_user_args().has("visit"):
		await _visit()
		_finish()
		return
	if not evening:
		await _read("dlg_intro_short")
		if OS.get_cmdline_user_args().has("intro"):
			await _wait(1.0)
			await _shot("meet")
			_finish()
			return
		await _read("dlg_day1_meet")
		await _shot("corridor")
		await _hover("door_room")
		await _shot("corridor_hover")
	await _door("loc_room")
	await _read("dlg_day1_room")
	await _shot("room")
	if OS.get_cmdline_user_args().has("arrival"):
		_finish()
		return
	await _door("loc_corridor")
	await _door("loc_roommate_room")
	await _wait(2.5)
	await _shot("no_visit")
	await _close_thought()
	await _door("loc_room")
	await _object("bed")
	await _press("Sleep")
	await _shot("sleep_refused")
	await _close_thought()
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
	await _visit()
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
	await _greeting("return", "Вернуть флешку")
	await _read("dlg_day1_usb_return")
	await _door("loc_corridor")
	await _door("loc_room")
	await _read("dlg_day1_bedtime")
	await _door("loc_room_desk")
	await _object("monitor")
	await _shot("no_pc")
	await _close_thought()
	await _door("loc_room")
	await _object("bed")
	await _slept()
	await _shot("morning")
	_note("итог: этап «%s», закончен %s, день %d, %s" % [GameState.get_quest_stage("main_settling"),
		GameState.is_quest_completed("main_settling"), GameState.day, Locations.current()])
	_finish()


## Визит за флешкой: дверь, «Входи», клик по соседке, «Ничего», снова клик, тема.
func _visit() -> void:
	await _door("loc_corridor")
	await _door("loc_roommate_room")
	await _read("dlg_day1_knock")
	await _wait(0.6)
	await _shot("jane_room")
	await _hover("chr_roommate")
	await _shot("jane_hover")
	await _object("character")
	await _greeting("nothing", "Ничего")
	await _object("character")
	await _greeting("again", "Сломанный ПК")
	await _read("dlg_day1_usb")
	await _wait(0.6)
	await _shot("jane_room_after")


## Сразу к вечеру первого дня: ПК показал ошибку, герой идёт спросить.
func _skip_to_visit() -> void:
	_drain()
	Locations.enter("loc_room")
	_drain()
	DialogueManager.request("dlg_day1_pc_error")
	_drain()
	_note("этап %s, %s" % [GameState.get_quest_stage("main_settling"), Clock.format_now()])


## Сразу к утру второго дня.
func _skip_to_day2() -> void:
	DialogueManager.clear()
	GameState.reset()
	GameState.day = 2
	GameState.minute = 8 * 60
	GameState.set_flag("gate.room_settled", true)
	GameState.set_var("pc.os", "normal")
	CharacterNames.reveal("roommate")
	GameState.set_var("hero.name", "Макс")
	Locations.enter("loc_room")
	PcPower.power_on()
	Clock.advance(5)
	Effects.apply({"unlock_quest": "main_second_day"})


## Сразу к ночи пятого дня: заказ 6 сдан, ПК выключен.
func _skip_to_night() -> void:
	DialogueManager.clear()
	GameState.reset()
	GameState.day = 5
	GameState.minute = 22 * 60 + 40
	GameState.set_flag("gate.room_settled", true)
	GameState.set_flag("story.first_job_done")
	GameState.set_var("pc.os", "normal")
	CharacterNames.reveal("roommate")
	GameState.set_var("hero.name", "Макс")
	Locations.enter("loc_room")
	PcPower.shut_down()
	Effects.apply({"unlock_quest": "main_night_talk"})


func _night() -> void:
	# Пролог уходит с экрана затемнением: ждём, пока комната станет видна.
	await _wait(3.0)
	await _shot("night_room")
	await _object("bed")
	await _press("Sleep")
	await _shot("night_sleep_refused")
	await _close_thought()
	PhoneOverlay.close()
	await _door("loc_corridor")
	await _door("loc_kitchen")
	await _read("dlg_day5_night_talk")
	await _wait(0.6)
	await _shot("night_kitchen_after")
	await _door("loc_corridor")
	await _door("loc_room")
	await _read("dlg_day5_night_room")
	await _wait(0.6)
	await _object("bed")
	await _press("Sleep")
	await _wait(1.0)
	await _shot("night_end")
	await _read("dlg_chapter1_end")
	await _wait(3.0)
	await _shot("night_menu")


func _day2() -> void:
	await _read("dlg_day2_mom_call")
	await _door("loc_corridor")
	await _door("loc_kitchen")
	await _shot("kitchen_greet")
	await _object("dialogue")
	await _read("dlg_day2_fridge_shy")
	await _wait(0.6)
	await _door("loc_corridor")
	await _read(DialogueRun.THOUGHT_ID)
	await _wait(0.6)
	await _object("character")
	await _read("dlg_day2_kitchen")
	await _wait(0.6)
	await _shot("kitchen_after")
	await _hover("fridge_breakfast")
	await _shot("kitchen_fridge_hover")
	await _object("dialogue")
	await _read("dlg_day2_fridge")
	await _wait(0.6)
	await _shot("kitchen_fed")
	await _door("loc_corridor")
	await _door("loc_room")
	await _door("loc_room_desk")
	await _object("monitor")
	await _read("dlg_day2_job_search")
	await _read("dlg_day2_jog_idea")
	await _door("loc_room")
	await _door("loc_corridor")
	await _shot("jog_door")
	await _door("loc_park")
	await _hover("path")
	await _shot("park_path")
	await _hover("bench")
	await _shot("park_bench")
	await _object("bench")
	await _shot("park_bench_phone")
	PhoneOverlay.close()
	await _object("dialogue")
	await _shot("park_jog")
	await _read("dlg_park_jog")
	await _read("dlg_day2_jogging")
	await _wait(0.6)
	await _shot("corridor_after")
	await _door("loc_room")
	await _object("bed")
	await _press("Sleep")
	await _slept()
	await _shot("day3")
	_note("итог: закончен %s, день %d, %s, энергия %d" % [GameState.is_quest_completed("main_second_day"),
		GameState.day, Clock.format_now(), int(Needs.energy())])


## Дождаться утра: экран гаснет, бегут часы, картинка проявляется.
func _slept() -> void:
	while ScreenVeil.is_dark() or ScreenVeil.darkness() > 0.0:
		await get_tree().process_frame
	await _wait(0.4)


## Дочитать всё, что идёт, без снимков.
func _drain() -> void:
	while DialogueManager.is_active():
		if DialogueManager.current.has_input():
			DialogueManager.submit("Макс")
		elif DialogueManager.current.has_choices():
			DialogueManager.choose(0)
		else:
			DialogueManager.advance()


## Приветствие по клику: снимок с темами и выбор кнопкой.
func _greeting(file: String, topic: String) -> void:
	DialogueOverlay.set_speed(0.0)
	DialogueOverlay.show_node()
	while not DialogueOverlay.is_settled():
		await _wait(0.05)
	await _wait(0.4)
	await _shot("talk_" + file, DialogueOverlay.shown_text())
	var choices: Array = DialogueManager.current.choices()
	for i: int in choices.size():
		if str((choices[i] as Dictionary)["text"]) == topic:
			if topic != "Ничего":
				_film(file)
			await _press("Choice_%d" % i)
			return
	_note("ОШИБКА: нет темы %s" % topic)


## Стык приветствия и темы покадрово: на нём ничего не должно мелькнуть. Снимки — film_*.png.
func _film(file: String, count: int = 24, step: int = 1) -> void:
	var frames: Array[Image] = []
	for i: int in count:
		for skipped: int in step:
			await RenderingServer.frame_post_draw
		frames.append(get_viewport().get_texture().get_image())
	for i: int in frames.size():
		frames[i].resize(480, 270)
		frames[i].save_png("%sfilm_%s_%02d.png" % [OUT, file, i])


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
		elif shown.has("choices") and not shown.has("topics"):
			DialogueManager.choose(0)
		else:
			# К словам про дверь экран уже чёрный: переход снимаем покадрово.
			if id == "dlg_day5_caught" and at == "l02":
				_film("door", 14, 7)
			await _click(Vector2(640, 250))
		for i: int in 60:
			if not DialogueManager.is_active() or DialogueManager.current.id != id or DialogueManager.current.node_id != at:
				break
			await _wait(0.05)
			if i == 40:
				_note("ОШИБКА: клик не двигает %s/%s" % [id, at])
				DialogueManager.advance()
	# Пока окно уезжает, подложка ловит клики.
	await _wait(0.6)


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
	await _click(_point_of(button))
	await _wait(0.3)


## Навести мышь на объект — видны обводка и подпись.
func _hover(object_id: String) -> void:
	var event := InputEventMouseMotion.new()
	event.position = _point_of(get_tree().current_scene.call("object_button", object_id) as Button)
	event.global_position = event.position
	get_viewport().push_input(event)
	await _wait(0.4)


func _point_of(button: Button) -> Vector2:
	# У объектов по маске середина прямоугольника бывает пустой — ищем точку, которая ловит клик,
	# сначала в нижней половине: наверху лежат значки интерфейса.
	var rect: Rect2 = button.get_global_rect()
	var at: Vector2 = rect.get_center()
	for i: int in 1600:
		if button._has_point(at - rect.position) if button.has_method("_has_point") else true:
			break
		at = rect.position + rect.size * Vector2((i % 40 + 0.5) / 40.0, ((i / 40 + 20) % 40 + 0.5) / 40.0)
	return at


func _door(to: String) -> void:
	await _object("door", to)
	await _wait(0.3)
	_note("дверь %s → %s, этап %s, %s, энергия %.1f" % [to, Locations.current(),
		GameState.get_quest_stage("main_settling"), Clock.format_now(), Needs.energy()])


## Мысль героя в окне диалога — закрыть, чтобы кликать дальше. Нет её — ничего.
func _close_thought() -> void:
	if DialogueManager.is_active():
		DialogueManager.advance()
	await _wait(0.6)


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
