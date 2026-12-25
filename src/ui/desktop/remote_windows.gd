class_name RemoteWindows
extends RefCounted
## Удалённый сеанс на рабочем столе (docs/tech/desktop-layout.md, «Удалённый сеанс»): окно
## трансляции стола цели, действия мышью в нём, буфер и перетаскивание файлов на свой стол.
##
## Правил здесь нет: действие мышью — команда той же консоли (путь один, правила одни). Если
## команда спросила подтверждение (системный файл), спрашиваем окном, а ответ уходит в консоль.
##
## Вынесено из `Desktop` (технический разбор 16.11.2026).

const APP_ID: String = "remote"
## Новое окно трансляции — доля стола: внутри него чужой рабочий стол, в маленьком «Файлам» тесно.
const SHARE: Vector2 = Vector2(0.55, 0.75)
const LEAST: Vector2 = Vector2(420, 300)

var _desktop: Desktop
var _terminal: Terminal
## Консоль, к которой привязана трансляция: в неё уходят действия мышью.
var _view: TerminalView
var _dialog: DesktopDialog
## Скрытая консоль на случай, когда своё окно игрок закрыл, а трансляция осталась.
var _spare: TerminalView


func _init(desktop: Desktop, terminal: Terminal) -> void:
	_desktop = desktop
	_terminal = terminal


## Подключились к ПК или он спросил пароль: трансляция его стола рядом с консолью. Пароль не
## введён — экран блокировки; ввести можно там или в консоли. Соединение закрылось — окно тоже.
## true — открыто новое окно, false — уже открытое только подняли.
func open(request: Dictionary, view: TerminalView) -> bool:
	var node: String = str(request.get("node", ""))
	var old: DesktopWindow = _desktop.window_of(APP_ID)
	if old != null:
		if str(old.get_meta("node", "")) == node:
			_desktop.focus(old)
			return false
		old.close()
	var address: String = str(request.get("address", ""))
	var window := DesktopWindow.new()
	window.app_id = APP_ID
	window.title = _title(address)
	window.set_meta("node", node)
	window.set_minimum(LEAST)
	window.closed.connect(func(_w: DesktopWindow) -> void:
		# Закрыть трансляцию — отключиться от узла, как в Radmin (вердикт гейта M1, 16.11.2026).
		# Если окно закрылось само из-за dc или обрыва, цели уже нет — второй раз не отключаемся.
		if _terminal.session.target_id() == node:
			# Программа на этом узле обрывается вместе с соединением: итога нет.
			_console().interrupt()
			_console().submit("dc"))
	var session := RemoteSession.new()
	# Трансляция — чужой экран во всё окно, без полей вокруг.
	window.set_flush(true)
	window.body.add_child(session)
	session.reader_closed.connect(_desktop.finish_file)
	_view = view
	session.setup(_terminal, node, address, desktop_of(_terminal.net, node), func(password: String) -> String:
		_console().submit(password)
		return "" if not _terminal.login_pending() else Loc.t("Неверный пароль"), run_command, run_sure)
	_desktop.attach_window(window, (_desktop.windows_area() * SHARE).max(LEAST).round())
	return true


## Консоль для действий мышью: своя, а если её окно закрыли — открытая сейчас или скрытая.
func _console() -> TerminalView:
	if is_instance_valid(_view) and _view != _spare and not _view.is_queued_for_deletion():
		return _view
	var window: DesktopWindow = _desktop.window_of("terminal")
	if window != null:
		_view = window.body.get_child(0) as TerminalView
		if is_instance_valid(_spare):
			_spare.queue_free()
		return _view
	if not is_instance_valid(_spare):
		_spare = TerminalView.new()
		_spare.setup(_terminal)
		_spare.hide()
		_desktop.add_child(_spare)
		_desktop._connect_view(_spare)
	_view = _spare
	return _view


## Выполнить действие мышью как команду консоли. Возвращает последнюю строку ответа — её
## показывают «Файлы» (например, «недостаточно прав»).
func run_command(line: String) -> String:
	var remote: DesktopWindow = _desktop.window_of(APP_ID)
	var session: RemoteSession = remote.body.get_child(0) as RemoteSession if remote != null else null
	# Спрашивает чужой ПК — вопрос внутри трансляции, над его «Файлами».
	var explorer: DesktopWindow = session.window_of("files") if session != null else null
	return _run(line, explorer if explorer != null else remote)


## То же, но «Файлы» уже спросили игрока сами: вопрос консоли («y/n») второй раз не задаём.
func run_sure(line: String) -> String:
	var result: TermResult = _console().submit(line)
	if _terminal.has_question():
		result = _console().submit("y")
	return result.lines[result.lines.size() - 1] if not result.lines.is_empty() else ""


func _run(line: String, near: Node) -> String:
	var was_busy: bool = _terminal.has_job()
	var result: TermResult = _console().submit(line)
	if not was_busy:
		_show_copying(line)
	if _terminal.has_question():
		_dialog = DesktopDialog.ask_command(near if near != null else _desktop, line, _terminal.last_question(),
			func(yes: bool) -> void:
				_answer("y" if yes else "n")
				_show_copying(line))
		return ""
	return result.lines[result.lines.size() - 1] if not result.lines.is_empty() else ""


