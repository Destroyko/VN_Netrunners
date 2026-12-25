extends Node
## Неделя первой подработки в окне игры: письмо о работе и шесть заявок подряд (docs/story/side-quests/first-job.md).
##   python tools/shot.py res://tools/shot_jobs.tscn
## Почта — кнопками окна, работа с файлами — в «Файлах» на своём и чужом ПК, сервер без экрана и правка
## текста — командами терминала, пароли — в экран входа. Не вышло — ошибка в журнале, проход идёт дальше.
## PNG в tools/out/jobs_<шаг>.png; в консоль — цель и деньги на каждом шаге.

## Письма приходят с паузой; дольше этого (игровых минут) не ждём.
const LETTER_WAIT: int = 60
const TRANSCRIPTS: PackedStringArray = ["2026-03-10", "2026-03-31", "2026-04-07"]

var _desktop: Desktop
var _view: TerminalView
var _step: int = 0
var _copy_shown: bool = false


func _ready() -> void:
	get_tree().root.size = Vector2i(1920, 1080)
	DesktopWindow.animate = false
	GameStart.begin()
	GameState.set_var("pc.os", "normal")
	GameState.set_var("hero.name", "Алекс")
	CharacterNames.reveal("roommate")
	_desktop = (load(Screens.DESKTOP) as PackedScene).instantiate() as Desktop
	add_child(_desktop)
	await get_tree().process_frame
	DialogueManager.clear()
	Clock.set_time(3, 8 * 60 + 59)
	GameState.set_flag("story.first_job_started")
	Clock.advance(1)
	await _open_letter("mail_job_offer")
	await _shoot("offer")
	_mail().find_child("Reply_accept", true, false).emit_signal("pressed")
	await _open_letter("mail_job_hired")
	await _shoot("hired")
	_mail().find_child("Memo_0", true, false).emit_signal("pressed")
	await _shoot("notes")
	_desktop.window_of("notes").close()
	Clock.advance(5)
	await _job_1()
	Clock.advance(15)
	await _job_2()
	Clock.set_time(4, 8 * 60 + 59)
	Clock.advance(1)
	await _job_3()
	Clock.advance(20)
	await _job_4()
	Clock.set_time(5, 3 * 60 + 11)
	Clock.advance(1)
	await _job_5()
	Clock.set_time(5, 21 * 60 + 59)
	Clock.advance(1)
	Clock.advance(10)
	await _job_6()
	get_tree().quit()


func _job_1() -> void:
	await _open_letter("mail_job_1")
	await _shoot("1_letter")
	for i: int in 3:
		_mail().find_child("Save_%d" % i, true, false).emit_signal("pressed")
	_mail().find_child("Memo_3", true, false).emit_signal("pressed")
	await _shoot("1_memo")
	_desktop.window_of("notes").close()
	for pc: Array in [["203.0.113.11", "harbor27"], ["203.0.113.12", "maple614"]]:
		await _login(pc[0], pc[1])
		var own: FileBrowser = _own_files("/home/mail")
		var there: FileBrowser = _remote_files("/home/work")
		for file: String in ["reportStinger_2_1.exe", "readme.txt"]:
			await _act(own, file, FileBrowser.MENU_COPY)
			there.act(-1, FileBrowser.MENU_PASTE)
			await _settle()
			_expect(there.item_names().has(file), "файл не лёг на чужой ПК: %s" % file)
		await _shoot("1_copied")
		await _run("dc")
	await _shoot("1_ready")
	await _answer("mail_job_1")
	_desktop.open_app("bank")
	await _shoot("1_bank")
	_desktop.window_of("bank").close()


func _job_2() -> void:
	await _open_letter("mail_job_2")
	await _login("203.0.113.21", "lantern58")
	var there: FileBrowser = _remote_files("/home/personal")
	await _read(there, "todo.txt", "2_todo")
	for file: String in there.item_names():
		await _delete(there, file, "2_ask" if file == "todo.txt" else "")
	there.open_folder("/home/work")
	await _shoot("2_files")
	for file: String in there.item_names():
		if file.ends_with(".tmp") or file == "old_report.doc":
			await _delete(there, file)
	await _shoot("2_clean")
	await _run("dc")
	await _answer("mail_job_2")


func _job_3() -> void:
	await _open_letter("mail_job_3")
	await _run("connect 203.0.113.31")
	await _run("support")
	await _run("copper31")
	await _run("cd /home/backup")
	await _run("ls")
	await _shoot("3_server")
	await _run("rm 2024*")
	await _run("rm 2025*")
	await _run("dc")
	await _answer("mail_job_3")
	await _open_letter("mail_job_3_done")


