extends GutTest
## Окно «Файлы»: дерево папок, «Назад» и «Вверх», поиск, узкое окно (docs/tech/desktop-layout.md).

var desktop: Desktop
var browser: FileBrowser
var window: DesktopWindow


func before_all() -> void:
	DesktopWindow.animate = false


func after_all() -> void:
	DesktopWindow.animate = true
	Desktop._remembered.clear()


func before_each() -> void:
	GameState.reset()
	Desktop._remembered.clear()
	var screen := SubViewport.new()
	screen.size = Vector2i(1280, 720)
	add_child_autofree(screen)
	desktop = (load(Screens.DESKTOP) as PackedScene).instantiate() as Desktop
	screen.add_child(desktop)
	await wait_process_frames(2)
	desktop.open_files("/home")
	window = desktop.window_of("files")
	browser = (window.body.get_child(0) as HomeFiles).browser
	await wait_process_frames(2)


func _press(button: String) -> void:
	(browser.find_child(button, true, false) as Button).pressed.emit()


func _disabled(button: String) -> bool:
	return (browser.find_child(button, true, false) as Button).disabled


func test_tree_opens_a_folder() -> void:
	var folders: FolderTree = browser.folders()
	assert_true(folders.has_folder("/home/photos"))
	assert_eq(folders.get_root().get_text(0), "/", "корень назван так же, как в пути и в консоли")
	assert_eq(str(folders.get_selected().get_metadata(0)), "/home", "открытая папка выделена")
	folders.item_of("/home/photos").select(0)
	await wait_process_frames(2)
	assert_eq(browser.path, "/home/photos")
	assert_eq(Array(browser.item_names()), ["school.jpg"])
	browser.open_folder("/log/auth")
	assert_false(folders.is_folded("/log"), "ветка к открытой папке раскрыта")


func test_folded_branch_stays_folded_after_a_command() -> void:
	var folders: FolderTree = browser.folders()
	folders.item_of("/home").collapsed = true
	(window.body.get_child(0) as HomeFiles).run_local("mkdir /home/novaya")
	browser.refresh()
	assert_true(folders.has_folder("/home/novaya"), "новая папка появилась в дереве")
	assert_true(folders.is_folded("/home"))


func test_back_forward_and_up() -> void:
	browser.open_folder("/home/photos")
	_press("Up")
	assert_eq(browser.path, "/home")
	_press("Back")
	assert_eq(browser.path, "/home/photos")
	_press("Forward")
	assert_eq(browser.path, "/home")
	assert_true(_disabled("Forward"), "дальше некуда")
	_press("Up")
	assert_true(_disabled("Up"), "выше корня папок нет")
	_press("Back")
	browser.open_folder("/home/mail")
	assert_true(_disabled("Forward"), "новая папка обрывает путь вперёд")


func test_search_and_leaving_it() -> void:
	browser.search("school")
	assert_eq(Array(browser.item_names()), ["school.jpg"])
	assert_eq(browser.table().get_root().get_child(0).get_text(FileTable.KIND), "/home/photos", "видно, где лежит")
	browser.search("net takogo")
	assert_eq(browser.table().empty_text(), "Ничего не найдено")
	browser.search("photos")
	browser.open_item(0)
	assert_eq(browser.path, "/home/photos")
	assert_eq(Array(browser.item_names()), ["school.jpg"], "поиск закончился, показана папка")


func test_rows_tell_kind_and_size() -> void:
	browser.open_folder("/home/photos")
	var row: TreeItem = browser.table().get_root().get_child(0)
	assert_eq(row.get_text(FileTable.KIND), "Файл JPG")
	assert_eq(row.get_text(FileTable.SIZE), "1200 КБ")


func test_selection_survives_a_refresh() -> void:
	browser.select_file("/home/readme.txt")
	browser.refresh()
	assert_eq(browser.file_at(browser.table().selected_index()).get("path", ""), "/home/readme.txt")


func test_tree_hides_in_a_narrow_window() -> void:
	assert_true(browser.is_tree_shown())
	window.size = window.minimum_window_size
	await wait_process_frames(3)
	assert_false(browser.is_tree_shown())
	assert_eq(browser.table().columns, 1, "остались только имена")
	_press("Folders")
	await wait_process_frames(3)
	assert_true(browser.is_tree_shown(), "кнопка показывает дерево")
	assert_true(window.content_minimum().x <= window.size.x, "и оно помещается")
	window.size = Vector2(720, 440)
	await wait_process_frames(3)
	assert_true(browser.is_tree_shown())
	_press("Folders")
	assert_false(browser.is_tree_shown(), "в широком окне дерево тоже можно скрыть")


func test_shortcut_opens_its_app() -> void:
	browser.open_folder(Terminal.DESKTOP_DIR)
	browser.open_item(browser.item_names().find("Почта.lnk"))
	assert_not_null(desktop.window_of("mail"))


## Щелчок настоящей мышью: перестроить список прямо из сигнала `Tree` нельзя, поэтому проверяем весь путь.
func test_double_click_opens_a_folder() -> void:
	var table: FileTable = browser.table()
	var row: TreeItem = table.get_root().get_child(browser.item_names().find("photos/"))
	var spot := Vector2(60, 0)
	while table.get_item_at_position(spot) != row and spot.y < table.size.y:
		spot.y += 4.0
	var at: Vector2 = table.get_global_transform_with_canvas() * (spot + Vector2(0, 4))
	for double: bool in [false, true]:
		for pressed: bool in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = at
			click.global_position = at
			click.pressed = pressed
			click.double_click = double and pressed
			(desktop.get_viewport() as SubViewport).push_input(click, true)
	await wait_process_frames(3)
	assert_eq(browser.path, "/home/photos")
