extends GutTest
## Приложение «Справочник» на столе: ворота, список, ссылка в статье, поиск, памятка из письма.

const SAMPLE: Dictionary = {
	"remote": {"id": "remote", "title": "Удалённый компьютер", "hint": "Чужой компьютер.", "section": "network",
		"text": "Отключиться: [[cmd_dc]]."},
	"terminal": {"id": "terminal", "title": "Терминал", "hint": "Окно с командами.", "section": "computer"},
	"commands": {"id": "commands", "title": "Команды терминала", "hint": "Что можно набрать.", "section": "computer",
		"groups": [{"title": "Подключение", "commands": ["cmd_connect", "cmd_dc"]}, {"title": "Навигация", "commands": ["cmd_ls", "cmd_cd"]}]},
}

var desktop: Desktop


func before_each() -> void:
	GameState.reset()
	DataLoader.clear_cache()
	DataLoader._cache["@notes"] = SAMPLE.duplicate(true)
	desktop = (load(Screens.DESKTOP) as PackedScene).instantiate() as Desktop
	add_child_autofree(desktop)


func after_each() -> void:
	DataLoader.clear_cache()


func _open() -> NotesApp:
	GameState.set_flag(Gates.NOTES)
	return desktop.open_app("notes").body.get_child(0) as NotesApp


func _unread() -> Label:
	return desktop.find_child("Icon_notes", true, false).get_node("Unread") as Label


func _row(app: NotesApp, id: String) -> Button:
	return app.find_child("Note_" + id, true, false) as Button


func test_app_appears_with_its_gate_and_keeps_earlier_notes() -> void:
	Notes.add("terminal")
	assert_null(desktop.find_child("Icon_notes", true, false))
	assert_null(desktop.open_app("notes"))
	GameState.set_flag(Gates.NOTES)
	assert_eq(_unread().text, "1")


func _lit(app: NotesApp) -> Array:
	return app.find_children("Row_*", "PanelContainer", true, false).filter(func(row: PanelContainer) -> bool:
		return (row.get_theme_stylebox("panel") as StyleBoxFlat).bg_color.a > 0.0).map(func(row: PanelContainer) -> String:
			return str(row.name))


func test_link_opens_the_list_at_the_command() -> void:
	Notes.add("remote")
	var app: NotesApp = _open()
	_row(app, "remote").pressed.emit()
	assert_not_null(_row(app, "commands"), "команда из текста принесла общую статью")
	assert_not_null(_row(app, "commands").find_child("Fresh", true, false))
	(app.find_child("Body", true, false) as RichTextLabel).meta_clicked.emit("term:cmd_dc")
	assert_eq((app.find_child("Title", true, false) as Label).text, "Команды терминала")
	assert_eq(_lit(app), ["Row_cmd_dc"])
	assert_null(_row(app, "commands").find_child("Fresh", true, false), "прочитана")
	assert_false(_unread().visible, "непрочитанных нет — числа нет")


func test_search_opens_the_list_at_the_command() -> void:
	Notes.add("commands")
	var app: NotesApp = _open()
	app.size = Vector2(700, 200)
	var search: LineEdit = app.find_child("Search", true, false) as LineEdit
	search.text = "cd"
	search.text_changed.emit(search.text)
	_row(app, "commands").pressed.emit()
	assert_eq(_lit(app), ["Row_cmd_cd"])
	await wait_physics_frames(6)
	var list := app.find_child("Commands", true, false) as ScrollContainer
	assert_true(list.get_global_rect().encloses((app.find_child("Row_cmd_cd", true, false) as Control).get_global_rect()))
	search.text = "dc"
	search.text_changed.emit(search.text)
	assert_eq(_lit(app), ["Row_cmd_dc"], "статья открыта — строка находится по ходу набора")
	search.text = ""
	search.text_changed.emit("")
	_row(app, "commands").pressed.emit()
	assert_eq(_lit(app), [], "без запроса статья открывается с начала")


func test_search_filters_the_list() -> void:
	Notes.add("remote")
	Notes.add("terminal")
	var app: NotesApp = _open()
	var search: LineEdit = app.find_child("Search", true, false) as LineEdit
	search.text = "е"
	search.text_changed.emit(search.text)
	assert_not_null(_row(app, "remote"))
	search.text = "терм"
	search.text_changed.emit(search.text)
	assert_not_null(_row(app, "terminal"))
	assert_null(_row(app, "remote"))
	assert_not_null(app.find_child("Section_computer", true, false), "остался раздел найденной статьи")
	assert_null(app.find_child("Section_network", true, false))
	search.text = "ъъъ"
	search.text_changed.emit(search.text)
	assert_true((app.find_child("Empty", true, false) as Label).visible)


func test_opened_article_is_scrolled_into_view() -> void:
	for i: int in 12:
		(DataLoader.notes())["n%d" % i] = {"id": "n%d" % i, "title": "Статья %d" % i, "hint": "h", "section": "computer"}
		Notes.add("n%d" % i)
	Notes.add("remote")
	var app: NotesApp = _open()
	app.size = Vector2(700, 200)
	# Окно дорастает до конца: пока масштаб 0,9999, прокрутка округляется на пиксель меньше.
	await wait_seconds(DesktopWindow.OPEN_TIME + 0.1)
	app.open("remote")
	# Прокрутка приходит на обычном кадре, физических до него может пройти сколько угодно.
	await wait_process_frames(3)
	var scroll := app.find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer
	assert_true(scroll.get_global_rect().encloses(_row(app, "remote").get_global_rect()))


func test_section_folds_and_unfolds() -> void:
	Notes.add("remote")
	Notes.add("terminal")
	var app: NotesApp = _open()
	(app.find_child("Section_network", true, false) as Button).pressed.emit()
	assert_null(_row(app, "remote"))
	assert_not_null(_row(app, "terminal"), "другой раздел не тронут")
	assert_not_null(app.find_child("Section_network", true, false).find_child("Fresh", true, false), "внутри непрочитанное")
	var search: LineEdit = app.find_child("Search", true, false) as LineEdit
	search.text = "удал"
	search.text_changed.emit(search.text)
	assert_not_null(_row(app, "remote"), "поиск раскрывает раздел с совпадением")
	search.text = ""
	search.text_changed.emit("")
	assert_null(_row(app, "remote"), "поиск стёрт — раздел снова свёрнут")
	app.open("remote")
	assert_not_null(_row(app, "remote"), "открытая статья видна в дереве")


func test_narrow_window_shows_list_or_note() -> void:
	Notes.add("terminal")
	var app: NotesApp = _open()
	desktop.window_of("notes").size = Vector2(400, 400)
	await get_tree().process_frame
	await get_tree().process_frame
	app.open("terminal")
	assert_false(_row(app, "terminal").is_visible_in_tree())
	(app.find_child("Back", true, false) as Button).pressed.emit()
	assert_true(_row(app, "terminal").is_visible_in_tree())


func test_memo_button_in_mail_opens_the_note() -> void:
	GameState.set_flag(Gates.NOTES)
	DataLoader._cache["res://data/mail/mail_test_order.json"] = {"id": "mail_test_order", "from": "a@b", "subject": "s", "body": "b",
		"attachments": [{"name": "Памятка", "notes": ["remote"]}]}
	Mailbox.deliver("mail_test_order")
	var mail: MailApp = desktop.open_app("mail").body.get_child(0) as MailApp
	mail.open(str(Mailbox.inbox()[0]["uid"]))
	(mail.find_child("Memo_0", true, false) as Button).pressed.emit()
	assert_eq((desktop.window_of("notes").body.get_child(0) as NotesApp).open_id, "remote")
