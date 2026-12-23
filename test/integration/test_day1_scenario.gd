extends GutTest
## Пролог и первый день целиком, на настоящих данных: авария → палата → приезд → знакомство →
## комната → ПК с ошибкой → флешка → установка → возврат → сон (docs/story/script/act0-intro.md,
## act1-jane-introduction.md, act1-day1-jane-usb.md). Комната — настоящая сцена, стол — заменён событием.

const FLASH: String = "item_flash_backup"
const QUEST: String = "main_settling"

var room: Node


func before_each() -> void:
	DialogueManager.clear()
	Clock.reset_pauses()
	GameStart.begin()
	Clock.stop()


func after_each() -> void:
	NeedsManager.always_on = false
	Engine.time_scale = 1.0
	DialogueManager.clear()
	GameState.reset()
	Clock.reset_pauses()


func _stage() -> String:
	return GameState.get_quest_stage(QUEST)


func _playing() -> String:
	return DialogueManager.current.id if DialogueManager.is_active() else ""


## Дочитать идущий диалог до конца; следующий, если он начался сам, не трогает.
func _read(id: String) -> void:
	assert_eq(_playing(), id)
	for i: int in 200:
		if _playing() != id:
			return
		if DialogueManager.current.node().has("input"):
			DialogueManager.submit("Макс")
		elif DialogueManager.current.has_choices():
			DialogueManager.choose(0)
		else:
			DialogueManager.advance()
	fail_test("диалог %s не кончается" % id)


func _open_room() -> void:
	room = (load(Screens.ROOM) as PackedScene).instantiate()
	add_child_autofree(room)


## Клик по двери, ведущей в `to`.
func _go(to: String) -> void:
	for object: Dictionary in Locations.objects(Locations.current()):
		if str(object.get("to", "")) == to:
			room.call("click", str(object["id"]))
			return
	fail_test("из %s нет двери в %s" % [Locations.current(), to])


## Клик по соседке и выбор в её разговоре.
func _ask(topic: String) -> void:
	room.call("click", "chr_roommate")
	assert_eq(_playing(), "dlg_talk_roommate")
	_choose(topic)


func _choose(text: String) -> void:
	var texts: Array = DialogueManager.current.choices().map(func(c: Dictionary) -> String: return str(c["text"]))
	assert_true(texts.has(text), "%s среди %s" % [text, texts])
	assert_eq(texts.back(), "Ничего", "последним — всегда «Ничего»")
	DialogueManager.choose(texts.find(text))


func _said() -> String:
	return str(DialogueManager.current.node().get("text", ""))


## Прежний пролог с медсестрой — как его запускает разработчик: консолью на первом экране.
func _old_prologue() -> void:
	DebugCommands.run("dialogue dlg_intro")


func _until_pc_error() -> void:
	_old_prologue()
	_read("dlg_intro")
	_open_room()
	_read("dlg_day1_meet")
	_go("loc_room")
	_read("dlg_day1_room")
	PcPower.power_on()
	EventBus.emergency_console_shown.emit()
	_read("dlg_day1_pc_error")


func test_short_prologue_asks_the_name_at_the_door() -> void:
	_read("dlg_intro_short")
	assert_eq(str(GameState.get_var_or("hero.name", "")), "", "в прологе имя не спрашивают")
	assert_eq(Locations.current(), "loc_corridor_arrival")
	assert_eq([GameState.day, GameState.minute], [1, 16 * 60])
	assert_eq(int(Needs.energy()), 80)
	assert_eq(_playing(), "dlg_day1_meet")
	DialogueManager.advance()
	assert_eq(CharacterNames.display("hero"), "Вы")
	DialogueManager.advance()
	assert_false(DialogueManager.current.has_input(), "на самом вопросе Джейн поля нет")
	DialogueManager.advance()
	assert_true(DialogueManager.current.has_input(), "имя — на ответе героя")
	_read("dlg_day1_meet")
	assert_eq(str(GameState.get_var_or("hero.name", "")), "Макс")
	assert_eq(_stage(), "to_room")


