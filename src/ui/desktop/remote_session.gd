class_name RemoteSession
extends Control
## Удалённый сеанс — трансляция рабочего стола цели в окне, как в Radmin (docs/tech/desktop-layout.md,
## «Удалённый сеанс»). У цели обычная ОС: стол, обои, иконки, без консоли и хакерского софта.
## Сначала экран входа (`LoginForm`): имя пользователя готовое, игрок вводит пароль. После входа —
## стол цели; «Файлы» открываются окном внутри трансляции. Часы везде местные (`time_shift`).
##
## Правил здесь нет: пароль уходит в терминал (`submit`), файлы читает `FileBrowser`, а что разрешено
## (фаервол, права, трейс) решают системы — одинаково для мыши и для консоли.

## Чужой стол чуть мельче своего: видно, что это экран другого ПК, и места больше (25.12.2026).
const UI_SCALE: float = 0.85
## Текст файла в «Блокноте» читают — он почти обычного размера.
const READING_SCALE: float = 0.93
const TASKBAR_HEIGHT: float = 26.0 * UI_SCALE
const ICON_SIZE: Vector2 = Vector2(84, 68) * UI_SCALE
const APP_TITLES: Dictionary = {"files": "Файлы", "viewer": "Блокнот"}
## У цели обычная ОС: окна и панель трансляции — в стандартной теме (docs/art/themes.md).
const TARGET_THEME: String = "standard"
const WALLPAPER_SHADER: Shader = preload("res://src/ui/desktop/remote_wallpaper.gdshader")

var terminal: Terminal
var node_id: String = ""
var address: String = ""

var _desk: Dictionary = {}
var _submit: Callable
## Выполнить строку как команду консоли — так «Файлы» копируют и переименовывают.
var _run: Callable
## То же для уже подтверждённого удаления.
var _run_sure: Callable
var _lock: LoginForm
var _desktop: Control
var _windows: Control
var _clock: Label
## Размер слоя окон до последней перемены: окна внутри держат свою долю экрана.
var _windows_size: Vector2 = Vector2.ZERO


## `submit(password) -> String` — войти: пусто — вошли, иначе текст ошибки.
func setup(
	shared_terminal: Terminal, node: String, host: String, desk: Dictionary, submit: Callable,
	run: Callable = Callable(), run_sure: Callable = Callable()
) -> void:
	_run = run
	_run_sure = run_sure
	terminal = shared_terminal
	node_id = node
	address = host
	_desk = desk
	_submit = submit
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	clip_contents = true
	add_child(_wallpaper(Color(str(desk.get("wallpaper", "#24476b")))))
	EventBus.time_advanced.connect(_on_time_advanced)
	if terminal.login_pending():
		_show_lock()
	else:
		unlock()


func is_locked() -> bool:
	return _lock != null and is_instance_valid(_lock)


func _wallpaper(tone: Color) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = GameTheme.wallpaper(TARGET_THEME)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Цвет из данных подобран для заливки; на рисунке он тускнеет, поэтому берём его насыщеннее.
	var tint := Color.from_hsv(tone.h, minf(tone.s * 1.4, 1.0), minf(tone.v * 1.4, 1.0))
	var paint := ShaderMaterial.new()
	paint.shader = WALLPAPER_SHADER
	paint.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	picture.material = paint
	return picture


# --- Экран входа -------------------------------------------------------------------

func _show_lock() -> void:
	_lock = LoginForm.create(str(_desk.get("user", "user")), _submit)
	add_child(_lock)
	_update_clock()


func lock_form() -> LoginForm:
	return _lock if is_locked() else null


# --- Стол цели ---------------------------------------------------------------------

## Вошли (в окне или в консоли): экран входа уходит, появляется стол цели.
func unlock() -> void:
	if is_locked():
		_lock.queue_free()
		remove_child(_lock)
		_lock = null
	if _desktop != null:
		return
	_desktop = Control.new()
	_desktop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_desktop)

	var icons := VBoxContainer.new()
	icons.position = Vector2(8, 8)
	_desktop.add_child(icons)
	for app: Variant in _desk.get("apps", []) as Array:
		var icon := Button.new()
		icon.name = "Icon_" + str(app)
		icon.text = Loc.t(str(APP_TITLES.get(str(app), app)))
		icon.custom_minimum_size = ICON_SIZE
		icon.focus_mode = Control.FOCUS_NONE
		icon.theme = GameTheme.scaled(TARGET_THEME, UI_SCALE)
		icon.theme_type_variation = "FlatButton"
		icon.icon = GameTheme.desk_icon("files" if str(app) == "files" else "file", TARGET_THEME)
		icon.expand_icon = true
		icon.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		icon.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon.add_theme_constant_override("icon_max_width", roundi(34 * UI_SCALE))
		icon.add_theme_font_size_override("font_size", roundi(13 * UI_SCALE))
		for role: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			icon.add_theme_color_override(role, GameTheme.color("desk_text", TARGET_THEME))
		icon.pressed.connect(open_app.bind(str(app)))
		icons.add_child(icon)

	# Окна внутри трансляции живут в своём слое: их нельзя утащить за край удалённого экрана.
	_windows = Control.new()
	_windows.set_anchors_preset(Control.PRESET_FULL_RECT)
	_windows.offset_bottom = -TASKBAR_HEIGHT
	_windows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_windows.resized.connect(_on_windows_resized)
	_desktop.add_child(_windows)

	var bar := PanelContainer.new()
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -TASKBAR_HEIGHT
	var bar_style := StyleBoxFlat.new()
	bar_style.bg_color = GameTheme.color("panel", TARGET_THEME)
	bar_style.border_color = GameTheme.color("border", TARGET_THEME)
	bar_style.border_width_top = 1
	bar_style.content_margin_left = 4
	bar_style.content_margin_right = 4
	bar.add_theme_stylebox_override("panel", bar_style)
	bar.theme = GameTheme.scaled(TARGET_THEME, UI_SCALE)
	_desktop.add_child(bar)
	var row := HBoxContainer.new()
	bar.add_child(row)
	var who := Label.new()
	# Пользователь и адрес — в шапке окна, здесь — что это за компьютер.
	who.name = "NodeTitle"
	who.text = "  " + str(_desk.get("title", ""))
	who.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(who)
	_clock = Label.new()
	row.add_child(_clock)
	refresh()


