extends GutTest
## Выход из паузы в главное меню сохраняет игру в своё место; нельзя или не вышло — сначала вопрос.
## Значок сохранения справа внизу.

const DIR: String = "user://test_saves_exit"

var menu: PauseMenu
var left: Array = []


func before_each() -> void:
	SaveSystem.dir = DIR
	GameState.reset()
	DialogueManager.clear()
	Clock.reset_pauses()
	Clock.start()
	left.clear()
	SaveMark._hide()
	menu = PauseMenu.new()
	menu.main_menu_requested.connect(func() -> void: left.append(true))
	add_child_autofree(menu)


func after_each() -> void:
	Clock.reset_pauses()
	Clock.stop()
	DialogueManager.clear()
	SaveSystem.dir = DIR
	for save: Dictionary in SaveSystem.list():
		SaveSystem.delete(str(save["slot"]))
	SaveSystem.dir = SaveSystem.DEFAULT_DIR
	GameState.reset()
	SaveMark._hide()


func _press(button_name: String) -> void:
	(menu.find_child(button_name, true, false) as Button).pressed.emit()


func test_exit_saves_to_its_own_place() -> void:
	GameState.money = 11
	SaveSystem.save_day()
	GameState.money = 22
	SaveSystem.save(SaveSystem.SLOT_MANUAL)
	GameState.money = 33
	menu.open()
	_press("MainMenu")
	assert_eq(left.size(), 1)
	assert_true(SaveMark.is_shown())
	assert_eq(SaveMark.caption(), "", "при выходе - один значок")
	for entry: Array in [[SaveSystem.slot_of_day(GameState.day), 11], [SaveSystem.SLOT_MANUAL, 22], [SaveSystem.SLOT_EXIT, 33]]:
		assert_eq(SaveSystem.load_slot(str(entry[0])), "")
		assert_eq(GameState.money, int(entry[1]), str(entry[0]))


func test_exit_in_a_talk_returns_to_the_same_line() -> void:
	DialogueManager.request("dlg_test")
	DialogueManager.advance()
	var at: String = DialogueManager.current.node_id
	menu.open()
	_press("MainMenu")
	DialogueManager.drop()
	assert_eq(SaveSystem.load_slot(SaveSystem.SLOT_EXIT), "")
	assert_not_null(DialogueManager.current)
	assert_eq(DialogueManager.current.node_id, at)


func test_exit_asks_when_saving_is_blocked() -> void:
	Clock.fast_forward(30, true)
	menu.open()
	_press("MainMenu")
	assert_eq(left.size(), 0, "сначала вопрос")
	assert_string_contains(menu.notice_text(), "Выйти без сохранения?")
	_press("No")
	await wait_seconds(MenuNotice.FADE_SECONDS + 0.2)
	assert_eq(menu.notice_text(), "")
	assert_true(menu.visible)
	assert_eq(left.size(), 0, "остался")
	_press("MainMenu")
	menu.back()
	assert_true(menu.visible, "Esc закрыл вопрос, а не меню")
	await wait_seconds(MenuNotice.FADE_SECONDS + 0.2)
	_press("MainMenu")
	_press("Yes")
	assert_eq(left.size(), 1)
	assert_false(SaveSystem.exists(SaveSystem.SLOT_EXIT))


## Запись не удалась (на месте временного файла — папка): ошибка видна, молча не выходим.
func test_failed_save_is_shown() -> void:
	var blocked: Array = [SaveSystem.SLOT_MANUAL, SaveSystem.SLOT_EXIT].map(func(s: String) -> String: return SaveSystem.path_of(s) + ".tmp")
	for path: String in blocked:
		DirAccess.make_dir_recursive_absolute(path)
	menu.open()
	_press("Save")
	menu.saves_screen().cell(SaveSystem.SLOT_MANUAL).pressed.emit()
	assert_string_contains(menu.saves_screen().question_text(), "Ошибка сохранения")
	assert_false(SaveMark.is_shown())
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	(menu.find_child("Notice", true, false) as MenuNotice)._gui_input(click)
	await wait_seconds(MenuNotice.FADE_SECONDS + 0.2)
	assert_eq(menu.saves_screen().question_text(), "", "закрыли кликом")
	menu.back()
	_press("MainMenu")
	assert_eq(left.size(), 0)
	assert_string_contains(menu.notice_text(), "Ошибка сохранения")
	for path: String in blocked:
		DirAccess.remove_absolute(path)


## Меню выезжает: пункты нажимаются сразу, повторный Esc на ходу закрывает, закрытое ничего не ловит.
func test_menu_slides_without_losing_input() -> void:
	PauseMenu.animate = true
	menu.open()
	assert_true(menu.is_open())
	assert_lt(menu._shown, 1.0, "ещё едет")
	menu.toggle()
	assert_false(menu.is_open())
	assert_false(Clock.is_paused(), "игра идёт сразу")
	assert_null(get_viewport().gui_get_focus_owner())
	menu.toggle()
	assert_true(menu.is_open(), "открыли, пока уезжало")
	_press("Continue")
	assert_false(menu.is_open(), "пункт нажался на ходу")
	await wait_seconds(0.5)
	assert_false(menu.visible)
	PauseMenu.animate = false


func test_mark_goes_away() -> void:
	SaveSystem.save_day()
	assert_true(SaveMark.is_shown())
	assert_eq(SaveMark.caption(), "", "утром - один значок")
	for i: int in 60:
		SaveMark._process(1.0)
	assert_false(SaveMark.is_shown())