## Копирование мышью между компьютерами видно там, откуда копируют, а не только в консоли.
func _show_copying(line: String) -> void:
	var words: PackedStringArray = CommandLine.parse(line)
	if words.size() < 3 or not ["put", "get"].has(words[0]) or not CopyWindow.is_worth(_terminal):
		return
	var here: String = Loc.t("этот компьютер")
	var there: String = str(_terminal.net.definition(_terminal.node_id()).get("title", ""))
	var sends: bool = words[0] == "put"
	var window := CopyWindow.new()
	window.setup(_terminal, FsPath.name_of(words[1]),
		"%s, %s" % [here if sends else there, FsPath.parent(words[1])],
		"%s, %s" % [there if sends else here, FsPath.normalize(words[2])],
		func() -> void:
			_console().interrupt())
	_desktop.show_copying(window, _copy_source(sends))


## Окно «Файлы», из которого копируют; его нет (файл взяли со стола) — окно трансляции.
func _copy_source(sends: bool) -> DesktopWindow:
	var remote: DesktopWindow = _desktop.window_of(APP_ID)
	var files: DesktopWindow = _desktop.window_of("files") if sends else (remote.body.get_child(0) as RemoteSession).window_of("files")
	return files if files != null and files.is_visible_in_tree() else remote


func _answer(answer: String) -> void:
	if _terminal.has_question():
		_console().submit(answer)


## Правая кнопка по своему столу: «Вставить» скачивает файл из буфера трансляции (как в RDP:
## скопировал там — вставил здесь). Вырезанный там файл здесь тоже просто копируется.
func show_paste_menu(at_position: Vector2) -> void:
	var menu := PopupMenu.new()
	menu.name = "WallpaperMenu"
	menu.add_item(Loc.t("Вставить"), 0)
	var clip: Dictionary = FileBrowser.clipboard
	menu.set_item_disabled(0, clip.is_empty() or _terminal.session.target_id() != str(clip.get("node", "")))
	menu.id_pressed.connect(func(_id: int) -> void: paste())
	menu.popup_hide.connect(menu.queue_free)
	_desktop.add_child(menu)
	menu.position = Vector2i(_desktop.get_screen_position() + at_position)
	menu.popup()


func paste() -> void:
	if not FileBrowser.clipboard.is_empty():
		drop_file(FileBrowser.clipboard)


## Файл из трансляции брошен на свой стол — скачать к себе, как `get`.
func drop_file(data: Dictionary) -> void:
	if _terminal.session.target_id() != str(data.get("node", "")):
		return
	# Брошенный на стол файл ложится на стол — в папку рабочего стола, а не в «Загрузки».
	_run("get \"%s\" %s/" % [str(data["remote_file"]), Terminal.DESKTOP_DIR], _desktop.window_of(APP_ID))


## Файл из трансляции брошен или вставлен в свои «Файлы» — скачать в открытую там папку.
func fetch_file(data: Dictionary, folder: String) -> String:
	if _terminal.session.target_id() != str(data.get("node", "")):
		return ""
	return _run("get \"%s\" \"%s/\"" % [str(data["remote_file"]), folder.trim_suffix("/")], _desktop.window_of("files"))


## После каждой команды окно сверяется с консолью: вошли — стол цели, отменили вход или
## отключились — окно закрыто, файлы поменялись — список перечитан.
func sync() -> void:
	# На вопрос ответили в консоли — окошко уже ни о чём не спрашивает.
	if is_instance_valid(_dialog) and not _terminal.has_question():
		_dialog.answer(false)
	var window: DesktopWindow = _desktop.window_of(APP_ID)
	if window == null or _terminal.login_pending():
		return
	var node: String = str(window.get_meta("node", ""))
	var inside: bool = _terminal.session.has_connection() and _terminal.session.target_id() == node
	if not inside:
		window.close()
		return
	# Вошли или подняли права — в шапке и на панели задач другой пользователь.
	window.title = _title("")
	var session: RemoteSession = window.body.get_child(0) as RemoteSession
	if session.is_locked():
		session.unlock()
	else:
		session.refresh()


## Пока пароль не введён — только адрес, дальше пользователь и адрес, как в приглашении консоли.
func _title(address: String) -> String:
	return Loc.t("Удалённый сеанс - %s") % (_terminal.who() if _terminal.is_remote() else address)


## Стол цели из данных узла (`desktop`): имя пользователя (заказ может дать своё), обои, иконки и
## сдвиг местного времени в минутах. Чего нет — по умолчанию.
## Это данные для интерфейса, поэтому они читаются здесь, а не в сети.
static func desktop_of(net: Network, node_id: String) -> Dictionary:
	var def: Dictionary = net.definition(node_id).get("desktop", {}) as Dictionary
	return {
		"user": net.access.login_user(node_id),
		"title": str(net.definition(node_id).get("title", "")),
		"wallpaper": str(def.get("wallpaper", "#24476b")),
		"apps": (def.get("apps", ["files"]) as Array).duplicate(),
		"time_shift": net.time_shift(node_id),
	}