## После знакомства камера не прыгает: герой стоит там же, где говорил, — у входной двери (баг 23.12.2026).
func test_the_corridor_after_the_meeting_keeps_the_camera() -> void:
	_read("dlg_intro_short")
	_open_room()
	var last: String = ""
	while _playing() == "dlg_day1_meet":
		last = DialogueManager.current.background
		if DialogueManager.current.node().has("input"):
			DialogueManager.submit("Макс")
		elif DialogueManager.current.has_choices():
			DialogueManager.choose(0)
		else:
			DialogueManager.advance()
	assert_eq(_stage(), "to_room")
	assert_eq(str(room.call("background_path")), last)
	_go("loc_room")
	assert_eq(_playing(), "dlg_day1_room")
	_read("dlg_day1_room")
	_go("loc_corridor")
	assert_eq(Locations.current(), "loc_corridor", "дальше — обычный кадр коридора")


func test_jane_asks_again_until_the_name_is_right() -> void:
	_read("dlg_intro_short")
	while not DialogueManager.current.has_input():
		DialogueManager.advance()
	assert_eq(DialogueOverlay.input_field().text, "", "первый раз поле пустое")
	assert_ne(DialogueManager.submit("  "), "", "пустое имя не проходит")
	assert_true(DialogueOverlay.input_field().keep_editing_on_text_submit, "после отказа по Enter поле печатает дальше")
	assert_eq(CharacterNames.display("hero"), "Вы")
	DialogueManager.submit("Андрй")
	for wrong: String in ["Андрй", "Андей"]:
		assert_eq(CharacterNames.display("hero"), wrong, "герой уже подписан")
		DialogueManager.advance()
		assert_string_contains(DialogueText.with_names(_said()), wrong)
		DialogueManager.choose(1)
		assert_eq(DialogueOverlay.input_field().text, wrong, "«Нет» — поле с тем, что ввели")
		DialogueManager.submit("Андей" if wrong == "Андрй" else "Андрей")
	DialogueManager.advance()
	assert_eq(DialogueText.with_names(_said()), "А, Андрей. Теперь правильно?")
	DialogueManager.choose(0)
	assert_eq(_said(), "Джейн. Приятно познакомиться.")
	_read("dlg_day1_meet")
	assert_eq(str(GameState.get_var_or("hero.name", "")), "Андрей")
	assert_eq(_stage(), "to_room")


## Первый вход к себе: пустая комната проявляется из темноты, обжитая под ней не видна ни в одном кадре.
func test_first_entry_never_shows_the_settled_room() -> void:
	_read("dlg_intro_short")
	_open_room()
	_read("dlg_day1_meet")
	while DialogueOverlay.is_exiting():
		await get_tree().process_frame
	ScreenVeil.animate = true
	_go("loc_room")
	var picture: TextureRect = DialogueOverlay.find_child("Backdrop", true, false).get_node("Image") as TextureRect
	var leaked: float = 0.0
	var frames: int = 0
	while ScreenVeil.is_dark() or ScreenVeil.darkness() > 0.0 or not DialogueOverlay.is_settled():
		await get_tree().process_frame
		if Locations.current() == "loc_room":
			var covered: float = picture.modulate.a if picture.texture != null else 0.0
			leaked = maxf(leaked, (1.0 - ScreenVeil.darkness()) * (1.0 - covered))
			frames += 1
	ScreenVeil.animate = false
	assert_gt(frames, 3)
	assert_eq(_playing(), "dlg_day1_room")
	assert_almost_eq(leaked, 0.0, 0.001, "доля обжитой комнаты в самом заметном кадре")


