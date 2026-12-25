extends "res://test/integration/desktop_fixture.gd"
## Удалённый сеанс на столе: пароль после взлома, экран блокировки, вход в окне и в консоли,
## проводник с меню, буфер и перетаскивание (docs/tech/desktop-layout.md, «Удалённый сеанс»).

# --- Пароль после перехвата и окно входа ------------------------------------------

func test_login_window_opens_and_lets_in_with_the_password() -> void:
	Clock.set_time(1, 12 * 60)
	GameState.set_var(Terminal.VAR_OS, Terminal.OS_HACKER)
	GameState.set_flag(Programs.flag_for("passhound"))
	var scene: PackedScene = load(Screens.DESKTOP) as PackedScene
	var desktop: Desktop = scene.instantiate() as Desktop
	add_child_autofree(desktop)
	await wait_frames(2)
	var view: TerminalView = desktop.open_app("terminal").body.get_child(0) as TerminalView
	for line: String in ["scan", "connect 10.0.0.1", "scan", "dc", "connect 10.0.0.7", "passhound 22"]:
		view.submit(line)
	var dialog: PuzzleDialog = desktop.find_children("*", "PuzzleDialog", true, false)[0] as PuzzleDialog
	var panel: DumpPanel = dialog.panel as DumpPanel
	var word: String = ""
	while not panel.is_done():
		var spot: Vector2i = _dump_spot(panel)
		if spot.x < 0:
			panel.step()
		else:
			panel.click(spot.x, spot.y)
	var note: String = (panel.find_children("*", "Label", true, false).filter(
		func(l: Node) -> bool: return (l as Label).text.begins_with("Хэш собран"))[0] as Label).text
	assert_string_contains(note, "Пароль:", "пароль крупно в окне взлома")
	word = note.get_slice("Пароль: ", 1).to_lower()
	(panel.get_children().filter(func(c: Node) -> bool: return c is Button).back() as Button).pressed.emit()
	await wait_frames(2)

	var login: DesktopWindow = desktop.window_of("remote")
	assert_not_null(login, "открылась трансляция")
	var form: LoginForm = (login.body.get_child(0) as RemoteSession).lock_form()
	assert_not_null(form, "сначала экран блокировки")
	assert_eq(form.user_text(), "student", "имя уже на экране")
	form.field().text = "неверно"
	form.try_login()
	assert_eq(form.note_text(), "Неверный пароль")
	form.field().text = word
	form.try_login()
	await wait_frames(2)
	assert_true(desktop.terminal.session.has_connection(), "вошли через окно")
	assert_string_contains(view.output_text(), "вход выполнен", "консоль тоже вошла")
	assert_false(view.output_text().contains(word), "пароль, набранный в окне, не печатается в консоли")
	var remote: DesktopWindow = desktop.window_of("remote")
	assert_not_null(remote, "трансляция осталась")
	assert_false((remote.body.get_child(0) as RemoteSession).is_locked(), "экран блокировки снят — виден стол цели")


func _desktop_at_the_training_password() -> Array:
	# Стол, учебный ПК взломан, сервер спрашивает пароль. Возвращает [стол, консоль, слово].
	Clock.set_time(1, 12 * 60)
	GameState.set_var(Terminal.VAR_OS, Terminal.OS_HACKER)
	GameState.set_flag(Programs.flag_for("passhound"))
	var scene: PackedScene = load(Screens.DESKTOP) as PackedScene
	var desktop: Desktop = scene.instantiate() as Desktop
	add_child_autofree(desktop)
	await wait_frames(2)
	var view: TerminalView = desktop.open_app("terminal").body.get_child(0) as TerminalView
	for line: String in ["scan", "connect 10.0.0.1", "scan", "dc", "connect 10.0.0.7", "passhound 22"]:
		view.submit(line)
	var word: String = ""
	var dialog: PuzzleDialog = desktop.find_children("*", "PuzzleDialog", true, false)[0] as PuzzleDialog
	var panel: DumpPanel = dialog.panel as DumpPanel
	word = panel._password
	while not panel.is_done():
		var spot: Vector2i = _dump_spot(panel)
		if spot.x < 0:
			panel.step()
		else:
			panel.click(spot.x, spot.y)
	(panel.get_children().filter(func(c: Node) -> bool: return c is Button).back() as Button).pressed.emit()
	await wait_frames(2)
	return [desktop, view, word]


