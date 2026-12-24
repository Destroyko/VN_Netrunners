extends GutTest
## Окно диалогов поверх сцены: набор текста, клик во время набора — строка целиком, выборы
## кнопками, журнал по H (docs/tech/dialogue-format.md).

var overlay: CanvasLayer


func before_each() -> void:
	GameState.reset()
	DialogueManager.clear()
	Clock.reset_pauses()
	overlay = get_tree().root.get_node("DialogueOverlay") as CanvasLayer


func after_each() -> void:
	DialogueManager.clear()
	overlay.call("set_speed", AppSettings.DEFAULT_TEXT_SPEED)
	if bool(overlay.call("journal_visible")):
		overlay.call("toggle_journal")


func test_text_types_and_click_shows_whole_line() -> void:
	CharacterNames.reveal("roommate")
	DialogueManager.request("dlg_test")
	overlay.call("set_speed", 10.0)
	overlay.call("show_node")
	assert_true(overlay.box.visible, "окно показано")
	assert_string_contains(str(overlay.call("speaker_text")), str(DataLoader.names()["name_roommate"]))
	assert_true(bool(overlay.call("is_typing")), "текст набирается постепенно")
	overlay.call("proceed")
	assert_false(bool(overlay.call("is_typing")), "клик во время набора — вся строка сразу")
	assert_eq(DialogueManager.current.node_id, "hello", "и не перескочил на следующую реплику")
	overlay.call("proceed")
	assert_eq(DialogueManager.current.node_id, "ask", "второй клик — дальше")


func test_instant_speed_shows_whole_line() -> void:
	DialogueManager.request("dlg_test")
	overlay.call("set_speed", 0.0)
	overlay.call("show_node")
	assert_false(bool(overlay.call("is_typing")))
	assert_string_contains(str(overlay.call("shown_text")), "новый жилец")


func test_choices_are_buttons() -> void:
	DialogueManager.request("dlg_test")
	overlay.call("set_speed", 0.0)
	DialogueManager.advance()
	var choice: Button = overlay.find_child("Choice_0", true, false) as Button
	assert_not_null(choice)
	assert_string_contains(str(overlay.call("shown_text")), "passhound", "термин в тексте")
	choice.emit_signal("pressed")
	assert_eq(DialogueManager.current.node_id, "more")


func test_box_hides_when_dialogue_ends() -> void:
	DialogueManager.request("dlg_test")
	DialogueManager.clear()
	await _settle()
	assert_false(overlay.box.visible)


func test_journal_lists_lines() -> void:
	DialogueManager.request("dlg_test")
	DialogueManager.advance()
	DialogueManager.choose(1)
	overlay.call("toggle_journal")
	assert_true(bool(overlay.call("journal_visible")))
	var text: String = str(overlay.call("journal_text"))
	assert_string_contains(text, "новый жилец")
	assert_string_contains(text, "→ Не сейчас.", "выбор игрока отмечен стрелкой")