func test_prologue_and_first_day() -> void:
	_old_prologue()
	_read("dlg_intro")
	assert_eq(str(GameState.get_var_or("hero.name", "")), "Макс")
	assert_eq(Locations.current(), "loc_corridor_arrival")
	assert_eq([GameState.day, GameState.minute], [1, 16 * 60], "приехал в четыре часа дня")
	_open_room()
	assert_eq(CharacterNames.display("roommate"), "???", "ещё не знакомы")
	DialogueManager.advance()
	DialogueManager.advance()
	DialogueManager.advance()
	assert_false(DialogueManager.current.has_input(), "имя уже ввели медсестре")
	assert_eq(_said(), "Ага. Я {name_hero}.")
	_read("dlg_day1_meet")
	assert_true(CharacterNames.is_known("roommate"))
	assert_eq(_stage(), "to_room")

	_go("loc_room")
	_read("dlg_day1_room")
	assert_eq(GameState.minute, 21 * 60 + 30, "разобрал вещи к позднему вечеру: «надеюсь, она ещё не спит»")
	assert_true(GameState.has_flag("gate.room_settled"))
	assert_false(bool(StoryEngine.attempt("attempt.sleep")["ok"]), "рано спать")
	assert_eq(_stage(), "pc")

	PcPower.power_on()
	EventBus.emergency_console_shown.emit()
	_read("dlg_day1_pc_error")
	assert_eq(_stage(), "ask")

	_go("loc_corridor")
	_go("loc_roommate_room")
	assert_eq(Locations.current(), "loc_corridor", "сначала стук")
	_read("dlg_day1_knock")
	assert_eq(Locations.current(), "loc_roommate_room", "«Входи»")
	assert_false(DialogueManager.is_active(), "разговор начинает игрок")
	_ask("Сломанный ПК")
	_read("dlg_day1_usb")
	assert_true(Inventory.has(FLASH))
	assert_eq(_stage(), "install")

	_go("loc_corridor")
	_go("loc_room")
	Room.insert(Inventory.first_uid(FLASH), Filesystem.for_node(Network.HOME_ID))
	PcPower.reboot()
	_read("dlg_day1_installed")
	assert_eq(Room.os_level(), Terminal.OS_NORMAL)
	assert_eq(_stage(), "eject")
	Room.eject()
	_read("dlg_day1_ejected")
	assert_eq(_stage(), "return_usb")

	_go("loc_corridor")
	_go("loc_roommate_room")
	assert_eq(Locations.current(), "loc_roommate_room", "второй раз без стука")
	_ask("Вернуть флешку")
	_read("dlg_day1_usb_return")
	assert_true(Inventory.has(FLASH), "флешка осталась у героя")
	_go("loc_corridor")
	_go("loc_room")
	_read("dlg_day1_bedtime")
	assert_eq(_stage(), "sleep")
	assert_string_contains(str(StoryEngine.attempt("attempt.open_pc")["text"]), "на сегодня хватит")
	_go("loc_room_desk")
	room.call("click", "monitor")
	assert_string_contains(_said(), "на сегодня хватит")
	_read(DialogueRun.THOUGHT_ID)
	_go("loc_room")
	room.call("click", "bed")
	assert_false(PhoneOverlay.is_open(), "первая ночь — без будильника")
	assert_true(GameState.is_quest_completed(QUEST))
	assert_eq(GameState.day, 2)
	assert_eq(GameState.minute, 8 * 60)
	assert_eq(_playing(), "dlg_day2_mom_call", "утром звонит мама")
	assert_false(GameState.has_flag(Gates.SLEEP_NOW), "дальше кровать снова с будильником")
	assert_true(bool(StoryEngine.attempt("attempt.open_pc")["ok"]), "утром стол открыт")


func test_nurse_is_heard_but_not_shown() -> void:
	_old_prologue()
	var heard: int = 0
	for i: int in 200:
		if _playing() != "dlg_intro":
			break
		if str(DialogueManager.current.node().get("speaker", "")) == "nurse":
			heard += 1
			assert_eq(DialogueManager.current.stage, "", "спрайта медсестры пока нет")
			assert_false(bool(DialogueOverlay.portrait_shown()), "и плашки вместо него тоже")
		if DialogueManager.current.node().has("input"):
			DialogueManager.submit("Макс")
		else:
			DialogueManager.advance()
	assert_gt(heard, 5)


func test_voice_from_behind_the_door_has_no_sprite() -> void:
	_until_pc_error()
	_go("loc_corridor")
	_go("loc_roommate_room")
	DialogueManager.advance()
	assert_eq(str(DialogueManager.current.node().get("speaker", "")), "roommate")
	assert_eq(DialogueManager.current.stage, "")