func test_password_typed_in_the_console_also_unlocks_the_session() -> void:
	var setup: Array = await _desktop_at_the_training_password()
	var desktop: Desktop = setup[0] as Desktop
	var view: TerminalView = setup[1] as TerminalView
	var session: RemoteSession = desktop.window_of("remote").body.get_child(0) as RemoteSession
	assert_true(session.is_locked())
	view.submit(str(setup[2]))
	await wait_frames(2)
	assert_false(session.is_locked(), "вошли в консоли — трансляция тоже вошла")


func test_explorer_opens_inside_the_session_and_closes_with_it() -> void:
	var setup: Array = await _desktop_at_the_training_password()
	var desktop: Desktop = setup[0] as Desktop
	var view: TerminalView = setup[1] as TerminalView
	view.submit(str(setup[2]))
	await wait_frames(2)
	var session: RemoteSession = desktop.window_of("remote").body.get_child(0) as RemoteSession
	var explorer: DesktopWindow = session.open_app("files")
	var browser: FileBrowser = explorer.body.get_child(0) as FileBrowser
	assert_true(browser.item_names().has("home/"), "видны каталоги узла")
	browser.open_item(browser.item_names().find("home/"))
	assert_eq(browser.path, "/home")
	assert_same(session.open_app("files"), explorer, "второй раз — то же окно")
	view.submit("dc")
	await wait_frames(2)
	assert_null(desktop.window_of("remote"), "соединение закрыто — трансляция закрылась")


func test_router_has_no_graphical_session() -> void:
	GameState.set_var(Terminal.VAR_OS, Terminal.OS_HACKER)
	var scene: PackedScene = load(Screens.DESKTOP) as PackedScene
	var desktop: Desktop = scene.instantiate() as Desktop
	add_child_autofree(desktop)
	await wait_frames(2)
	var view: TerminalView = desktop.open_app("terminal").body.get_child(0) as TerminalView
	view.submit("scan")
	view.submit("connect 10.0.0.1")
	await wait_frames(2)
	assert_true(desktop.terminal.session.has_connection())
	assert_null(desktop.window_of("remote"), "у роутера стола нет — только консоль")


func test_entry_by_a_client_login_opens_the_desktop_unlocked() -> void:
	# Заказ дал логин: пароль не спрашивают, трансляция сразу показывает стол.
	Effects.apply({"reveal_node": {"node": "node_training_pc", "open": ["svc_login"]}})
	var scene: PackedScene = load(Screens.DESKTOP) as PackedScene
	var desktop: Desktop = scene.instantiate() as Desktop
	add_child_autofree(desktop)
	await wait_frames(2)
	var view: TerminalView = desktop.open_app("terminal").body.get_child(0) as TerminalView
	view.submit("connect 10.0.0.7")
	await wait_frames(2)
	var remote: DesktopWindow = desktop.window_of("remote")
	assert_not_null(remote)
	assert_false((remote.body.get_child(0) as RemoteSession).is_locked())


func test_entry_with_a_password_from_the_order() -> void:
	GameState.set_var("pc.os", "hacker")
	Effects.apply({"reveal_node": {"node": "node_training_pc", "open": ["svc_login"], "user": "dana", "password": "harbor27"}})
	var desktop: Desktop = (load(Screens.DESKTOP) as PackedScene).instantiate() as Desktop
	add_child_autofree(desktop)
	await wait_frames(2)
	var view: TerminalView = desktop.open_app("terminal").body.get_child(0) as TerminalView
	view.submit("connect 10.0.0.7")
	await wait_frames(2)
	var session: RemoteSession = desktop.window_of("remote").body.get_child(0) as RemoteSession
	var form: LoginForm = session.lock_form()
	assert_not_null(form, "экран блокировки")
	assert_eq(form.user_text(), "dana", "имя из заказа уже на экране")
	assert_true(desktop.window_of("remote").is_focused, "экран входа над картой сети")
	form.try_login()
	assert_eq(form.note_text(), "", "пустое поле не отправляем")
	form.field().text = "harbor72"
	form.try_login()
	assert_eq(form.note_text(), "Неверный пароль")
	assert_true(session.is_locked())
	form.field().text = "harbor27"
	form.try_login()
	await wait_frames(2)
	assert_false(session.is_locked(), "виден стол цели")
	assert_false(view.output_text().contains("harbor"), "пароль в консоли не печатается")


