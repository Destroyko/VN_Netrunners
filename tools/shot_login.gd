extends Node
## Вход по учётной записи из заказа в окне игры: ПК (экран входа), ПК в другом поясе, сервер (консоль).
##   godot --path . res://tools/shot_login.tscn
## Нужен режим с окном. Доступ даёт консоль F1, пароли копируются из access.txt клавишами Ctrl+C /
## Ctrl+V. PNG в tools/out/login_<шаг>.png.

const ACCESS: String = "Дана\nадрес: 10.0.0.7\nимя: dana\nпароль: harbor27\n\nСервер\nадрес: 203.0.113.31\nимя: backup\nпароль: maple614\n"

var _desktop: Desktop
var _view: TerminalView
var _editor: TextEdit


func _ready() -> void:
	# Буфер обмена у системы один: вернём, что в нём было.
	var clipboard: String = DisplayServer.clipboard_get()
	get_tree().root.size = Vector2i(1920, 1080)
	DesktopWindow.animate = false
	GameStart.begin()
	GameState.set_var("pc.os", "normal")
	_desktop = (load(Screens.DESKTOP) as PackedScene).instantiate() as Desktop
	add_child(_desktop)
	await get_tree().process_frame
	DialogueManager.clear()
	await get_tree().process_frame

	print(DebugCommands.run('effect {"reveal_node": {"node": "node_training_pc", "open": ["svc_login"], "user": "dana", "password": "harbor27"}}'))
	print(DebugCommands.run('effect {"reveal_node": {"node": "node_job3_server", "open": ["svc_login"], "user": "backup", "password": "maple614", "admin": true}}'))

	Filesystem.for_node(Network.HOME_ID).put_file("/home/mail/access.txt", {"text": ACCESS})
	var terminal_window: DesktopWindow = _desktop.open_app("terminal") as DesktopWindow
	_view = terminal_window.body.get_child(0) as TerminalView
	_view.submit("edit /home/mail/access.txt")
	await get_tree().process_frame
	_editor = _desktop.find_children("*", "FileEditor", true, false)[0].find_child("Text", true, false) as TextEdit
	var node: Node = _editor
	while not node is DesktopWindow:
		node = node.get_parent()
	(node as DesktopWindow).position = Vector2(300, 440)
	(node as DesktopWindow).size = Vector2(560, 230)

	_view.submit("connect 10.0.0.7")
	await get_tree().process_frame
	var remote: DesktopWindow = _desktop.window_of("remote")
	var form: LoginForm = (remote.body.get_child(0) as RemoteSession).lock_form()
	await _shoot("1_pc_lock")
	await _copy_paste("harbor27", form.field())
	await _shoot("2_pc_filled")
	form.field().clear()
	await _copy_paste("dana", form.field())
	await _press(KEY_ENTER)
	await _shoot("3_pc_wrong")
	remote.size = remote.minimum_window_size
	await _shoot("3_pc_small")
	remote.size = Vector2(420, 400)
	await _copy_paste("harbor27", form.field())
	await _press(KEY_ENTER)
	await _shoot("4_pc_inside")
	print("ПК: вошли — ", _desktop.terminal.session.has_connection())

	await _abroad()
	_view.submit("dc")
	_view.submit("clear")
	_view.submit("connect 203.0.113.31")
	var entry: LineEdit = _view.find_child("Entry", true, false) as LineEdit
	await _copy_paste("backup", entry)
	await _shoot("5_server_name")
	await _press(KEY_ENTER)
	await _copy_paste("dana", entry)
	await _press(KEY_ENTER)
	await _copy_paste("backup", entry)
	await _press(KEY_ENTER)
	await _copy_paste("maple614", entry)
	await _shoot("6_server_password")
	await _press(KEY_ENTER)
	_view.submit("ls /home/backup")
	await _shoot("7_server_inside")
	print("Сервер: вошли — ", _desktop.terminal.session.has_connection())
	DisplayServer.clipboard_set(clipboard)
	get_tree().quit()


## Тот же вход на ПК, где часы на 12 часов впереди. В данных такого узла пока нет — сдвиг ставим здесь.
func _abroad() -> void:
	_view.submit("dc")
	Clock.set_time(1, 21 * 60 + 40)
	var net: Network = _desktop.terminal.net
	net.definition("node_training_pc")["time_shift"] = 12
	net.definition("node_training_pc")["desktop"]["wallpaper"] = "#5a3340"
	DebugCommands.run('effect {"reveal_node": {"node": "node_training_pc", "open": ["svc_login"], "user": "tanaka", "password": "lantern58"}}')
	_view.submit("connect 10.0.0.7")
	await _shoot("8_abroad")
	(_desktop.window_of("remote").body.get_child(0) as RemoteSession).lock_form().field().text = "lantern58"
	await _press(KEY_ENTER)
	await _shoot("9_abroad_inside")


## Выделить последнее вхождение слова в access.txt, Ctrl+C, встать в поле, Ctrl+V.
func _copy_paste(word: String, field: LineEdit) -> void:
	var at: Vector2i = _editor.search(word, TextEdit.SEARCH_MATCH_CASE, 0, 0)
	_editor.select(at.y, at.x, at.y, at.x + word.length())
	_editor.grab_focus()
	await _press(KEY_C, true)
	field.grab_focus()
	field.edit()
	await _press(KEY_V, true)
	print("вставлено «%s»: %s" % [word, field.text == word])


func _press(key: Key, ctrl: bool = false) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.ctrl_pressed = ctrl
		event.pressed = down
		get_viewport().push_input(event)
		await get_tree().process_frame


func _shoot(step: String) -> void:
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png("res://tools/out/login_%s.png" % step)
