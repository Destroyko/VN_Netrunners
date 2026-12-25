extends GutTest
## Сохранение посреди диалога (docs/tech/dialogue-format.md, «Сохранение посреди диалога»).

const DIR: String = "user://test_saves_dialogue"
var ended: Array = []


func before_each() -> void:
	SaveSystem.dir = DIR
	GameState.reset()
	DialogueManager.clear()
	Clock.reset_pauses()
	ended.clear()
	EventBus.dialogue_ended.connect(_on_ended)


func after_each() -> void:
	EventBus.dialogue_ended.disconnect(_on_ended)
	DialogueManager.clear()
	(DialogueOverlay.pause_menu() as PauseMenu).close()
	for slot: String in ["manual", "auto"]:
		SaveSystem.delete(slot)
	SaveSystem.dir = SaveSystem.DEFAULT_DIR


func _on_ended(id: String) -> void:
	ended.append(id)


func test_save_and_load_returns_to_the_same_node() -> void:
	DialogueManager.request("dlg_test")
	DialogueManager.advance()
	var at: String = DialogueManager.current.node_id
	var look: Dictionary = DialogueManager.current.look()
	var journal_size: int = DialogueRun.journal().size()
	assert_eq(SaveSystem.save(SaveSystem.SLOT_MANUAL), "")
	DialogueManager.choose(0)
	assert_ne(DialogueManager.current.node_id if DialogueManager.current != null else "", at)
	ended.clear()
	assert_eq(SaveSystem.load_slot(SaveSystem.SLOT_MANUAL), "")
	assert_not_null(DialogueManager.current, "разговор открыт снова")
	assert_eq(DialogueManager.current.id, "dlg_test")
	assert_eq(DialogueManager.current.node_id, at)
	assert_eq(DialogueManager.current.look(), look)
	assert_eq(DialogueRun.journal().size(), journal_size, "реплика узла не записана второй раз")
	assert_true(Clock.is_paused_by(DialogueManager.PAUSE_REASON), "время стоит")
	assert_eq(ended, [], "загрузка не засчитывает конец разговора")
	assert_true(DialogueOverlay.box.visible, "окно показано")


## Под картинкой разговора — меню или комната: загрузка не должна показать их на миг.
func test_loaded_dialogue_opens_on_its_own_picture_at_once() -> void:
	DialogueManager.request("dlg_day1_room")
	SaveSystem.save(SaveSystem.SLOT_MANUAL)
	DialogueManager.drop()
	SaveSystem.load_slot(SaveSystem.SLOT_MANUAL)
	assert_eq(DialogueOverlay.backdrop_path(), DialogueManager.current.background)
	assert_true(DialogueOverlay.is_settled(), "картинка стоит сразу, без проявления")


func test_node_effects_do_not_apply_twice() -> void:
	DialogueManager.request("dlg_test_stranger")
	DialogueManager.advance()
	DialogueManager.advance()  # узел знакомства: reveal_name
	assert_true(CharacterNames.is_known("test_stranger"))
	SaveSystem.save(SaveSystem.SLOT_MANUAL)
	GameState.set_var(CharacterNames.VAR_PREFIX + "test_stranger", false)
	SaveSystem.load_slot(SaveSystem.SLOT_MANUAL)
	assert_eq(DialogueManager.current.node_id, "intro")
	# В сейве имя уже известно — оно оттуда, а не от повторного эффекта.
	assert_true(CharacterNames.is_known("test_stranger"))
	var saved: Dictionary = SaveSystem.read(SaveSystem.SLOT_MANUAL)["data"]
	assert_true(bool((saved["state"]["vars"] as Dictionary).get(CharacterNames.VAR_PREFIX + "test_stranger", false)))


func test_save_without_dialogue_loads_without_dialogue() -> void:
	SaveSystem.save(SaveSystem.SLOT_MANUAL)
	DialogueManager.request("dlg_test")
	SaveSystem.load_slot(SaveSystem.SLOT_MANUAL)
	assert_null(DialogueManager.current, "в сейве разговора не было")
	assert_eq(ended, [], "прежний разговор закрыт молча")
	assert_false(DialogueOverlay.box.visible)