func _job_4() -> void:
	await _open_letter("mail_job_4")
	await _shoot("4_letter")
	_mail().close_letter()
	await _login("203.0.113.41", "penguin19")
	var there: FileBrowser = _remote_files("/home/work")
	await _act(there, "weekly_report.doc", FileBrowser.MENU_COPY)
	var own: FileBrowser = _own_files("/home")
	own.act(-1, FileBrowser.MENU_PASTE)
	await _settle()
	_expect(own.item_names().has("weekly_report.doc"), "отчёт не скачался в свою папку")
	await _shoot("4_fetched")
	await _run("dc")
	var compose: MailCompose = _mail().show_compose()
	compose.pick("manager@pinegate.com")
	var zone: AttachZone = compose.find_child("AttachZone", true, false) as AttachZone
	await _shoot("4_zone", 0.5)
	await _click(zone.get_global_rect().get_center())
	var files: FileBrowser = (_desktop.window_of("files").body.get_child(0) as HomeFiles).browser
	files.open_folder("/home")
	await _shoot("4_beside", 0.5)
	await _drag_to(files, "weekly_report.doc", zone)
	_expect(compose.attached().size() == 1, "файл не прикрепился мышью")
	await _shoot("4_compose")
	compose.find_child("Send", true, false).emit_signal("pressed")
	await _shoot("4_done")


func _job_5() -> void:
	await _open_letter("mail_job_5")
	await _shoot("5_letter")
	_mail().close_letter()
	await _login("203.0.113.51", "walnut42")
	await _read(_remote_files("/home/work"), "equipment_march.txt", "5_read")
	await _run("edit /home/work/equipment_march.txt")
	var editor: Node = _desktop.find_children("*", "FileEditor", true, false)[0]
	var text: TextEdit = editor.find_child("Text", true, false) as TextEdit
	text.text = text.text.replace("18", "11")
	await _shoot("5_edit")
	editor.find_child("Save", true, false).emit_signal("pressed")
	await _shoot("5_saved")
	await _run("dc")
	await _answer("mail_job_5")


func _job_6() -> void:
	await _open_letter("mail_job_6")
	await _shoot("6_letter")
	_mail().close_letter()
	await _login("203.0.113.61", "cobalt88")
	await _shoot("6_inside")
	var there: FileBrowser = _remote_files("/home/work")
	for day: String in TRANSCRIPTS:
		await _read(there, "transcript_%s.txt" % day)
		await _delete(there, "transcript_%s.txt" % day)
	await _shoot("6_three_gone")
	there.open_folder("/")
	there.search("transcript")
	await _shoot("6_search")
	await _delete(there, "transcript_2026-02-17.txt")
	await _shoot("6_trap", 1.5)
	await _shoot("6_trap_next", 3.0)
	await _run("dc")
	await _shoot("6_disconnected")


# --- Общее -----------------------------------------------------------------------------

func _mail() -> MailApp:
	return _desktop.open_app("mail").find_child("MailApp", true, false) as MailApp


func _open_letter(id: String) -> void:
	for minute: int in LETTER_WAIT:
		if not Mailbox.latest(id).is_empty():
			break
		Clock.advance(1)
	var letter: Dictionary = Mailbox.latest(id)
	if letter.is_empty():
		push_error("письмо не пришло: %s" % id)
		return
	_mail().open(str(letter["uid"]))
	await _hear()


## «Ответить» под письмом заказа и «Отправить».
func _answer(id: String) -> void:
	await _open_letter(id)
	_mail().find_child("Answer", true, false).emit_signal("pressed")
	await get_tree().process_frame
	_mail().find_child("Send", true, false).emit_signal("pressed")
	await _shoot(id + "_paid")


func _login(address: String, password: String) -> void:
	await _run("connect " + address)
	var form: LoginForm = (_desktop.window_of("remote").body.get_child(0) as RemoteSession).lock_form()
	form.field().text = password
	form.field().text_submitted.emit(password)
	await get_tree().process_frame
	if not _desktop.terminal.session.has_connection():
		push_error("не вошли: %s" % address)


func _own_files(folder: String) -> FileBrowser:
	_desktop.open_files(folder)
	return (_desktop.window_of("files").body.get_child(0) as HomeFiles).browser


func _remote_files(folder: String) -> FileBrowser:
	var session: RemoteSession = _desktop.window_of("remote").body.get_child(0) as RemoteSession
	var browser: FileBrowser = session.open_app("files").body.get_child(0) as FileBrowser
	browser.open_folder(folder)
	return browser


