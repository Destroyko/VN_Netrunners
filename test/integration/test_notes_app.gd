extends GutTest
## Приложение «Справочник» на столе: ворота, список, ссылка в статье, поиск, памятка из письма.

const SAMPLE: Dictionary = {
	"remote": {"id": "remote", "title": "Удалённый компьютер", "hint": "Чужой компьютер.", "section": "network",
		"text": "Отключиться: [[cmd_dc]]."},
	"terminal": {"id": "terminal", "title": "Терминал", "hint": "Окно с командами.", "section": "computer"},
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


func test_link_opens_the_command_note() -> void:
	Notes.add("remote")
	var app: NotesApp = _open()
	_row(app, "remote").pressed.emit()
	assert_not_null(_row(app, "cmd_dc"), "команда из текста появилась в списке")
	assert_not_null(_row(app, "cmd_dc").find_child("Fresh", true, false))
	(app.find_child("Body", true, false) as RichTextLabel).meta_clicked.emit("term:cmd_dc")
	assert_eq((app.find_child("Title", true, false) as Label).text, "dc")
	assert_eq((app.find_child("Syntax", true, false) as Label).text, "dc")
	assert_null(_row(app, "cmd_dc").find_child("Fresh", true, false), "прочитана")
	assert_false(_unread().visible, "непрочитанных нет — числа нет")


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
	for command: String in TerminalHelp.COMMANDS:
		Notes.add("cmd_" + command)
	Notes.add("remote")
	var app: NotesApp = _open()
	app.size = Vector2(700, 200)
	await wait_physics_frames(3)
	app.open("remote")
	await wait_physics_frames(4)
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