## Пока ПК не показал ошибку, повода нет: дверь соседки не пускает (разработчик, 23.12.2026).
func test_no_visit_without_a_reason() -> void:
	_read("dlg_intro_short")
	_open_room()
	_read("dlg_day1_meet")
	_go("loc_room")
	_read("dlg_day1_room")
	_go("loc_corridor")
	for i: int in 2:
		_go("loc_roommate_room")
		assert_eq(Locations.current(), "loc_corridor", "без повода не заходит")
		DialogueManager.drop()
	assert_string_contains(str(StoryEngine.attempt("attempt.enter_location", {"location": "loc_roommate_room"})["text"]), "без повода")
	_go("loc_room")
	PcPower.power_on()
	EventBus.emergency_console_shown.emit()
	_read("dlg_day1_pc_error")
	_go("loc_corridor")
	_go("loc_roommate_room")
	assert_eq(_playing(), "dlg_day1_knock", "повод есть — стучит")
	assert_eq(Locations.current(), "loc_corridor", "входит только после ответа")
	_read("dlg_day1_knock")
	assert_eq(Locations.current(), "loc_roommate_room")


func test_window_stays_when_one_dialogue_starts_the_next() -> void:
	_until_pc_error()
	_go("loc_corridor")
	_go("loc_roommate_room")
	_read("dlg_day1_knock")
	_ask("Сломанный ПК")
	assert_eq(_playing(), "dlg_day1_usb")
	assert_true(DialogueOverlay.box.visible, "новый разговор виден")


func test_nothing_leaves_the_hero_in_the_room() -> void:
	_until_pc_error()
	_go("loc_corridor")
	_go("loc_roommate_room")
	_read("dlg_day1_knock")
	room.call("click", "chr_roommate")
	assert_eq(_said(), "Да? Что-то хотел?")
	_choose("Ничего")
	assert_false(DialogueManager.is_active())
	assert_eq(Locations.current(), "loc_roommate_room")
	assert_eq(_stage(), "ask", "тема никуда не делась")
	room.call("click", "chr_roommate")
	assert_eq(_said(), "Что-то ещё?", "второй раз подряд — короче")
	_choose("Ничего")
	_go("loc_corridor")
	_go("loc_roommate_room")
	assert_eq(Locations.current(), "loc_roommate_room", "второй раз без стука")
	room.call("click", "chr_roommate")
	assert_eq(_said(), "Да? Что-то хотел?", "вышел и вернулся")
	_choose("Сломанный ПК")
	_read("dlg_day1_usb")
	room.call("click", "chr_roommate")
	assert_eq(DialogueManager.current.choices().size(), 1, "тема закрыта — только «Ничего»")
	_choose("Ничего")


func test_roommate_is_drawn_in_her_room() -> void:
	_until_pc_error()
	_go("loc_corridor")
	_go("loc_roommate_room")
	_read("dlg_day1_knock")
	assert_string_ends_with(str(room.call("background_path")), "bg_roommate_room_evening_bed.png")
	room.call("click", "chr_roommate")
	assert_string_ends_with(str(room.call("background_path")), "bg_roommate_room_evening.png", "в разговоре она спрайтом, в кадре её нет")
	_choose("Сломанный ПК")
	assert_string_ends_with(str(room.call("background_path")), "bg_roommate_room_evening.png", "и на реплике героя")
	_read("dlg_day1_usb")
	assert_string_ends_with(str(room.call("background_path")), "bg_roommate_room_evening_bed.png", "договорили — снова на кровати")
	Clock.advance(60)
	assert_string_ends_with(str(room.call("background_path")), "bg_roommate_room_evening_bed.png", "в 22:30 она ещё с книгой")
	var button: MaskButton = room.call("object_button", "chr_roommate") as MaskButton
	assert_not_null(button, "клик — по силуэту")
	assert_lt(button.used_rect().size.x, 400, "уголки — вокруг неё, шум маски не в счёт")


func test_flash_left_in_the_pc_keeps_the_stage() -> void:
	_until_pc_error()
	_go("loc_corridor")
	_go("loc_roommate_room")
	_read("dlg_day1_knock")
	_ask("Сломанный ПК")
	_read("dlg_day1_usb")
	Room.insert(Inventory.first_uid(FLASH), Filesystem.for_node(Network.HOME_ID))
	assert_eq(_stage(), "install", "вставил — ещё не установил")
	PcPower.reboot()
	_read("dlg_day1_installed")
	Clock.advance(10)
	assert_eq(_stage(), "eject")
	assert_true(Conditions.check_all([{"item_in": ["pc_usb", FLASH]}]))