func test_missing_node_does_not_open_dialogue() -> void:
	DialogueManager.request("dlg_test")
	SaveSystem.save(SaveSystem.SLOT_MANUAL)
	var got: Dictionary = SaveSystem.read(SaveSystem.SLOT_MANUAL)
	DialogueManager.clear()
	var state: Dictionary = got["data"]["state"]
	(state["vars"] as Dictionary)[DialogueManager.VAR_SAVED] = {"id": "dlg_test", "node": "no_such_node"}
	GameState.from_dict(state)
	DialogueManager.restore_saved()
	assert_null(DialogueManager.current)
	assert_eq(GameState.get_var_or(DialogueManager.VAR_SAVED, {}), {}, "снимок стёрт")


func test_finished_dialogue_leaves_no_snapshot() -> void:
	DialogueManager.request("dlg_test_stranger")
	for i: int in 4:
		DialogueManager.advance()
	assert_null(DialogueManager.current)
	assert_eq(GameState.get_var_or(DialogueManager.VAR_SAVED, {}), {})


func test_escape_opens_menu_over_dialogue_and_closes_it() -> void:
	DialogueManager.request("dlg_test")
	var menu: PauseMenu = DialogueOverlay.pause_menu()
	_press_escape()
	assert_true(menu.visible, "Esc в разговоре — меню поверх окна")
	assert_not_null(DialogueManager.current, "разговор не сброшен")
	_press_escape()
	assert_false(menu.visible, "второй Esc закрывает меню")


func test_settings_open_from_pause_and_apply_at_once() -> void:
	# Настройки пишутся в настоящий файл — вернём его как был.
	var kept: PackedByteArray = FileAccess.get_file_as_bytes(AppSettings.PATH)
	DialogueManager.request("dlg_test")
	var menu: PauseMenu = DialogueOverlay.pause_menu()
	var scene: Node = get_tree().current_scene
	menu.open()
	(menu.find_child("Settings", true, false) as Button).pressed.emit()
	var screen: Control = menu.get_node("SettingsScreen") as Control
	var toggle: CheckButton = screen.get_node("Rows/TextSound") as CheckButton
	var was: bool = DialogueOverlay.typing_sound().enabled
	toggle.button_pressed = not was
	assert_eq(DialogueOverlay.typing_sound().enabled, not was, "стук переключился посреди разговора")
	(screen.get_node("Rows/Back") as Button).pressed.emit()
	assert_true(menu.visible, "«Назад» — в паузу")
	assert_true((menu.find_child("Rows", true, false) as Control).visible)
	assert_true(Clock.is_paused_by(PauseMenu.PAUSE_REASON))
	assert_eq(get_tree().current_scene, scene, "сцена на месте")
	assert_not_null(DialogueManager.current, "разговор на месте")
	menu.open_settings()
	_press_escape()
	assert_true(menu.visible, "Esc из настроек — в паузу")
	_press_escape()
	assert_false(menu.visible, "второй Esc — в игру")

	if kept.is_empty():
		DirAccess.remove_absolute(AppSettings.PATH)
	else:
		FileAccess.open(AppSettings.PATH, FileAccess.WRITE).store_buffer(kept)
	EventBus.settings_changed.emit()


func test_menu_load_button_disabled_without_saves() -> void:
	DialogueManager.request("dlg_test")
	var menu: PauseMenu = DialogueOverlay.pause_menu()
	menu.open()
	assert_true((menu.find_child("Load", true, false) as Button).disabled)


func _press_escape() -> void:
	for pressed: bool in [true, false]:
		var key := InputEventAction.new()
		key.action = "ui_cancel"
		key.pressed = pressed
		Input.parse_input_event(key)
	Input.flush_buffered_events()


## Мысль героя в данных не лежит: её текст едет в сейве, вместе с ждущими очереди.
func test_hero_thought_survives_save_and_queue() -> void:
	DialogueManager.think("Первая.")
	DialogueManager.think("Первая.")
	DialogueManager.think("Вторая.")
	DialogueManager.think("Вторая.")
	assert_true(Clock.is_paused_by(DialogueManager.PAUSE_REASON), "как в диалоге: время стоит")
	assert_eq(SaveSystem.save(SaveSystem.SLOT_MANUAL), "")
	DialogueManager.drop()
	assert_eq(SaveSystem.load_slot(SaveSystem.SLOT_MANUAL), "")
	var node: Dictionary = DialogueManager.current.node()
	assert_eq(str(node["text"]), "Первая.")
	assert_true(bool(node["thought"]), "вид — мысль")
	DialogueManager.advance()
	assert_eq(str(DialogueManager.current.node()["text"]), "Вторая.")
	DialogueManager.advance()
	assert_false(DialogueManager.is_active(), "повторы не копятся")
	assert_eq(DialogueRun.journal().size(), 2)