func test_remote_clocks_show_the_local_time_of_the_node() -> void:
	Clock.set_time(1, 20 * 60 + 14)  # минуту стоит connect
	Effects.apply({"reveal_node": {"node": "node_training_pc", "open": ["svc_login"], "user": "dana", "password": "harbor27"}})
	var desktop: Desktop = (load(Screens.DESKTOP) as PackedScene).instantiate() as Desktop
	add_child_autofree(desktop)
	await wait_frames(2)
	var view: TerminalView = desktop.open_app("terminal").body.get_child(0) as TerminalView
	var def: Dictionary = desktop.terminal.net.definition("node_training_pc")
	def["time_shift"] = 10.5
	view.submit("connect 10.0.0.7")
	def.erase("time_shift")
	await wait_frames(2)
	var session: RemoteSession = desktop.window_of("remote").body.get_child(0) as RemoteSession
	assert_eq(session.lock_form().clock_text(), "06:45, %s" % Clock.format_date(2), "там уже завтрашнее утро")
	Clock.advance(20)
	assert_eq(session.lock_form().clock_text(), "07:05, %s" % Clock.format_date(2), "часы идут")
	session.lock_form().field().text = "harbor27"
	session.lock_form().try_login()
	assert_string_contains(session.clock_text(), "%s  07:0" % Clock.format_date(2))


# --- Проводник в трансляции: меню как в Windows ------------------------------------

## `screen` — размер экрана; без него экран прогона, а он крошечный.
func _explorer_in_home(screen: Vector2i = Vector2i.ZERO) -> Array:
	# Учебный ПК по логину от заказчика, трансляция, проводник в /home. [стол, проводник].
	Effects.apply({"reveal_node": {"node": "node_training_pc", "open": ["svc_login"]}})
	FileBrowser.clipboard = {}
	var scene: PackedScene = load(Screens.DESKTOP) as PackedScene
	var desktop: Desktop = scene.instantiate() as Desktop
	if screen == Vector2i.ZERO:
		add_child_autofree(desktop)
	else:
		var view_port := SubViewport.new()
		view_port.size = screen
		add_child_autofree(view_port)
		view_port.add_child(desktop)
	await wait_frames(2)
	var view: TerminalView = desktop.open_app("terminal").body.get_child(0) as TerminalView
	view.submit("connect 10.0.0.7")
	await wait_frames(2)
	var session: RemoteSession = desktop.window_of("remote").body.get_child(0) as RemoteSession
	var browser: FileBrowser = session.open_app("files").body.get_child(0) as FileBrowser
	browser.open_item(browser.item_names().find("home/"))
	return [desktop, browser, session]


func _row(browser: FileBrowser, name: String) -> int:
	return browser.item_names().find(name)


func test_guest_cannot_delete_from_the_explorer() -> void:
	var setup: Array = await _explorer_in_home()
	var desktop: Desktop = setup[0] as Desktop
	var browser: FileBrowser = setup[1] as FileBrowser
	browser.act(_row(browser, "spisok_pokupok.txt"), FileBrowser.MENU_DELETE)
	((desktop.find_child("DesktopDialog", true, false) as DesktopDialog).find_child("Yes", true, false) as Button).pressed.emit()
	assert_string_contains(browser.status_text(), "доступ запрещён")
	assert_true(Filesystem.for_node("node_training_pc").has_file("/home/spisok_pokupok.txt"))


func test_admin_renames_cuts_pastes_and_deletes() -> void:
	var setup: Array = await _explorer_in_home()
	var desktop: Desktop = setup[0] as Desktop
	var browser: FileBrowser = setup[1] as FileBrowser
	desktop.terminal.session.grant_admin()
	var fs: Filesystem = Filesystem.for_node("node_training_pc")
	browser.rename(_row(browser, "spisok_pokupok.txt"), "novoe.txt")
	assert_true(fs.has_file("/home/novoe.txt"), "переименован")
	browser.act(_row(browser, "novoe.txt"), FileBrowser.MENU_CUT)
	browser.path = "/prog"
	browser.refresh()
	browser.paste()
	assert_true(fs.has_file("/prog/novoe.txt"), "вырезан и вставлен в другую папку")
	browser.act(_row(browser, "novoe.txt"), FileBrowser.MENU_DELETE)
	assert_true(fs.has_file("/prog/novoe.txt"), "сначала вопрос, как в своих «Файлах»")
	((desktop.find_child("DesktopDialog", true, false) as DesktopDialog).find_child("Yes", true, false) as Button).pressed.emit()
	assert_false(fs.has_file("/prog/novoe.txt"), "удалён")
	assert_string_contains((desktop.find_children("*", "TerminalView", true, false)[0] as TerminalView).output_text(),
		"rm", "действия мышью видны в консоли")


