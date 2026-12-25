extends GutTest
## Окно сохранений: ручные ячейки и автосохранения, вопрос о перезаписи, прежние сейвы без картинки, картинка к сейву.

const DIR: String = "user://test_saves_screen"

var screen: SavesScreen


func before_each() -> void:
	SaveSystem.dir = DIR
	_clean()
	GameState.reset()
	DialogueManager.clear()
	Clock.reset_pauses()
	SaveMark._hide()


func after_each() -> void:
	SavePictures.enabled = false
	DialogueManager.clear()
	_clean()
	SaveSystem.dir = SaveSystem.DEFAULT_DIR
	GameState.reset()
	SaveMark._hide()


func _clean() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file: String in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))


func _open(saving: bool) -> void:
	screen = (load(Screens.SAVES) as PackedScene).instantiate() as SavesScreen
	screen.in_game = true
	screen.saving = saving
	add_child_autofree(screen)


func _press(button_name: String) -> void:
	(screen.find_child(button_name, true, false) as Button).pressed.emit()


func _words(slot: String) -> String:
	var cell: SaveCell = screen.cell(slot)
	if not cell.text.is_empty():
		return cell.text
	return "%s, %s" % [(cell.get_node("When") as Label).text, (cell.get_node("Place") as Label).text]


func _raw(slot: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	var file := FileAccess.open(SaveSystem.path_of(slot), FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_empty_cell_saves_at_once() -> void:
	Clock.set_time(4, 18 * 60 + 20)
	Locations.enter("loc_living")
	_open(true)
	assert_eq(screen.find_children("Save_*", "SaveCell", true, false).size(), SaveSystem.MANUAL_SLOTS)
	assert_true((screen.find_child("Auto", true, false) as Button).disabled, "в автосохранение не записать")
	var slot: String = SaveSystem.manual_slot(6)
	assert_eq(slot, "manual_7")
	assert_eq(_words(slot), "Пусто")
	_press("Save_" + slot)
	assert_true(SaveSystem.exists(slot))
	assert_eq(_words(slot), "День 4, 18:20, Гостиная")
	assert_eq(SaveMark.caption(), "Сохранено")
	assert_eq(screen.question_text(), "")
	assert_eq(get_viewport().gui_get_focus_owner(), screen.cell(slot))


func test_filled_cell_asks_first() -> void:
	GameState.money = 11
	SaveSystem.save("manual_2")
	GameState.money = 22
	_open(true)
	_press("Save_manual_2")
	assert_string_contains(screen.question_text(), "Перезаписать сохранение?")
	_press("No")
	await wait_seconds(MenuNotice.FADE_SECONDS + 0.2)
	SaveSystem.load_slot("manual_2")
	assert_eq(GameState.money, 11, "отказался")
	GameState.money = 22
	_press("Save_manual_2")
	assert_true(screen.close_question(), "Esc закрывает вопрос")
	await wait_seconds(MenuNotice.FADE_SECONDS + 0.2)
	assert_false(screen.close_question())
	_press("Save_manual_2")
	_press("Yes")
	GameState.reset()
	SaveSystem.load_slot("manual_2")
	assert_eq(GameState.money, 22)


## Сейвы прежних версий: одно ручное, без места в meta и без картинки.
func test_old_saves_are_shown_and_load() -> void:
	for day: int in [2, 3, 4, 5]:
		Clock.set_time(day, 8 * 60)
		SaveSystem.save_day()
	Clock.set_time(5, 22 * 60 + 10)
	Locations.enter("loc_kitchen")
	SaveSystem.save(SaveSystem.SLOT_EXIT)
	SaveSystem.save(SaveSystem.SLOT_MANUAL)
	_open(false)
	screen.show_tab(true)
	for day: int in [3, 4, 5]:
		assert_eq(_words("day_%d" % day), "День %d, 08:00, Комната" % day)
	assert_eq(_words(SaveSystem.SLOT_EXIT), "День 5, 22:10, Кухня")
	screen.show_tab(false)
	assert_eq(_words(SaveSystem.SLOT_MANUAL), "День 5, 22:10, Кухня", "прежнее ручное — первая ячейка")
	assert_true(screen.cell("manual_2").disabled, "загружать нечего")


func test_opens_on_the_tab_with_the_last_save() -> void:
	SaveSystem.save(SaveSystem.SLOT_EXIT)
	_open(false)
	assert_not_null(screen.cell(SaveSystem.SLOT_EXIT))


## Сейв только что начатой игры, пустая meta, битые файлы: окно открывается и ничего не роняет.
func test_strange_files_do_not_break_the_window() -> void:
	SaveSystem.save(SaveSystem.SLOT_MANUAL)
	_raw("manual_2", JSON.stringify({"state": GameState.to_dict()}))
	_raw("manual_3", "{оборвано")
	_raw("manual_4", "")
	SaveSystem.save("manual_5")
	var broken := FileAccess.open(SaveSystem.picture_path("manual_5"), FileAccess.WRITE)
	broken.store_string("не картинка")
	broken.close()
	_open(false)
	assert_string_contains(_words(SaveSystem.SLOT_MANUAL), "День 1")
	assert_string_contains(_words("manual_2"), "День 1")
	assert_eq(_words("manual_3"), "Повреждено")
	assert_true(screen.cell("manual_3").disabled)
	assert_eq(_words("manual_4"), "Повреждено")
	assert_string_contains(_words("manual_5"), "Комната")


func test_broken_cell_is_not_overwritten_silently() -> void:
	_raw("manual_3", "{оборвано")
	_open(true)
	_press("Save_manual_3")
	assert_string_contains(screen.question_text(), "Перезаписать")
	_press("Yes")
	assert_eq(SaveSystem.load_slot("manual_3"), "")


func test_picture_is_kept_beside_the_save() -> void:
	SavePictures.enabled = true
	Locations.enter("loc_kitchen")
	assert_eq(SaveSystem.save("manual_2"), "")
	var path: String = SaveSystem.picture_path("manual_2")
	assert_true(FileAccess.file_exists(path))
	assert_eq(SavePictures.read("manual_2", {}).get_size(), SavePictures.SIZE)
	SavePictures.enabled = false
	SaveSystem.save("manual_2")
	assert_false(FileAccess.file_exists(path), "картинка прежнего сейва новому не достаётся")
	SavePictures.enabled = true
	SaveSystem.save("manual_2")
	SaveSystem.delete("manual_2")
	assert_false(FileAccess.file_exists(path))


func test_pause_opens_the_window_and_esc_goes_back_step_by_step() -> void:
	SaveSystem.save(SaveSystem.SLOT_MANUAL)
	var menu := PauseMenu.new()
	add_child_autofree(menu)
	menu.open()
	(menu.find_child("Save", true, false) as Button).pressed.emit()
	assert_true(menu.saves_screen().saving)
	(menu.saves_screen().cell(SaveSystem.SLOT_MANUAL) as Button).pressed.emit()
	menu.back()
	assert_not_null(menu.saves_screen(), "Esc закрыл вопрос")
	await wait_seconds(MenuNotice.FADE_SECONDS + 0.2)
	menu.back()
	assert_null(menu.saves_screen())
	assert_true(menu.is_open(), "вернулись в паузу")
	menu.open_load()
	assert_false(menu.saves_screen().saving)
	menu.close()
