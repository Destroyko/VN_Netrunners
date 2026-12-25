extends GutTest
## Активное окно (docs/tech/desktop-layout.md, «Окна»): клик в любом месте любой программы поднимает её,
## клик срабатывает сразу, колёсико активным не делает. Мышь настоящая — события идут через экран.

const SCREEN := Vector2i(1600, 900)
const APPS: PackedStringArray = ["terminal", "files", "mail", "bank", "news", "shop", "tasks", "messenger", "notes"]

var screen: SubViewport
var desktop: Desktop


func before_each() -> void:
	GameState.reset()
	DialogueManager.clear()
	for gate: String in [Gates.NEWS, Gates.SHOP, Gates.NOTES]:
		GameState.set_flag(gate)
	Mailbox.deliver("mail_job_1")
	screen = SubViewport.new()
	screen.size = SCREEN
	add_child_autofree(screen)
	desktop = (load(Screens.DESKTOP) as PackedScene).instantiate() as Desktop
	screen.add_child(desktop)
	await wait_process_frames(2)


func after_each() -> void:
	DialogueManager.clear()


func _press(at: Vector2, button: MouseButton) -> void:
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	screen.push_input(move, true)
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = button
		click.pressed = down
		click.position = at
		click.global_position = at
		screen.push_input(click, true)


## Точки по всему окну, кроме шапки и угла размера.
func _spots(rect: Rect2) -> PackedVector2Array:
	var result: PackedVector2Array = []
	for x: float in [0.08, 0.35, 0.65, 0.92]:
		for y: float in [0.25, 0.5, 0.85]:
			result.append(rect.position + rect.size * Vector2(x, y))
	return result


## Окно программы справа, другое — слева, они не перекрываются: чужое окно не закроет точку.
func _pair(app: String) -> Array[DesktopWindow]:
	var other: DesktopWindow = desktop.open_app("bank" if app != "bank" else "tasks")
	var window: DesktopWindow = desktop.open_app(app)
	other._reset_motion()
	window._reset_motion()
	other.position = Vector2(100, 40)
	other.size = Vector2(400, 380)
	window.position = Vector2(560, 40)
	window.size = Vector2(900, 600)
	return [window, other]


func test_click_anywhere_activates_every_app() -> void:
	for app: String in APPS:
		var pair: Array[DesktopWindow] = _pair(app)
		await wait_process_frames(2)
		for spot: Vector2 in _spots(pair[0].get_global_rect()):
			for button: MouseButton in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
				desktop.focus(pair[1])
				_press(spot, button)
				# Клик мог открыть меню или другую программу: смотрим, что своё окно выше соседнего.
				assert_false(pair[1].is_focused, "%s, точка %s, кнопка %d" % [app, spot, button])
				assert_gt(pair[0].get_index(), pair[1].get_index(), app)
				for popup: Node in screen.find_children("*", "PopupMenu", true, false):
					(popup as PopupMenu).hide()
		for window: DesktopWindow in desktop.open_windows():
			window.close()
		await wait_seconds(0.4)


func test_wheel_scrolls_but_does_not_activate() -> void:
	for app: String in APPS:
		var pair: Array[DesktopWindow] = _pair(app)
		await wait_process_frames(2)
		desktop.focus(pair[1])
		for spot: Vector2 in _spots(pair[0].get_global_rect()):
			_press(spot, MOUSE_BUTTON_WHEEL_DOWN)
			_press(spot, MOUSE_BUTTON_WHEEL_UP)
		assert_true(pair[1].is_focused, app)
		for window: DesktopWindow in desktop.open_windows():
			window.close()
		await wait_seconds(0.4)


func test_same_click_works_on_the_button() -> void:
	var pair: Array[DesktopWindow] = _pair("mail")
	await wait_process_frames(2)
	desktop.focus(pair[1])
	var mail: MailApp = pair[0].find_child("MailApp", true, false) as MailApp
	var write: Button = mail.find_children("*", "Button", true, false).filter(
		func(b: Button) -> bool: return b.text == "Написать")[0] as Button
	_press(write.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	assert_true(pair[0].is_focused)
	assert_true((mail.find_child("MailCompose", true, false) as Control).visible, "тот же клик нажал кнопку")


func test_typing_leaves_the_window_left_behind() -> void:
	var pair: Array[DesktopWindow] = _pair("terminal")
	await wait_process_frames(3)
	var view: TerminalView = pair[0].body.get_child(0) as TerminalView
	assert_true(view.entry().has_focus())
	_press(pair[1].get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	assert_false(view.entry().has_focus())
	_press(pair[0].get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	await wait_process_frames(2)
	assert_true(view.entry().has_focus())


func test_click_inside_the_session_raises_both_windows() -> void:
	Effects.apply({"reveal_node": {"node": "node_training_pc", "open": ["svc_login"]}})
	var view: TerminalView = desktop.open_app("terminal").body.get_child(0) as TerminalView
	view.submit("connect 10.0.0.7")
	await wait_process_frames(3)
	var outer: DesktopWindow = desktop.window_of("remote")
	var session: RemoteSession = outer.body.get_child(0) as RemoteSession
	outer._reset_motion()
	outer.position = Vector2(700, 40)
	outer.size = Vector2(860, 640)
	await wait_process_frames(2)
	var files: DesktopWindow = session.open_app("files")
	var browser: FileBrowser = files.body.get_child(0) as FileBrowser
	browser.open_folder("/home")
	var name: String = Array(browser.item_names()).filter(func(n: String) -> bool: return n.ends_with(".txt"))[0]
	var note: DesktopWindow = session.open_file("/home/" + name)
	for window: DesktopWindow in [files, note]:
		window._reset_motion()
	files.position = Vector2(80, 10)
	files.size = Vector2(400, 460)
	note.position = Vector2(500, 10)
	note.size = Vector2(300, 460)
	desktop.window_of("terminal").position = Vector2(20, 40)
	desktop.window_of("terminal").size = Vector2(600, 400)
	await wait_process_frames(2)
	for target: DesktopWindow in [files, note]:
		desktop.focus(desktop.window_of("terminal"))
		_press(target.get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_DOWN)
		assert_false(outer.is_focused, "колёсико")
		_press(target.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
		assert_true(outer.is_focused)
		assert_true(target.is_focused)