func test_copy_in_the_session_and_paste_on_own_desktop_downloads() -> void:
	var setup: Array = await _explorer_in_home()
	var desktop: Desktop = setup[0] as Desktop
	var browser: FileBrowser = setup[1] as FileBrowser
	browser.act(_row(browser, "spisok_pokupok.txt"), FileBrowser.MENU_COPY)
	desktop.paste_to_own_desktop()
	assert_true(desktop.terminal.home_fs().has_file(Terminal.DESKTOP_DIR + "/spisok_pokupok.txt"), "вставлен на свой стол — лежит в папке стола")


## «Файлы» на своём и чужом ПК — одна программа: имя, меню и копирование в обе стороны.
func test_files_are_the_same_program_on_both_pcs() -> void:
	var setup: Array = await _explorer_in_home()
	var desktop: Desktop = setup[0] as Desktop
	var remote: FileBrowser = setup[1] as FileBrowser
	var session: RemoteSession = setup[2] as RemoteSession
	desktop.open_files("/home")
	var own: DesktopWindow = desktop.window_of("files")
	var home: FileBrowser = (own.body.get_child(0) as HomeFiles).browser
	assert_eq(session.window_of("files").title, own.title)
	assert_eq(session.window_of("files").icon_id, own.icon_id)
	remote.act(_row(remote, "spisok_pokupok.txt"), FileBrowser.MENU_COPY)
	assert_true(home._can_paste())
	home.paste()
	assert_true(desktop.terminal.home_fs().has_file("/home/spisok_pokupok.txt"), "вставлен в открытую папку")
	home.path = "/home/mail"
	assert_true(home.can_receive(remote.drag_data(_row(remote, "spisok_pokupok.txt"))), "и перетащить можно")
	desktop.terminal.execute("dc")
	assert_false(home._can_paste(), "без соединения вставлять нечего")


func test_dragging_a_file_onto_own_desktop_downloads_it() -> void:
	var setup: Array = await _explorer_in_home()
	var desktop: Desktop = setup[0] as Desktop
	var browser: FileBrowser = setup[1] as FileBrowser
	var data: Variant = browser.drag_data(_row(browser, "spisok_pokupok.txt"))
	var zone: DesktopDropZone = desktop.find_child("Wallpaper", true, false) as DesktopDropZone
	assert_true(zone._can_drop_data(Vector2.ZERO, data))
	zone._drop_data(Vector2.ZERO, data)
	assert_true(desktop.terminal.home_fs().has_file(Terminal.DESKTOP_DIR + "/spisok_pokupok.txt"), "брошен на стол — лёг на стол")


func test_files_window_stays_on_own_pc_during_session() -> void:
	var setup: Array = await _explorer_in_home()
	var desktop: Desktop = setup[0] as Desktop
	var own: Filesystem = desktop.terminal.home_fs()
	own.put_file("/home/spisok_pokupok.txt", {"text": "мой"})
	GameState.set_filesystem_state(Network.HOME_ID, own.to_dict())
	var result: TermResult = desktop.terminal.execute_local("rm /home/spisok_pokupok.txt")
	assert_true(result.lines.size() >= 0)
	assert_false(desktop.terminal.home_fs().has_file("/home/spisok_pokupok.txt"), "удалён свой файл")
	assert_true(Filesystem.for_node("node_training_pc").has_file("/home/spisok_pokupok.txt"), "чужой с тем же путём цел")
	assert_true(desktop.terminal.is_remote(), "сеанс с узлом не прервался")