## Настоящий клик мышью в точку экрана.
func _click(at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		get_viewport().push_input(event)


func test_mouse_click_on_text_goes_to_next_line() -> void:
	DialogueManager.request("dlg_test")
	overlay.call("set_speed", 0.0)
	overlay.call("show_node")
	await wait_process_frames(2)
	var text: Control = overlay.find_child("Text", true, false) as Control
	_click(text.get_global_rect().get_center())
	await wait_process_frames(1)
	assert_eq(DialogueManager.current.node_id, "ask", "клик мышью по тексту реплики — следующая реплика")


## Клик вне панели ловит прозрачная подложка на весь экран. Точкой экрана в тестах это не
## проверить — там поверх рисуется окно GUT, — поэтому событие отдаём подложке напрямую.
func test_click_outside_box_also_goes_on() -> void:
	DialogueManager.request("dlg_test")
	overlay.call("set_speed", 0.0)
	overlay.call("show_node")
	var catcher: Control = overlay.find_child("ClickCatcher", true, false) as Control
	assert_true(catcher.visible, "пока идёт диалог, подложка на месте")
	assert_eq(catcher.mouse_filter, Control.MOUSE_FILTER_STOP, "сцена под диалогом не кликается")
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	catcher.gui_input.emit(event)
	assert_eq(DialogueManager.current.node_id, "ask", "клик в любом месте экрана — дальше")


func test_first_click_completes_line_second_goes_on() -> void:
	DialogueManager.request("dlg_test")
	overlay.call("set_speed", 5.0)
	overlay.call("show_node")
	await wait_process_frames(2)
	var text: Control = overlay.find_child("Text", true, false) as Control
	assert_true(bool(overlay.call("is_typing")))
	_click(text.get_global_rect().get_center())
	await wait_process_frames(1)
	assert_false(bool(overlay.call("is_typing")), "первый клик — строка целиком")
	assert_eq(DialogueManager.current.node_id, "hello")
	_click(text.get_global_rect().get_center())
	await wait_process_frames(1)
	assert_eq(DialogueManager.current.node_id, "ask", "второй клик — следующая реплика")


func _settle() -> void:
	while not bool(overlay.call("is_settled")):
		await get_tree().process_frame


func test_novel_nodes_in_the_window() -> void:
	DialogueManager.request("dlg_test_novel")
	overlay.call("set_speed", 0.0)
	overlay.call("show_node")
	assert_true(bool(overlay.call("backdrop_visible")), "фон палаты поверх сцены")
	overlay.call("proceed")
	var field: LineEdit = overlay.call("input_field") as LineEdit
	assert_not_null(field, "поле ввода на месте выборов")
	field.text = "Ли"
	field.text_changed.emit(field.text)
	overlay.call("submit_input")
	assert_eq(DialogueManager.current.node_id, "greet")
	assert_string_contains(str(overlay.call("shown_text")), "Ли")
	overlay.call("proceed")
	assert_eq(str(overlay.call("fade_text")), "спустя какое-то время", "подпись на чёрном")
	assert_false(overlay.box.visible, "окно реплики спрятано на затемнении")
	overlay.call("proceed")
	assert_eq(DialogueManager.current.node_id, "later", "экран ещё темнеет — клик не листает")
	await _settle()
	overlay.call("proceed")
	await _settle()
	assert_false(bool(overlay.call("backdrop_visible")), "после пустого image — снова сцена")
	assert_eq(str(overlay.call("fade_text")), "")


func test_call_shows_phone_instead_of_portrait() -> void:
	DialogueManager.request("dlg_test_call")
	overlay.call("set_speed", 0.0)
	overlay.call("show_node")
	assert_true(bool(overlay.call("is_ringing")), "сначала звонит")
	assert_false(overlay.box.visible, "пока звонит, реплики нет")
	overlay.call("proceed")
	assert_false(bool(overlay.call("is_ringing")), "клик — ответил")
	assert_true(overlay.box.visible)
	assert_true(bool(overlay.call("phone_visible")), "телефон у уха")
	assert_false(bool(overlay.call("portrait_shown")), "собеседника не видно")
	DialogueManager.clear()
	await _settle()
	assert_false(bool(overlay.call("phone_visible")), "диалог кончился — телефон убран")


## Пара «говорит» подставляется руками: файлов `_talk` в игре ещё нет. Рот открыт, пока печатается её
## реплика; клик «вся строка» и конец набора закрывают; на реплике героя — обычный кадр.
func test_mouth_opens_only_while_her_line_types() -> void:
	DialogueManager.request("dlg_test")
	overlay.call("set_speed", 10.0)
	overlay.call("show_node")
	var rest: Texture2D = overlay.get("_rest_texture") as Texture2D
	assert_not_null(rest, "у Джейн есть спрайт")
	var talk := ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
	overlay.set("_talk_texture", talk)
	overlay.call("_update_mouth")
	assert_true(bool(overlay.call("mouth_open")), "её реплика печатается — рот открыт")
	overlay.call("proceed")
	assert_false(bool(overlay.call("mouth_open")), "клик — вся строка, рот закрыт")
	overlay.call("proceed")
	overlay.set("_talk_texture", talk)
	overlay.call("_update_mouth")
	assert_true(bool(overlay.call("mouth_open")), "следующая её реплика — снова открыт")
	overlay.call("_process", 100.0)
	assert_false(bool(overlay.call("mouth_open")), "набор кончился — закрыт")
	DialogueManager.choose(1)
	overlay.set("_talk_texture", talk)
	overlay.call("_update_mouth")
	assert_eq(str(DialogueManager.current.node().get("speaker", "")), "hero")
	assert_false(bool(overlay.call("mouth_open")), "говорит герой — Джейн молчит")


## История открыта: клик мимо неё только закрывает её, листает следующий (баг, разработчик 22.12.2026).
func test_click_outside_journal_closes_it_and_keeps_line() -> void:
	DialogueManager.request("dlg_test")
	overlay.call("set_speed", 0.0)
	overlay.call("show_node")
	await _settle()
	overlay.call("toggle_journal")
	await get_tree().process_frame
	# Как и подложке диалога, событие отдаём напрямую: на этой точке экрана в тестах лежит окно GUT.
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	(overlay.find_child("JournalShade", true, false) as Control).gui_input.emit(event)
	assert_false(bool(overlay.call("journal_visible")), "первый клик закрыл историю")
	assert_eq(DialogueManager.current.node_id, "hello", "и не перелистнул реплику")
	(overlay.find_child("ClickCatcher", true, false) as Control).gui_input.emit(event)
	assert_eq(DialogueManager.current.node_id, "ask", "второй клик — дальше")


## Клик, дошедший до панели реплики в обход подложки, тоже только закрывает историю.
func test_click_on_box_under_journal_only_closes_it() -> void:
	DialogueManager.request("dlg_test")
	overlay.call("set_speed", 0.0)
	overlay.call("show_node")
	await _settle()
	overlay.call("toggle_journal")
	await get_tree().process_frame
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	overlay.box.gui_input.emit(event)
	assert_false(bool(overlay.call("journal_visible")))
	assert_eq(DialogueManager.current.node_id, "hello")


func test_click_inside_journal_keeps_it_open() -> void:
	DialogueManager.request("dlg_test")
	await _settle()
	overlay.call("toggle_journal")
	await wait_process_frames(2)
	_click((overlay.find_child("Journal", true, false) as Control).get_global_rect().get_center())
	assert_true(bool(overlay.call("journal_visible")))
	assert_eq(DialogueManager.current.node_id, "hello")


## Пробел, Enter и Esc при открытой истории закрывают её: реплика та же, меню игры не открылось.
func test_keys_only_close_journal() -> void:
	DialogueManager.request("dlg_test")
	overlay.call("set_speed", 0.0)
	overlay.call("show_node")
	await _settle()
	for action: String in ["ui_accept", "ui_cancel"]:
		overlay.call("toggle_journal")
		var event := InputEventAction.new()
		event.action = action
		event.pressed = true
		get_viewport().push_input(event)
		assert_false(bool(overlay.call("journal_visible")), action)
		assert_eq(DialogueManager.current.node_id, "hello", action)
	assert_false((overlay.call("pause_menu") as PauseMenu).visible, "Esc закрыл историю, меню не открылось")