func test_sleep_button_says_why_not() -> void:
	_until_pc_error()
	assert_false(DialogueManager.is_active())
	var app := AlarmApp.new()
	add_child_autofree(app)
	app.set_modes(PackedStringArray([Rest.MODE_SLEEP]))
	var before: int = Clock.total_minutes()
	(app.get_node("Sleep") as Button).pressed.emit()
	assert_eq(Clock.total_minutes(), before, "не лёг")
	assert_true(bool(DialogueManager.current.node().get("thought", false)), "герой думает в окне диалога")
	assert_string_contains(_said(), "Рано")


## Шаги вечера первого дня, от разобранных вещей до «Лечь спать»: этап → что делает игрок.
func _evening_step() -> void:
	match _stage():
		"pc":
			if not PcPower.is_on():
				PcPower.power_on()
			EventBus.emergency_console_shown.emit()
			_read("dlg_day1_pc_error")
		"ask":
			_go("loc_corridor")
			_go("loc_roommate_room")
			if _playing() == "dlg_day1_knock":
				_read("dlg_day1_knock")
			_ask("Сломанный ПК")
			_read("dlg_day1_usb")
			_go("loc_corridor")
			_go("loc_room")
		"install":
			Room.insert(Inventory.first_uid(FLASH), Filesystem.for_node(Network.HOME_ID))
			PcPower.reboot()
			_read("dlg_day1_installed")
		"eject":
			Room.eject()
			_read("dlg_day1_ejected")
		"return_usb":
			_go("loc_corridor")
			_go("loc_roommate_room")
			_ask("Вернуть флешку")
			_read("dlg_day1_usb_return")
		"go_back":
			_go("loc_corridor")
			_go("loc_room")
			_read("dlg_day1_bedtime")


func _unpacked() -> void:
	NeedsManager.always_on = true
	_read("dlg_intro_short")
	_open_room()
	_read("dlg_day1_meet")
	_go("loc_room")
	_read("dlg_day1_room")


## Вещи разобраны — сил почти нет, но на весь вечер хватает с запасом (разработчик, 23.12.2026).
func test_tired_after_unpacking_but_the_evening_fits() -> void:
	_unpacked()
	assert_almost_eq(Needs.energy(), 8.0, 0.01)
	var from: int = Clock.total_minutes()
	while _stage() != "sleep":
		_evening_step()
	var spent: int = Clock.total_minutes() - from
	gut.p("вечер без ходьбы: %d мин, осталось энергии %.1f, часов %.1f" % [spent, Needs.energy(), Needs.hours_left()])
	assert_gt(Needs.hours_left(), 3.0, "на лишнюю ходьбу — не меньше трёх игровых часов")
	Rest.sleep_until(8 * 60)
	assert_true(GameState.is_quest_completed(QUEST))
	assert_gt(Needs.energy(), 80.0, "к утру силы вернулись (сколько именно — решает день 2)")


## Доходил до нуля на любом шаге — просыпается у себя и доигрывает вечер, тупика нет.
func test_passing_out_that_evening_is_not_a_dead_end(at: String = use_parameters(["pc", "ask", "install", "eject", "return_usb", "go_back", "sleep"])) -> void:
	_unpacked()
	while _stage() != at:
		_evening_step()
	# Занавес вырубания идёт в реальном времени — прокручиваем быстрее.
	Engine.time_scale = 20.0
	Clock.advance(5 * 60)
	await wait_process_frames(3)
	if NeedsManager.is_pass_out_pending():
		await wait_for_signal(EventBus.woke_after_pass_out, 15.0)
	await wait_process_frames(3)
	assert_ne(_playing(), DialogueRun.THOUGHT_ID, "«скоро пора отдыхать» после сна не висит")
	assert_gt(Needs.energy(), 80.0, "выспался")
	assert_eq(Locations.current(), "loc_room", "проснулся у себя")
	if _playing() == "dlg_day1_bedtime":
		_read("dlg_day1_bedtime")
	for i: int in 10:
		if _stage() == "sleep" or GameState.is_quest_completed(QUEST):
			break
		_evening_step()
	if not GameState.is_quest_completed(QUEST):
		assert_eq(_stage(), "sleep")
		Rest.sleep_until(8 * 60)
	assert_true(GameState.is_quest_completed(QUEST), "после «%s» день закончен" % at)
	assert_false(GameState.has_flag(Gates.SLEEP_NOW), "ворота первой ночи закрылись и так")