func test_open_shows_the_file_in_a_notepad() -> void:
	var setup: Array = await _explorer_in_home()
	var browser: FileBrowser = setup[1] as FileBrowser
	var session: RemoteSession = setup[2] as RemoteSession
	browser.act(_row(browser, "spisok_pokupok.txt"), FileBrowser.MENU_OPEN)
	var viewer: DesktopWindow = null
	for window: DesktopWindow in session.app_windows():
		if window.app_id == "viewer":
			viewer = window
	assert_not_null(viewer, "открылся «Блокнот»")
	var expected: String = str(Filesystem.for_node("node_training_pc").file_data("/home/spisok_pokupok.txt").get("text", ""))
	assert_eq((viewer.body.get_child(0) as TextEdit).text, expected)


func test_closing_the_remote_window_disconnects() -> void:
	# Баг вердикта гейта M1: окно трансляции закрыли, а консоль осталась подключённой к узлу.
	var setup: Array = await _explorer_in_home()
	var desktop: Desktop = setup[0] as Desktop
	assert_true(desktop.terminal.session.has_connection())
	desktop.window_of("remote").close()
	await wait_frames(2)
	assert_false(desktop.terminal.session.has_connection(), "закрыть трансляцию = отключиться")
	assert_true(desktop.terminal.session.target_id().is_empty(), "и у двери тоже не стоим")


## Консоль закрыли, трансляция осталась: действия мышью и отключение работают без неё.
func test_remote_window_works_without_the_console() -> void:
	var setup: Array = await _explorer_in_home()
	var desktop: Desktop = setup[0] as Desktop
	var browser: FileBrowser = setup[1] as FileBrowser
	desktop.terminal.session.grant_admin()
	desktop.window_of("terminal").close()
	await wait_frames(2)
	browser.rename(_row(browser, "spisok_pokupok.txt"), "novoe.txt")
	assert_true(Filesystem.for_node("node_training_pc").has_file("/home/novoe.txt"), "переименован без консоли")
	# Новая консоль открыта: команды мыши видны в ней.
	var view: TerminalView = desktop.open_app("terminal").body.get_child(0) as TerminalView
	browser.rename(_row(browser, "novoe.txt"), "tretie.txt")
	assert_string_contains(view.output_text(), "tretie.txt")
	desktop.window_of("terminal").close()
	await wait_frames(2)
	desktop.window_of("remote").close()
	await wait_frames(2)
	assert_false(desktop.terminal.session.has_connection(), "закрыть трансляцию = отключиться")


func test_closing_the_remote_window_mid_program_disconnects() -> void:
	# Терминал занят программой (ISS-006), но закрыть трансляцию — всё равно отключиться:
	# программа обрывается вместе с соединением.
	var setup: Array = await _explorer_in_home()
	var desktop: Desktop = setup[0] as Desktop
	GameState.set_var(Terminal.VAR_OS, Terminal.OS_HACKER)
	for id: String in Programs.ids():
		GameState.set_flag(Programs.flag_for(id))
	Clock.configure({"real_seconds_per_minute": 4, "program_speedup": 3, "program_min_minutes": 2})
	Clock.start()
	desktop.terminal.execute("rootstep")
	assert_true(desktop.terminal.has_job())
	desktop.window_of("remote").close()
	await wait_frames(2)
	Clock.stop()
	Clock.reload_config()
	assert_false(desktop.terminal.has_job(), "программы нет")
	assert_false(desktop.terminal.session.has_connection(), "закрыть трансляцию = отключиться")


# --- Свой файл — на чужой ПК мышью (12.12.2026) -------------------------------------

func _admin_explorer() -> Array:
	Effects.apply({"reveal_node": {"node": "node_training_pc", "open": ["svc_login"], "admin": true}})
	return await _explorer_in_home()


func test_dropping_own_file_into_remote_explorer_puts_it() -> void:
	var setup: Array = await _admin_explorer()
	var desktop: Desktop = setup[0] as Desktop
	var browser: FileBrowser = setup[1] as FileBrowser
	desktop.terminal.home_fs().put_file(Terminal.DESKTOP_DIR + "/programma.exe", {"size_kb": 10})
	var data: Dictionary = {"remote_file": Terminal.DESKTOP_DIR + "/programma.exe", "node": Network.HOME_ID}
	assert_true(browser.can_receive(data), "свой файл можно бросить в проводник чужого ПК")
	browser.receive(data)
	assert_true(Filesystem.for_node("node_training_pc").has_file("/home/programma.exe"), "лёг в текущую папку узла")