## Прочитать файл и закрыть «Блокнот», чтобы он не загораживал список; `picture` — снять текст.
func _read(browser: FileBrowser, file: String, picture: String = "") -> void:
	await _act(browser, file, FileBrowser.MENU_OPEN)
	if not picture.is_empty():
		await _shoot(picture)
	for window: DesktopWindow in (_desktop.window_of("remote").body.get_child(0) as RemoteSession).app_windows():
		if not window.is_ancestor_of(browser):
			window.close()


## Пункт меню правой кнопки у файла с этим именем.
func _act(browser: FileBrowser, file: String, action: int) -> void:
	var index: int = browser.item_names().find(file)
	_expect(index >= 0, "нет файла %s в %s" % [file, browser.path])
	if index >= 0:
		browser.act(index, action)
	await _settle()


## «Удалить» и согласие в окошке; `picture` — снять вопрос.
func _delete(browser: FileBrowser, file: String, picture: String = "") -> void:
	await _act(browser, file, FileBrowser.MENU_DELETE)
	var asked: Array[Node] = get_tree().root.find_children("DesktopDialog", "", true, false)
	_expect(not asked.is_empty(), "удаление не спросило: %s" % file)
	if asked.is_empty():
		return
	if not picture.is_empty():
		await _shoot(picture)
	(asked[0].find_child("Yes", true, false) as Button).pressed.emit()
	await _settle()
	_expect(not browser.item_names().has(file), "файл остался: %s" % file)


func _expect(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)


## Команда в терминал; ждём, пока она отработает (передача файла идёт на глазах).
func _run(line: String) -> void:
	_view = _desktop.open_app("terminal").body.get_child(0) as TerminalView
	_view.submit(line)
	await _settle()


## Дождаться конца команды: передача файла идёт на глазах.
func _settle() -> void:
	await get_tree().process_frame
	if Clock.is_fast_forwarding() and not _copy_shown:
		_copy_shown = true
		await _shoot("copying", 1.0)
	while Clock.is_fast_forwarding():
		await get_tree().process_frame
	await _hear()


## Прочитать мысли героя: снять каждую и закрыть, как кликом.
func _hear() -> void:
	await get_tree().process_frame
	while DialogueManager.is_active():
		var text: String = str(DialogueManager.current.snapshot().get("thought", DialogueManager.current.id))
		print("    мысль: ", text)
		await _shoot("thought", 1.5)
		DialogueManager.advance()
		await get_tree().create_timer(0.8).timeout
	await get_tree().create_timer(0.1).timeout


func _shoot(step: String, wait: float = 0.4) -> void:
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	_step += 1
	get_tree().root.get_texture().get_image().save_png("res://tools/out/jobs_%02d_%s.png" % [_step, step])
	print("%02d %s | %s | $%d" % [_step, step, " / ".join(QuestTracker.goals("side_first_job")), GameState.money])


# --- Настоящая мышь --------------------------------------------------------------------

var _mouse_at := Vector2.ZERO


func _mouse(at: Vector2, pressed: Variant = null, held: bool = false) -> void:
	var event: InputEventMouse
	if pressed == null:
		event = InputEventMouseMotion.new()
		# Движок ищет, за что взялись, вычитая пройденное: сдвиг должен быть настоящим.
		(event as InputEventMouseMotion).relative = at - _mouse_at
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	else:
		event = InputEventMouseButton.new()
		(event as InputEventMouseButton).button_index = MOUSE_BUTTON_LEFT
		(event as InputEventMouseButton).pressed = bool(pressed)
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if bool(pressed) else 0
	_mouse_at = at
	event.position = at
	event.global_position = at
	get_viewport().push_input(event, true)
	await get_tree().process_frame


func _click(at: Vector2) -> void:
	await _mouse(at)
	await _mouse(at, true)
	await _mouse(at, false)


## Утащить файл из «Файлов» в поле письма, снять подсветку и бросить.
func _drag_to(browser: FileBrowser, file: String, zone: AttachZone) -> void:
	var table: FileTable = browser.table()
	var row: TreeItem = table.get_root().get_child(browser.item_names().find(file))
	var from: Vector2 = table.global_position + table.get_item_area_rect(row, 0).position + Vector2(40, 36)
	while table.get_item_at_position(from - table.global_position) != row and from.y > table.global_position.y:
		from.y -= 4.0
	var to: Vector2 = zone.get_global_rect().get_center()
	await _mouse(from)
	await _mouse(from, true)
	for i: int in 6:
		await _mouse(from.lerp(to, (i + 1) / 6.0), null, true)
	await _mouse(to, null, true)
	await _shoot("4_hover", 0.2)
	await _mouse(to, false)