## Открыть приложение стола цели окном внутри трансляции; уже открытое — поднять.
func open_app(app: String) -> DesktopWindow:
	for window: DesktopWindow in app_windows():
		if window.app_id == app:
			_focus(window)
			return window
	var window := DesktopWindow.new()
	window.app_id = app
	window.title = Loc.t(str(APP_TITLES.get(app, app)))
	window.theme_id = TARGET_THEME
	window.ui_scale = UI_SCALE
	window.icon_id = "files" if app == "files" else ""
	window.set_minimum(Vector2(220, 160))
	window.focus_requested.connect(_focus)
	_windows.add_child(window)
	if app == "files":
		var browser := FileBrowser.new()
		browser.run_command = _run
		browser.run_sure = _run_sure
		browser.file_opened.connect(open_file)
		browser.setup(terminal, node_id)
		window.body.add_child(browser)
		window.set_flush(true)
	_place(window, Vector2(ICON_SIZE.x + 16.0, 8.0))
	_focus(window)
	return window


func _focus(window: DesktopWindow) -> void:
	for other: DesktopWindow in app_windows():
		other.is_focused = other == window
	window.move_to_front()


## Новое окно занимает стол цели от `at` почти до краёв; справа и снизу остаётся полоска обоев.
func _place(window: DesktopWindow, at: Vector2) -> void:
	var area: Vector2 = _windows.size if _windows.size != Vector2.ZERO else Vector2(480, 300)
	window.position = at
	window.size = (area - at - Vector2(16, 16)).max(window.smallest_size())


func _on_windows_resized() -> void:
	for window: DesktopWindow in app_windows():
		window.follow_area(_windows_size, _windows.size)
	_windows_size = _windows.size


func window_of(app: String) -> DesktopWindow:
	for window: DesktopWindow in app_windows():
		if window.app_id == app:
			return window
	return null


## «Блокнот» закрыт: игрок дочитал файл.
signal reader_closed


## Показать файл узла в «Блокноте» внутри трансляции. Двоичный файл — без текста, как в жизни.
func open_file(file_path: String) -> DesktopWindow:
	var window: DesktopWindow = null
	for existing: DesktopWindow in app_windows():
		if existing.app_id == "viewer":
			window = existing
	if window == null:
		window = DesktopWindow.new()
		window.app_id = "viewer"
		window.theme_id = TARGET_THEME
		window.ui_scale = UI_SCALE
		window.set_minimum(Vector2(220, 140))
		window.focus_requested.connect(_focus)
		window.closed.connect(func(_w: DesktopWindow) -> void: reader_closed.emit())
		_windows.add_child(window)
		var text := TextEdit.new()
		text.editable = false
		text.add_theme_font_size_override("font_size", GameTheme.scaled_font(READING_SCALE))
		text.size_flags_vertical = Control.SIZE_EXPAND_FILL
		text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		window.body.add_child(text)
		# Ниже шапки «Файлов» и строки пути: видно, откуда открыт файл.
		_place(window, Vector2(ICON_SIZE.x + 64.0, 96.0))
	window.title = Loc.t("Блокнот - %s") % FsPath.name_of(file_path)
	var data: Dictionary = Filesystem.for_node(node_id).file_data(file_path)
	(window.body.get_child(0) as TextEdit).text = str(data.get("text", Loc.t("(двоичный файл)")))
	_focus(window)
	return window


func app_windows() -> Array[DesktopWindow]:
	var result: Array[DesktopWindow] = []
	if _windows == null:
		return result
	for child: Node in _windows.get_children():
		if child is DesktopWindow and not child.is_queued_for_deletion():
			result.append(child as DesktopWindow)
	return result


## После команды в консоли: файлы могли поменяться, часы — уйти вперёд.
func refresh() -> void:
	_update_clock()
	for window: DesktopWindow in app_windows():
		for child: Node in window.body.get_children():
			if child is FileBrowser:
				(child as FileBrowser).refresh()


func _on_time_advanced(_minute: int, _passed: int) -> void:
	_update_clock()


## Часы и дата цели — по её местному времени.
func _update_clock() -> void:
	var moment: Dictionary = Clock.shifted(int(_desk.get("time_shift", 0)))
	var time: String = "%02d:%02d" % [int(moment["minute"]) / 60, int(moment["minute"]) % 60]
	var date: String = Clock.format_date(int(moment["day"]))
	if is_locked():
		_lock.set_clock(time, date)
	if _clock != null:
		_clock.text = "%s  %s     " % [date, time]  # справа — место под уголок растягивания окна


func clock_text() -> String:
	return _clock.text.strip_edges() if _clock != null else ""