func test_copy_at_home_and_paste_in_remote_explorer() -> void:
	var setup: Array = await _admin_explorer()
	var desktop: Desktop = setup[0] as Desktop
	var browser: FileBrowser = setup[1] as FileBrowser
	desktop.terminal.home_fs().put_file("/home/instrukciya.txt", {"text": "x"})
	var home: FileBrowser = FileBrowser.new()
	home.run_command = func(_line: String) -> String: return ""
	home.setup(desktop.terminal, Network.HOME_ID)
	home.path = "/home"
	add_child_autofree(home)
	home.refresh()
	home.act(home.item_names().find("instrukciya.txt"), FileBrowser.MENU_COPY)
	assert_true(browser._can_paste(), "в проводнике чужого ПК «Вставить» доступно")
	browser.paste()
	assert_true(Filesystem.for_node("node_training_pc").has_file("/home/instrukciya.txt"))


func test_guest_cannot_put_by_mouse() -> void:
	var setup: Array = await _explorer_in_home()
	var desktop: Desktop = setup[0] as Desktop
	var browser: FileBrowser = setup[1] as FileBrowser
	desktop.terminal.home_fs().put_file("/home/x.txt", {"text": "x"})
	browser.receive({"remote_file": "/home/x.txt", "node": Network.HOME_ID})
	assert_string_contains(browser.status_text(), "доступ запрещён", "те же права, что у put")
	assert_false(Filesystem.for_node("node_training_pc").has_file("/home/x.txt"))


func test_copy_and_paste_inside_the_node_makes_a_copy() -> void:
	var setup: Array = await _admin_explorer()
	var browser: FileBrowser = setup[1] as FileBrowser
	var node_fs: Filesystem = Filesystem.for_node("node_training_pc")
	node_fs.put_file("/home/arhiv/.keep", {"text": ""})
	GameState.set_filesystem_state("node_training_pc", node_fs.to_dict())
	browser.refresh()
	browser.act(_row(browser, "spisok_pokupok.txt"), FileBrowser.MENU_COPY)
	browser.open_item(_row(browser, "arhiv/"))
	assert_true(browser._can_paste())
	browser.paste()
	assert_true(Filesystem.for_node("node_training_pc").has_file("/home/arhiv/spisok_pokupok.txt"), "копия на узле (cp)")
	assert_true(Filesystem.for_node("node_training_pc").has_file("/home/spisok_pokupok.txt"), "исходный на месте")


# --- Размер окна и вопросы внутри трансляции (багрепорты 25.12.2026) ------------------

## Окно трансляции — больше половины стола, у правого края, консоль видна; проводник показывает 10 строк.
func test_remote_window_is_roomy_and_leaves_the_console_visible(
	screen: Vector2i = use_parameters([Vector2i(1920, 1080), Vector2i(2048, 1152)])
) -> void:
	DesktopWindow.animate = false
	var setup: Array = await _explorer_in_home(screen)
	DesktopWindow.animate = true
	var desktop: Desktop = setup[0] as Desktop
	var session: RemoteSession = setup[2] as RemoteSession
	var area: Vector2 = desktop.windows_area()
	var remote: DesktopWindow = desktop.window_of("remote")
	assert_almost_eq(remote.size.x, area.x * 0.55, 1.0)
	assert_almost_eq(remote.size.y, area.y * 0.75, 1.0)
	assert_almost_eq(remote.position.x + remote.size.x, area.x - HackWidgets.GAP, 1.0)
	assert_lte(remote.position.y + remote.size.y, area.y)
	var console: DesktopWindow = desktop.window_of("terminal")
	assert_lte(console.position.x + console.size.x, remote.position.x, "консоль не закрыта")
	var explorer: DesktopWindow = session.window_of("files")
	assert_gt(explorer.size.x * explorer.size.y, session.size.x * session.size.y * 0.6, "проводник занимает большую часть")
	var table: FileTable = (setup[1] as FileBrowser).table()
	await wait_process_frames(2)
	assert_gte(table.size.y / table.get_item_area_rect(table.get_root().get_child(0)).size.y, 11.0,
		"заголовок и десять строк без прокрутки")


