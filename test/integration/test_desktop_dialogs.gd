extends GutTest
## Окошки-вопросы ОС вместо стандартных окон движка и меню полей ввода (багрепорт 25.12.2026).

var desktop: Desktop


func before_all() -> void:
	DesktopWindow.animate = false


func after_all() -> void:
	DesktopWindow.animate = true
	Desktop._remembered.clear()


func before_each() -> void:
	GameState.reset()
	Desktop._remembered.clear()
	desktop = (load(Screens.DESKTOP) as PackedScene).instantiate() as Desktop
	# У прогона без окна экран крошечный: стол — в своём, настоящего размера.
	var screen := SubViewport.new()
	screen.size = Vector2i(1920, 1080)
	add_child_autofree(screen)
	screen.add_child(desktop)
	await wait_process_frames(2)


func _files(file: String) -> HomeFiles:
	var fs: Filesystem = desktop.terminal.home_fs()
	fs.put_file(Terminal.DESKTOP_DIR + "/" + file, {"text": "x"})
	GameState.set_filesystem_state(Network.HOME_ID, fs.to_dict())
	return desktop.open_app("files").body.get_child(0) as HomeFiles


func _dialog() -> DesktopDialog:
	for node: Node in desktop.find_children("*", "DesktopDialog", true, false):
		if not node.is_queued_for_deletion():
			return node as DesktopDialog
	return null


func _press(id: String) -> void:
	(_dialog().find_child(id, true, false) as Button).pressed.emit()


func _has(file: String) -> bool:
	return desktop.terminal.home_fs().has_file(Terminal.DESKTOP_DIR + "/" + file)


func test_delete_asks_in_the_style_of_the_os() -> void:
	var files: HomeFiles = _files("lishnee.txt")
	files.browser.act(files.browser.item_names().find("lishnee.txt"), FileBrowser.MENU_DELETE)
	await wait_process_frames(2)
	var dialog: DesktopDialog = _dialog()
	assert_eq(dialog.window.title, "Удаление файла")
	assert_eq((dialog.find_child("Yes", true, false) as Button).text, "Удалить")
	assert_eq((dialog.find_child("No", true, false) as Button).text, "Отмена")
	assert_true((dialog.find_child("No", true, false) as Button).has_focus(), "Enter по привычке файл не удалит")
	assert_eq(dialog.window.theme_id, GameTheme.pc_theme_id())
	assert_true(Rect2(Vector2.ZERO, dialog.size).encloses(Rect2(dialog.window.position, dialog.window.size)), "целиком на экране")
	_press("No")
	assert_true(_has("lishnee.txt"))
	await wait_process_frames(2)
	assert_null(_dialog())


## Имя файла длиннее окна — вопрос переносится, а не вылезает за рамку.
func test_long_file_name_wraps() -> void:
	var file: String = "a_very_long_quarterly_report_name_without_any_spaces_final_version_2.txt"
	var files: HomeFiles = _files(file)
	files.browser.act(files.browser.item_names().find(file), FileBrowser.MENU_DELETE)
	await wait_process_frames(3)
	var dialog: DesktopDialog = _dialog()
	var label: Label = dialog.find_child("Text", true, false) as Label
	assert_gt(label.get_line_count(), 1)
	assert_true(dialog.window.get_global_rect().encloses(label.get_global_rect()))


func test_escape_and_cross_mean_no() -> void:
	var files: HomeFiles = _files("lishnee.txt")
	files.browser.act(files.browser.item_names().find("lishnee.txt"), FileBrowser.MENU_DELETE)
	var escape := InputEventAction.new()
	escape.action = "ui_cancel"
	escape.pressed = true
	_dialog()._unhandled_input(escape)
	assert_null(_dialog())
	files.browser.act(files.browser.item_names().find("lishnee.txt"), FileBrowser.MENU_DELETE)
	_dialog().window.close()
	assert_null(_dialog())
	assert_true(_has("lishnee.txt"))


func test_rename_and_replace() -> void:
	var files: HomeFiles = _files("a.txt")
	files = _files("b.txt")
	files.refresh()
	files.browser.act(files.browser.item_names().find("a.txt"), FileBrowser.MENU_RENAME)
	var field: LineEdit = _dialog().find_child("Field", true, false) as LineEdit
	assert_eq(field.text, "a.txt")
	field.text = "b.txt"
	field.text_submitted.emit("b.txt")
	assert_eq(_dialog().window.title, "Замена файла")
	assert_eq(_dialog().text(), "Файл b.txt уже существует. Заменить?")
	assert_eq((_dialog().find_child("Yes", true, false) as Button).text, "Заменить")
	_press("Yes")
	assert_false(_has("a.txt"))
	assert_true(_has("b.txt"))


## Новое окно не ложится поверх вопроса.
func test_question_stays_on_top() -> void:
	var files: HomeFiles = _files("a.txt")
	files.browser.act(files.browser.item_names().find("a.txt"), FileBrowser.MENU_DELETE)
	desktop.open_app("mail")
	await wait_process_frames(2)
	assert_eq(_dialog().get_index(), _dialog().get_parent().get_child_count() - 1)


## Стандартные окна движка в игре не заводятся: свой вид и английские подписи.
func test_no_engine_dialogs_in_the_code() -> void:
	var banned := RegEx.create_from_string("\\b(ConfirmationDialog|AcceptDialog|FileDialog)\\b|OS\\.alert")
	var found: PackedStringArray = []
	_scan("res://src", banned, found)
	assert_eq(found.size(), 0, ", ".join(found))


func _scan(folder: String, banned: RegEx, found: PackedStringArray) -> void:
	for sub: String in DirAccess.get_directories_at(folder):
		_scan(folder.path_join(sub), banned, found)
	for file: String in DirAccess.get_files_at(folder):
		if file.get_extension() in ["gd", "tscn"] and banned.search(FileAccess.get_file_as_string(folder.path_join(file))) != null:
			found.append(file)


func test_field_menus_speak_the_language_of_the_game() -> void:
	for field: Control in [LineEdit.new(), TextEdit.new()] as Array[Control]:
		add_child_autofree(field)
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_RIGHT
		click.pressed = true
		field.gui_input.emit(click)
		var menu: PopupMenu = (field as LineEdit).get_menu() if field is LineEdit else (field as TextEdit).get_menu()
		var items: PackedStringArray = []
		for index: int in menu.item_count:
			if not menu.is_item_separator(index):
				items.append(menu.get_item_text(index))
		items.sort()
		var expected: PackedStringArray = PackedStringArray(TextMenus.CAPTIONS.values())
		expected.sort()
		assert_eq(items, expected)


func test_language_choice_is_a_game_window() -> void:
	var picked: Array = []
	var screen := Control.new()
	add_child_autofree(screen)
	var notice: MenuNotice = MenuNotice.choose(screen, "Язык", ["Русский", "English"], 1, func(index: int) -> void: picked.append(index))
	assert_true((notice.find_child("Option_1", true, false) as Button).has_focus())
	(notice.find_child("Option_0", true, false) as Button).pressed.emit()
	assert_eq(picked, [0])
