extends GutTest
## Окна стола держат содержимое (багрепорт 25.12.2026: в маленьком окне почты письмо выехало за рамку).
## Каждое приложение с длинными текстами ставим в наименьший размер, до которого игрок может его ужать.

var desktop: Desktop


func before_all() -> void:
	DesktopWindow.animate = false


func after_all() -> void:
	DesktopWindow.animate = true
	Desktop._remembered.clear()


func before_each() -> void:
	GameState.reset()
	Desktop._remembered.clear()
	for gate: String in [Gates.NEWS, Gates.SHOP, Gates.NOTES, "gate.pressure"]:
		GameState.set_flag(gate)
	desktop = (load(Screens.DESKTOP) as PackedScene).instantiate() as Desktop
	add_child_autofree(desktop)
	await wait_process_frames(2)


## Ужать до минимума и найти всё, что вылезло за рамку. Внутри прокрутки проверяем только ширину.
func _squeeze(window: DesktopWindow, what: String) -> void:
	window.size = window.minimum_window_size
	await wait_process_frames(3)
	var need: Vector2 = window.content_minimum()
	assert_true(need.x <= window.size.x and need.y <= window.size.y,
		"%s: содержимому нужно %s, окно %s" % [what, need, window.size])
	var frame: Rect2 = window.get_global_rect().grow(0.5)
	var out: PackedStringArray = []
	for node: Node in window.find_children("*", "Control", true, false):
		var control: Control = node as Control
		# Строка пути едет вбок сама: её края за рамкой — так задумано.
		if _scrolls_sideways(control):
			continue
		if not control.is_visible_in_tree() or control.size.x <= 0.0 or not (control is Label or control is BaseButton):
			continue
		var rect: Rect2 = control.get_global_rect()
		if rect.end.x > frame.end.x or rect.position.x < frame.position.x:
			out.append("%s %s" % [control.name, rect])
	assert_eq(out.size(), 0, "%s: за рамкой %s" % [what, ", ".join(out)])


func _scrolls_sideways(control: Control) -> bool:
	var parent: Node = control.get_parent()
	while parent != null and not parent is DesktopWindow:
		if parent is ScrollContainer and (parent as ScrollContainer).horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
			return true
		parent = parent.get_parent()
	return false


func test_mail_fits_at_its_smallest() -> void:
	var window: DesktopWindow = desktop.open_app("mail")
	var mail: MailApp = window.find_child("MailApp", true, false) as MailApp
	await _squeeze(window, "пустая почта")
	for file: String in DirAccess.get_files_at("res://data/mail"):
		var id: String = file.get_basename()
		Mailbox.deliver(id)
		mail.open(str(Mailbox.inbox()[0]["uid"]))
		await _squeeze(window, id)
		# Письмо целиком: до низа ответы и вложения тоже должны помещаться по ширине.
		assert_true((mail.find_child("Side", true, false) as Control).visible, "список остаётся рядом с письмом")
	mail.show_compose()
	await _squeeze(window, "новое письмо")
	Mailbox.learn_contact("very.long.department.address@corporation.example.local")
	Mailbox.send("very.long.department.address@corporation.example.local", "Очень длинная тема письма, которая не помещается в строку", "Готово")
	mail.show_compose()
	(mail.find_child("Attach", true, false) as Button).pressed.emit()
	await _squeeze(window, "новое письмо с файлами")
	mail.open_sent(0)
	await _squeeze(window, "отправленное")


func test_messages_fit_at_their_smallest() -> void:
	var window: DesktopWindow = desktop.open_app("messenger")
	var app: MessagesApp = window.find_child("MessagesApp", true, false) as MessagesApp
	await _squeeze(window, "пустые сообщения")
	for file: String in DirAccess.get_files_at("res://data/messages"):
		Messenger.deliver(file.get_basename())
	for contact: String in Messenger.chat_list():
		app.open_chat(contact)
		await _squeeze(window, "чат " + contact)


func test_notes_fit_at_their_smallest() -> void:
	for file: String in DirAccess.get_files_at("res://data/notes"):
		Notes.add(file.get_basename())
	var window: DesktopWindow = desktop.open_app("notes")
	var app: NotesApp = window.find_child("NotesApp", true, false) as NotesApp
	for id: String in Notes.known():
		app.open(id)
		await _squeeze(window, id)


func test_news_bank_tasks_shop_and_files_fit() -> void:
	var news: DesktopWindow = desktop.open_app("news")
	for file: String in Array(DirAccess.get_files_at("res://data/news")).filter(func(f: String) -> bool: return f.ends_with(".json")):
		News.publish(file.get_basename(), GameState.day)
		(news.find_child("NewsApp", true, false) as NewsApp).open(file.get_basename())
		await _squeeze(news, file)
	Economy.start_new_game()
	Economy.issue("rent", "Аренда квартиры и коммунальные услуги за прошлый месяц", 123456)
	Economy.earn(123456, "Очень длинная подпись операции, которая не помещается в строку истории")
	await _squeeze(desktop.open_app("bank"), "банк")
	for quest: String in ["side_first_job", "side_test_courier", "side_job_1", "side_job_4"]:
		Effects.apply({"unlock_quest": quest})
	await _squeeze(desktop.open_app("tasks"), "задачи")
	await _squeeze(desktop.open_app("shop"), "магазин")
	var files: DesktopWindow = desktop.open_app("files")
	await _squeeze(files, "файлы")


func test_long_file_names_and_deep_folders_fit() -> void:
	var fs: Filesystem = Filesystem.for_node(Network.HOME_ID)
	var path: String = "/home"
	for i: int in 5:
		fs.make_dir(path, "ochen_dlinnaya_papka_%d" % i)
		path += "/ochen_dlinnaya_papka_%d" % i
	fs.put_file(path + "/ochen_dlinnoe_imya_fayla_kotoroe_ne_pomeschaetsya_v_okno_celikom.txt", {"text": "x"})
	desktop.open_files(path)
	await _squeeze(desktop.window_of("files"), "файлы в глубине")
	var editor: DesktopWindow = desktop.open_editor({"node": Network.HOME_ID,
		"path": path + "/ochen_dlinnoe_imya_fayla_kotoroe_ne_pomeschaetsya_v_okno_celikom.txt", "text": "x"}, null)
	await _squeeze(editor, "блокнот")


## Уголком окно не сжать мельче содержимого, даже если минимум приложения задан меньше.
func test_window_never_gets_smaller_than_its_content() -> void:
	var window: DesktopWindow = desktop.open_app("files")
	var wide := Control.new()
	wide.custom_minimum_size = Vector2(700, 10)
	window.body.add_child(wide)
	await wait_process_frames(2)
	assert_gte(window.smallest_size().x, 700.0)