## Трансляцию растянули, развернули, ужали: окна внутри держат свою долю и не теряются.
func test_windows_inside_follow_the_session_size() -> void:
	DesktopWindow.animate = false
	var setup: Array = await _explorer_in_home(Vector2i(1920, 1080))
	var remote: DesktopWindow = (setup[0] as Desktop).window_of("remote")
	var session: RemoteSession = setup[2] as RemoteSession
	var explorer: DesktopWindow = session.window_of("files")
	var layer: Control = explorer.get_parent() as Control
	var share: Vector2 = explorer.size / layer.size
	remote.toggle_maximize()
	await wait_process_frames(2)
	assert_almost_eq((explorer.size / layer.size).x, share.x, 0.01)
	assert_almost_eq((explorer.size / layer.size).y, share.y, 0.01)
	remote.toggle_maximize()
	remote.size = remote.minimum_window_size
	await wait_process_frames(2)
	assert_true(Rect2(Vector2.ZERO, layer.size).intersects(Rect2(explorer.position, explorer.size)))
	assert_lt(explorer.position.x, layer.size.x - WindowRules.GRAB_MARGIN + 1.0, "за шапку можно взяться")
	explorer.toggle_maximize()
	remote.size = Vector2(700, 500)
	await wait_process_frames(2)
	assert_eq(explorer.size, layer.size, "развёрнутый остаётся развёрнутым")
	DesktopWindow.animate = true


## Текст открытого файла — в «Блокноте»; внизу проводника только его собственные сообщения.
func test_opened_file_text_does_not_leak_into_the_status_line() -> void:
	var setup: Array = await _explorer_in_home()
	var browser: FileBrowser = setup[1] as FileBrowser
	browser.act(_row(browser, "spisok_pokupok.txt"), FileBrowser.MENU_COPY)
	assert_string_contains(browser.status_text(), "скопировано")
	browser.act(_row(browser, "spisok_pokupok.txt"), FileBrowser.MENU_OPEN)
	assert_eq(browser.status_text(), "")


## Поиск на чужом ПК: гость не видит закрытого, а найденный файл — обычная строка, с ним работает то же меню.
func test_search_respects_rights_and_its_rows_are_files() -> void:
	var setup: Array = await _explorer_in_home()
	var desktop: Desktop = setup[0] as Desktop
	var browser: FileBrowser = setup[1] as FileBrowser
	browser.open_folder("/")
	browser.search("server")
	assert_eq(browser.item_names().size(), 0, "x-server.sys лежит в закрытой папке")
	assert_true(browser.folders().has_folder("/sys"), "сама папка видна, но закрыта")
	assert_false(browser.folders().item_of("/sys").is_selectable(0))
	desktop.terminal.session.grant_admin()
	browser.refresh()
	assert_eq(Array(browser.item_names()), ["x-server.sys"], "администратору видно")
	browser.search("spisok")
	browser.act(0, FileBrowser.MENU_DELETE)
	((desktop.find_child("DesktopDialog", true, false) as DesktopDialog).find_child("Yes", true, false) as Button).pressed.emit()
	assert_false(Filesystem.for_node("node_training_pc").has_file("/home/spisok_pokupok.txt"))
	assert_eq(browser.item_names().size(), 0, "удалённый ушёл из найденного")


## Системный файл чужого ПК: вопрос внутри трансляции, в теме того ПК, и задаётся один раз.
func test_question_of_the_remote_pc_is_inside_the_session() -> void:
	var setup: Array = await _admin_explorer()
	var desktop: Desktop = setup[0] as Desktop
	var browser: FileBrowser = setup[1] as FileBrowser
	var session: RemoteSession = setup[2] as RemoteSession
	browser.path = "/sys"
	browser.refresh()
	var row: int = range(browser.item_names().size()).filter(func(i: int) -> bool: return not browser.file_at(i).is_empty())[0]
	var file: String = str(browser.file_at(row)["path"])
	browser.act(row, FileBrowser.MENU_DELETE)
	var dialog: DesktopDialog = session.find_children("*", "DesktopDialog", true, false)[0] as DesktopDialog
	assert_eq(dialog.text(), "Вы действительно хотите удалить системный файл %s?" % FsPath.name_of(file))
	assert_eq(dialog.window.theme_id, RemoteSession.TARGET_THEME)
	(dialog.find_child("No", true, false) as Button).pressed.emit()
	await wait_process_frames(2)
	assert_false(is_instance_valid(dialog))
	assert_false(desktop.terminal.has_question())
	assert_true(Filesystem.for_node("node_training_pc").has_file(file))
	browser.act(row, FileBrowser.MENU_DELETE)
	dialog = session.find_children("*", "DesktopDialog", true, false)[0] as DesktopDialog
	(dialog.find_child("Yes", true, false) as Button).pressed.emit()
	assert_false(Filesystem.for_node("node_training_pc").has_file(file))


## Под кем вошёл — в шапке и на панели задач, что за компьютер — внизу трансляции.
func test_title_tells_who_is_logged_in() -> void:
	var setup: Array = await _explorer_in_home()
	var desktop: Desktop = setup[0] as Desktop
	var window: DesktopWindow = desktop.window_of("remote")
	var user: String = desktop.terminal.net.access.login_user("node_training_pc")
	assert_eq(window.title, "Удалённый сеанс - %s@10.0.0.7" % user)
	var node_title: String = str(desktop.terminal.net.definition("node_training_pc")["title"])
	assert_eq((window.find_child("NodeTitle", true, false) as Label).text.strip_edges(), node_title)
	desktop.terminal.session.grant_admin()
	desktop.terminal.net.access.grant_root("node_training_pc", desktop.terminal.now())
	(desktop.find_children("*", "TerminalView", true, false)[0] as TerminalView).submit("pwd")
	assert_eq(window.title, "Удалённый сеанс - root@10.0.0.7")
	assert_true(desktop.terminal.prompt().begins_with("root@10.0.0.7:"))
	assert_true(desktop.terminal.prompt().ends_with("# "))


# --- Окно копирования ---------------------------------------------------------------

## Начать копирование программы на чужой ПК с идущими часами: [стол, «Файлы» чужого ПК, окно хода].
func _start_copying() -> Array:
	var setup: Array = await _explorer_in_home()
	var desktop: Desktop = setup[0] as Desktop
	Filesystem.for_node(Network.HOME_ID).put_file("/home/mail/big.exe", {"size_kb": 4200})
	desktop.terminal.session.grant_admin()
	desktop.open_files("/home/mail")
	var there: FileBrowser = setup[1] as FileBrowser
	there.open_folder("/home")
	Clock.running = true
	there.receive({"remote_file": "/home/mail/big.exe", "node": Network.HOME_ID})
	return [desktop, there, desktop.find_child("CopyWindow", true, false)]


func test_copy_window_shows_the_way_and_closes_itself() -> void:
	var setup: Array = await _start_copying()
	var desktop: Desktop = setup[0] as Desktop
	var window: CopyWindow = setup[2] as CopyWindow
	assert_not_null(window)
	assert_eq((window.find_child("File", true, false) as Label).text, "big.exe")
	assert_string_contains((window.find_child("From", true, false) as Label).text, "/home/mail")
	assert_string_contains((window.find_child("To", true, false) as Label).text, "/home")
	Clock.tick(60.0)
	Clock.running = false
	await wait_seconds(0.5)
	assert_true(Filesystem.for_node("node_training_pc").has_file("/home/big.exe"))
	assert_null(desktop.find_child("CopyWindow", true, false), "закончило — ушло")


func test_cancelled_copy_leaves_no_file() -> void:
	var setup: Array = await _start_copying()
	var desktop: Desktop = setup[0] as Desktop
	((setup[2] as CopyWindow).find_child("Cancel", true, false) as Button).pressed.emit()
	assert_false(desktop.terminal.has_job())
	Clock.tick(60.0)
	Clock.running = false
	await wait_seconds(0.5)
	assert_false(Filesystem.for_node("node_training_pc").has_file("/home/big.exe"))
	assert_true(desktop.terminal.session.has_connection(), "связь осталась")
	assert_null(desktop.find_child("CopyWindow", true, false))


func test_copying_survives_closed_files_but_not_a_lost_connection() -> void:
	var setup: Array = await _start_copying()
	var desktop: Desktop = setup[0] as Desktop
	var window: CopyWindow = setup[2] as CopyWindow
	desktop.window_of("files").close()
	await wait_process_frames(2)
	assert_true(desktop.terminal.has_job(), "закрыли «Файлы» — копирование идёт")
	desktop.window_of("remote").close()
	Clock.running = false
	await wait_process_frames(3)
	assert_false(desktop.terminal.has_job())
	var note: Label = window.find_child("Note", true, false) as Label
	assert_true(note.visible, "обрыв виден")
	(window.find_child("Cancel", true, false) as Button).pressed.emit()
	await wait_seconds(0.5)
	assert_null(desktop.find_child("CopyWindow", true, false))
