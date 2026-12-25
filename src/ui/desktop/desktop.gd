class_name Desktop
extends Control
## Рабочий стол: иконки приложений, окна, панель задач (docs/tech/desktop-layout.md).
##
## Здесь только интерфейс: правила игры живут в системах, а стол читает GameState и слушает
## EventBus. Окно закрыли — логика не пострадала: терминал и прочее состояние живут в
## `GameState` и в `Terminal`, который держит стол, а не окно.

## Окна без иконки: головоломка и удалённый сеанс (их жизнь — в DesktopPuzzles и RemoteWindows).
const PUZZLE_APP: String = DesktopPuzzles.APP_ID
const REMOTE_APP: String = RemoteWindows.APP_ID
const ICON_SIZE: Vector2 = Vector2(96, 84)
## Приложения со списком слева: в теме с боковыми панелями (`chrome`) занимают окно до рамки.
const SPLIT_APPS: PackedStringArray = ["mail", "messenger", "notes", "files"]

## Приложения: порядок = порядок иконок. `requires` — условие доступности на общем языке;
## пока оно не выполнено, значка нет (`is_available`).
## `min` — до скольких игрок может ужать окно; содержимое обязано в нём помещаться (`test_window_sizes`).
## `size` — размер окна при первом открытии. Содержимое M1: терминал настоящий, остальное — заглушки.
const APPS: Array[Dictionary] = [
	{"id": "terminal", "title": "Терминал", "color": Color(0.2, 0.55, 0.35), "size": Vector2(860, 520), "min": Vector2(520, 320)},
	# `os` — программа из комплекта этой ОС (решение 25.11.2026): значок появляется вместе с ней.
	{"id": "map", "title": "Карта сети", "color": Color(0.25, 0.4, 0.55), "size": Vector2(560, 380), "min": Vector2(320, 220),
		"os": "hacker"},
	{"id": "files", "title": "Файлы", "color": Color(0.3, 0.45, 0.7), "size": Vector2(720, 440), "min": Vector2(320, 220)},
	{"id": "mail", "title": "Почта", "color": Color(0.6, 0.45, 0.25), "size": Vector2(780, 480), "min": Vector2(640, 460)},
	{"id": "bank", "title": "Банк", "color": Color(0.5, 0.5, 0.25), "size": Vector2(520, 380), "min": Vector2(360, 300)},
	# `gate` — значок скрыт, пока ворота закрыты (docs/tech/gates.md); `requires` — тоже скрыт.
	{"id": "news", "title": "Новости", "color": Color(0.55, 0.3, 0.3), "size": Vector2(520, 380), "min": Vector2(480, 300),
		"gate": Gates.NEWS},
	{"id": "shop", "title": "Магазин", "color": Color(0.45, 0.3, 0.55), "size": Vector2(520, 380), "min": Vector2(340, 300),
		"gate": Gates.SHOP},
	{"id": "tasks", "title": "Задачи", "color": Color(0.35, 0.5, 0.35), "size": Vector2(440, 480), "min": Vector2(320, 260)},
	{"id": "messenger", "title": "Сообщения", "color": Color(0.25, 0.5, 0.55), "size": Vector2(640, 460), "min": Vector2(460, 300)},
	{"id": "notes", "title": "Справочник", "color": Color(0.5, 0.4, 0.3), "size": Vector2(860, 540), "min": Vector2(320, 280),
		"gate": Gates.NOTES},
	# «Работа» (поиск работы и подработки, devices.md) — шаг 8 M3: пока серая.
	{"id": "work", "title": "Работа", "color": Color(0.4, 0.4, 0.4), "size": Vector2(520, 380), "min": Vector2(320, 220), "stub": true},
	{"id": "group", "title": "Сайт группы", "color": Color(0.7, 0.25, 0.45), "size": Vector2(520, 380), "min": Vector2(320, 220),
		"requires": [{"flag": "gate.pressure"}]},
]

## Положение и размер окон запоминаются между открытиями в пределах сессии.
static var _remembered: Dictionary = {}

## Шина звука ПК: все звуки рабочего стола (оповещения, программы) должны идти в неё. Пока
## герой отошёл, она заглушена — снаружи не слышно, что ПК не выключен, а спрятан.
const PC_BUS: String = "PC"

## Стол, от которого герой отошёл: не уничтожен, а перенесён на экран монитора (`PcScreen`) — окна, программы, открытые файлы и
## набранная команда остаются как были (разработчик, 17.11.2026).
static var _kept: Desktop = null
## Герой встал из-за ПК, комната ещё не открылась (`take_left`).
static var _left_pc: bool = false

## Терминал живёт, пока открыт рабочий стол, а не окно: закрыл и открыл — история на месте.
var terminal: Terminal

var _area: Control
var _icons: VFlowContainer
var _toasts: MessageToasts
var _windows: Control
## Отсчёт срочной цели и прочее от игры: интерфейс игры, а не экран ПК — на мониторе в комнате их нет.
var _game_hud: Control
## Строка цели лежит под окнами, поэтому слой у неё свой.
var _goal_layer: Control
var _tracker: QuestTracker
var _thoughts: HeroThoughts
var _file_reading: FileReading
## Ход копирования — над всеми окнами.
var _progress: Control
var _taskbar: Taskbar
var _open: Dictionary = {}
var _puzzles: DesktopPuzzles
var _remote: RemoteWindows
## Карта и «Защита узла» рядом с консолью (шаг 7, часть 6).
var _widgets: HackWidgets
var _rows: VBoxContainer
var _emergency: Control
## Экран пароля своего ПК поверх стола (первый запуск хакерской ОС или вход после загрузки).
var _login: PcLogin
var _opened_count: int = 0
## Id темы этого стола (`GameTheme`): окна, значки и фон берут цвета из неё.
var theme_id: String = GameTheme.DEFAULT_ID
## Какой значок рисует приложение (`assets/ui/icons/<тема>/glyph/`).
## Ярлык приложения на столе — файл с этим окончанием и полем `app` (docs/tech/desktop-layout.md).
const SHORTCUT_EXT: String = ".lnk"
## Для каких приложений ярлык уже клали (один раз за игру).
const VAR_SHORTCUTS_MADE: String = "pc.shortcuts_made"
const APP_ICONS: Dictionary = {
	"terminal": "terminal", "map": "netmap", "files": "files", "mail": "mail", "bank": "bank", "news": "news",
	"shop": "shop", "tasks": "tasks", "messenger": "messenger", "work": "work", "group": "group",
	"notes": "book",
}


func _ready() -> void:
	add_to_group(UiSound.MOUSE_GROUP)
	terminal = Terminal.new()
	_puzzles = DesktopPuzzles.new(self, terminal, func(gained: int) -> void: practice_finished.emit(gained))
	_remote = RemoteWindows.new(self, terminal)
	_widgets = HackWidgets.new(self, terminal)
	# Трейс может оборвать сеанс сам, пока окно терминала закрыто: окно головоломки и карта
	# должны узнать об этом и без него.
	terminal.ticked.connect(func(_result: TermResult) -> void: _on_result_shown())
	_build()
	DebugConsole.attach(self)
	if at_pc():
		set_pc_sound(true)
		_attach_phone()
	else:
		_dress_for_room(true)
	EventBus.passed_out.connect(_on_passed_out)
	# ПК загрузился (перезагрузка из меню или командой `reboot`) — стол собирается заново: окна
	# после настоящей перезагрузки закрыты.
	EventBus.pc_power_changed.connect(func(on: bool) -> void:
		if on and at_pc():
			call_deferred("_restart")
		elif not on and at_pc():
			_on_power_off.call_deferred()
		elif not on and _kept == self:
			# Выключили из комнаты: стол закрывается вместе с ПК.
			discard_kept())
	# Сюжет перенёс героя в другое место, пока он за ПК (ISS-005): сначала уйти от ПК — программы
	# идут фоном, стол спрятан, — потом сцена покажет новое место. Перенос — в подготовленной
	# сцене (диалог с затемнением), поэтому смена кадра не видна.
	EventBus.location_entered.connect(func(_id: String) -> void:
		if at_pc():
			leave_pc.call_deferred())
	EventBus.mail_received.connect(func(_uid: String, _id: String) -> void: _refresh_mail_icon())
	EventBus.mail_read.connect(func(_uid: String, _id: String) -> void: _refresh_mail_icon())
	_refresh_mail_icon()
	EventBus.news_published.connect(func(_id: String) -> void: _refresh_news_icon())
	EventBus.news_read.connect(func(_id: String) -> void: _refresh_news_icon())
	_refresh_news_icon()
	EventBus.note_added.connect(_on_notes_changed)
	EventBus.note_read.connect(_on_notes_changed)
	apply_mode()


func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# Оформление стола: тема ПК героя (по `pc.os` или подмене игрока), перезагрузка пересобирает стол.
	theme_id = GameTheme.pc_theme_id()
	theme = GameTheme.build(theme_id)
	var rows := VBoxContainer.new()
	_rows = rows
	rows.set_anchors_preset(Control.PRESET_FULL_RECT)
	rows.add_theme_constant_override("separation", 0)
	add_child(rows)

	_area = Control.new()
	_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_area.clip_contents = true
	rows.add_child(_area)

	# Фон стола принимает файлы, брошенные из трансляции чужого ПК: они скачиваются к себе.
	var wallpaper := DesktopDropZone.new()
	wallpaper.name = "Wallpaper"
	wallpaper.color = GameTheme.color("background", theme_id)
	wallpaper.set_anchors_preset(Control.PRESET_FULL_RECT)
	wallpaper.mouse_filter = Control.MOUSE_FILTER_PASS
	wallpaper.remote_file_dropped.connect(func(data: Dictionary) -> void: _remote.drop_file(data))
	wallpaper.menu_requested.connect(func(at: Vector2) -> void: _remote.show_paste_menu(at))
	_area.add_child(wallpaper)
	var picture: Texture2D = GameTheme.wallpaper(theme_id)
	if picture != null:
		var image := TextureRect.new()
		image.name = "Picture"
		image.texture = picture
		image.set_anchors_preset(Control.PRESET_FULL_RECT)
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wallpaper.add_child(image)

	# Значки идут столбцом сверху вниз и переносятся в следующий столбец, когда не помещаются по высоте.
	_icons = VFlowContainer.new()
	_icons.name = "Icons"
	_icons.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_icons.offset_left = 12
	_icons.offset_top = 12
	_icons.offset_bottom = -12
	_icons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icons.add_theme_constant_override("v_separation", 4)
	_icons.add_theme_constant_override("h_separation", 4)
	_area.add_child(_icons)
	ensure_shortcuts()
	_fill_icons()
	EventBus.flag_changed.connect(func(flag: String, _value: bool) -> void:
		if flag.begins_with("gate."):
			ensure_shortcuts()
			_fill_icons())

	# Самочувствие и деньги — в панели задач, трекер задачи — в
	# правом верхнем углу стола.
	_game_hud = Control.new()
	_game_hud.name = "GameHud"
	_game_hud.add_to_group(UiSound.GAME_GROUP)
	_game_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_game_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_windows = Control.new()
	_windows.set_anchors_preset(Control.PRESET_FULL_RECT)
	_windows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_goal_layer = Control.new()
	_goal_layer.add_to_group(UiSound.GAME_GROUP)
	_goal_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_goal_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_area.add_child(_goal_layer)
	_area.add_child(_windows)
	_progress = Control.new()
	_progress.set_anchors_preset(Control.PRESET_FULL_RECT)
	_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_area.add_child(_progress)

	# Строка цели стоит на месте под окнами: кнопки и шапки окон всегда свободны. Это интерфейс игры:
	# вид один при любой теме ПК; клик открывает «Задачи» окном стола.
	_tracker = QuestTracker.new()
	_tracker.use_theme(DialogueSkin.THEME_ID)
	_tracker.place_top_right()
	_tracker.leave_countdown()
	_tracker.open_requested.connect(func() -> void: open_app("tasks"))
	_goal_layer.add_child(_tracker)
	# Отсчёт пропустить нельзя: он поверх окон.
	var countdown := QuestTracker.new()
	countdown.use_theme(DialogueSkin.THEME_ID)
	countdown.make_countdown()
	_game_hud.add_child(countdown)
	countdown.name = "Countdown"
	_area.add_child(_game_hud)

	# Сообщения системы ПК — вверху по центру, поверх окон (не мысли героя).
	var notice := SystemNotice.new()
	notice.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 8)
	notice.grow_horizontal = Control.GROW_DIRECTION_BOTH

	# Уведомления о сообщениях — справа внизу над часами панели задач, поверх окон.
	_toasts = MessageToasts.new()
	_toasts.theme_id = theme_id
	_toasts.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	# Хвостик облачка выступает вправо за его край.
	_toasts.offset_left -= BubbleShape.TAIL.x
	_toasts.offset_right -= BubbleShape.TAIL.x
	_toasts.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_toasts.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_toasts.is_reading = is_reading_messages
	_toasts.chat_requested.connect(open_chat)

	# Мысли — обычным диалогом, как в комнате; пока игрок занят, ждут.
	_thoughts = HeroThoughts.new()
	_thoughts.is_here = at_pc
	_thoughts.is_busy = terminal.has_job
	add_child(_thoughts)
	_file_reading = FileReading.new()
	add_child(_file_reading)
	_area.add_child(notice)
	_area.add_child(_toasts)

	_taskbar = Taskbar.new()
	_taskbar.window_button_pressed.connect(_on_taskbar_button)
	_taskbar.menu_requested.connect(_on_menu)
	_taskbar.leave_requested.connect(leave_pc)
	rows.add_child(_taskbar)


func _make_icon(app: Dictionary) -> Button:
	var button := Button.new()
	button.name = "Icon_" + str(app["id"])
	button.custom_minimum_size = ICON_SIZE
	button.text = str(app["title"])
	# Значок стола без подложки: фон проступает только под мышью, как в настоящей ОС.
	button.theme_type_variation = "FlatButton"
	button.focus_mode = Control.FOCUS_NONE
	_style_desk_text(button)
	# Значок темы над подписью; серое приложение показывается блёклым.
	var icon: Texture2D = GameTheme.desk_icon(str(APP_ICONS.get(str(app["id"]), "")), theme_id)
	if icon != null:
		button.icon = icon
		button.expand_icon = true
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.add_theme_constant_override("icon_max_width", 44)
		button.add_theme_constant_override("h_separation", 0)
	else:
		var swatch := StyleBoxFlat.new()
		swatch.bg_color = app["color"] as Color
		button.add_theme_stylebox_override("normal", swatch)
		button.flat = false
	if not is_available(app):
		# На обоях блёклый значок теряется сильнее, чем на ровном фоне.
		button.modulate = Color(1, 1, 1, 0.65 if GameTheme.has_role("desk_text", theme_id) else 0.45)
	button.disabled = not is_available(app)
	button.tooltip_text = "" if is_available(app) else Loc.t("Пока недоступно")
	button.pressed.connect(open_app.bind(str(app["id"])))
	return button


## Подпись значка поверх обоев: светлая с тёмным контуром, иначе теряется на картинке.
func _style_desk_text(button: Button) -> void:
	if not GameTheme.has_role("desk_text", theme_id):
		return
	for role: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_disabled_color"]:
		button.add_theme_color_override(role, GameTheme.color("desk_text", theme_id))
	button.add_theme_color_override("font_outline_color", Color(GameTheme.color_or("desk_shadow", "text", theme_id), 0.7))
	button.add_theme_constant_override("outline_size", 4)
	button.add_theme_font_size_override("font_size", 14)
	# Подложка под мышью — светлая дымка: тон панели закрыл бы светлую подпись.
	var haze := StyleBoxFlat.new()
	haze.bg_color = Color(1, 1, 1, 0.16)
	haze.set_corner_radius_all(5)
	haze.set_content_margin_all(6)
	for state: String in ["hover", "pressed", "hover_pressed"]:
		button.add_theme_stylebox_override(state, haze)


## Значки приложений; скрытые закрытыми воротами не рисуются.
func _fill_icons() -> void:
	for child: Node in _icons.get_children():
		_icons.remove_child(child)
		child.queue_free()
	# Стол — папка `/home/desktop`: значок приложения — есть его ярлык, остальное — файлы и папки.
	var on_desk: Dictionary = shortcut_apps()
	for app: Dictionary in APPS:
		if on_desk.has(str(app["id"])) and is_available(app):
			_icons.add_child(_make_icon(app))
	for entry: Dictionary in Filesystem.for_node(Network.HOME_ID).list(Terminal.DESKTOP_DIR, true):
		if not str(entry["name"]).ends_with(SHORTCUT_EXT):
			_icons.add_child(_make_file_icon(entry))
	_refresh_news_icon()
	_refresh_mail_icon()
	_refresh_notes_icon()


## Ярлыки приложений на столе: {id приложения: путь ярлыка}.
static func shortcut_apps() -> Dictionary:
	var result: Dictionary = {}
	var fs: Filesystem = Filesystem.for_node(Network.HOME_ID)
	for entry: Dictionary in fs.list(Terminal.DESKTOP_DIR, true):
		var path: String = str(entry["path"])
		if path.ends_with(SHORTCUT_EXT):
			var app: String = str(fs.file_data(path).get("app", ""))
			if not app.is_empty():
				result[app] = path
	return result


## Приложения, которыми герой уже может пользоваться, в порядке значков: без серых, спрятанных и чужих для
## его ОС; ярлык, удалённый игроком, не возвращается. По этому списку рисуется размытый стол (`PcView`).
static func ready_apps() -> PackedStringArray:
	var made: Array = GameState.get_var_or(VAR_SHORTCUTS_MADE, []) as Array
	var on_desk: Dictionary = shortcut_apps()
	var result: PackedStringArray = []
	for app: Dictionary in APPS:
		var id: String = str(app["id"])
		if is_available(app) and (on_desk.has(id) or not made.has(id)):
			result.append(id)
	return result


## Положить на стол ярлык каждого приложения — один раз за игру: удалённый игроком ярлык не
## возвращается сам, а приложение, появившееся в новой версии игры, получает ярлык. Спрятанное
## воротами получает ярлык, когда ворота откроются: иначе папка стола выдаёт скрытое.
static func ensure_shortcuts() -> void:
	var made: Array = (GameState.get_var_or(VAR_SHORTCUTS_MADE, []) as Array).duplicate()
	var fs: Filesystem = Filesystem.for_node(Network.HOME_ID)
	var changed: bool = false
	for app: Dictionary in APPS:
		var id: String = str(app["id"])
		if made.has(id) or not is_available(app):
			continue
		# Ярлык — системный файл: удалить можно, но консоль спросит.
		fs.put_file("%s/%s%s" % [Terminal.DESKTOP_DIR, str(app["title"]), SHORTCUT_EXT], {"app": id, "system": true, "size_kb": 1})
		made.append(id)
		changed = true
	if changed:
		GameState.set_filesystem_state(Network.HOME_ID, fs.to_dict())
		GameState.set_var(VAR_SHORTCUTS_MADE, made)


## Значок файла или папки на столе: двойной смысл не нужен — клик открывает «Файлы» на столе.
func _make_file_icon(entry: Dictionary) -> Button:
	var button := Button.new()
	button.name = "File_" + str(entry["name"]).validate_node_name()
	button.custom_minimum_size = ICON_SIZE
	button.text = str(entry["name"])
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.theme_type_variation = "FlatButton"
	button.focus_mode = Control.FOCUS_NONE
	_style_desk_text(button)
	var icon: Texture2D = GameTheme.desk_icon("files" if bool(entry["is_dir"]) else "file", theme_id)
	if icon != null:
		button.icon = icon
		button.expand_icon = true
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.add_theme_constant_override("icon_max_width", 44)
		button.add_theme_constant_override("h_separation", 0)
	var path: String = str(entry["path"]) if bool(entry["is_dir"]) else Terminal.DESKTOP_DIR
	button.pressed.connect(func() -> void: open_files(path))
	# Файл со стола можно утащить в «Файлы» трансляции чужого ПК (`put`), как из «Файлов».
	if not bool(entry["is_dir"]):
		var file_path: String = str(entry["path"])
		button.set_drag_forwarding(func(_at: Vector2) -> Variant:
			var preview := Label.new()
			preview.text = str(entry["name"])
			button.set_drag_preview(preview)
			return {"remote_file": file_path, "node": Network.HOME_ID}, Callable(), Callable())
	return button


## Игрок читает сообщения: окно «Сообщения» открыто, не свёрнуто и в фокусе.
func is_reading_messages() -> bool:
	var window: DesktopWindow = window_of("messenger")
	return window != null and window.is_focused and not window.is_minimized and at_pc()


## Открыть мессенджер на чате (клик по уведомлению).
func open_chat(contact: String) -> void:
	var window: DesktopWindow = open_app("messenger")
	if window != null:
		(window.body.get_child(0) as MessagesApp).open_chat(contact)


func toasts() -> MessageToasts:
	return _toasts


## «Блокнот» для `edit`: текст файла, «Сохранить» пишет его на тот узел, где файл открыт.
## «Блокнот» один (ISS-008): новый файл закрывает прошлый, несохранённое пропадает.
func open_editor(request: Dictionary, view: TerminalView) -> DesktopWindow:
	var old: DesktopWindow = window_of("editor")
	if old != null:
		old.close()
	var node: String = str(request["node"])
	var path: String = str(request["path"])
	terminal.begin_edit(node, path)
	var window := DesktopWindow.new()
	window.app_id = "editor"
	window.title = Loc.t("Блокнот - %s") % FsPath.name_of(str(request["path"]))
	window.set_minimum(Vector2(360, 260))
	var editor := FileEditor.new()
	editor.setup(request)
	editor.saved.connect(func(text: String) -> void:
		var result: TermResult = terminal.save_edit(node, path, text)
		if view != null and is_instance_valid(view):
			view.show_result(result)
		# Терминал занят программой — окно остаётся, правка цела.
		if result.text() != Loc.t(Terminal.BUSY_TEXT):
			window.close())
	editor.cancelled.connect(window.close)
	window.closed.connect(func(_w: DesktopWindow) -> void:
		var now: Dictionary = terminal.editing()
		if str(now.get("node", "")) == node and str(now.get("path", "")) == path:
			terminal.end_edit())
	window.body.add_child(editor)
	attach_window(window, Vector2(520, 380))
	return window


## Прочитать текст, которого нет на диске (вложение письма): «Блокнот» без правки и сохранения.
## `source` — откуда он: файлы с одним именем приходят в разных письмах.
func open_text(file_name: String, source: String, text: String) -> DesktopWindow:
	var window: DesktopWindow = window_of("reader")
	if window == null:
		window = DesktopWindow.new()
		window.app_id = "reader"
		window.set_minimum(Vector2(360, 260))
		attach_window(window, Vector2(520, 380))
	else:
		window.body.get_child(0).free()
		if window.is_minimized:
			window.restore()
		focus(window)
	window.title = Loc.t("Блокнот - %s") % file_name
	var reader := FileEditor.new()
	reader.setup({"path": Loc.t("Вложение: ") + source, "text": text, "read_only": true})
	window.body.add_child(reader)
	_sync_taskbar()
	return window


## Показать файл в «Файлах»: его папка, строка выделена.
func show_file(path: String) -> void:
	open_files(FsPath.parent(path))
	var window: DesktopWindow = window_of("files")
	if window != null:
		(window.body.get_child(0) as HomeFiles).browser.select_file(path)


## Открыть «Файлы» на папке `path`.
func open_files(path: String) -> void:
	var window: DesktopWindow = open_app("files")
	if window != null:
		(window.body.get_child(0) as HomeFiles).open_path(path)


## «Файлы» рядом с почтой, чтобы видеть и файл, и поле вложений: справа или слева от неё, а нет места —
## почта отходит к левому краю.
func open_files_beside_mail() -> void:
	var mail: DesktopWindow = window_of("mail")
	var files: DesktopWindow = open_app("files")
	if mail == null or files == null:
		return
	for window: DesktopWindow in [mail, files]:
		if window.is_maximized:
			window.toggle_maximize()
		window._reset_motion()
	var places: Array[Rect2] = WindowRules.side_by_side(Rect2(mail.position, mail.size), mail.smallest_size(),
		Rect2(files.position, files.size), files.smallest_size(), windows_area())
	mail.position = places[0].position
	mail.size = places[0].size
	files.position = places[1].position
	files.size = places[1].size


## Непрочитанные новости — числом на иконке.
func _refresh_news_icon() -> void:
	var icon: Button = _icons.get_node_or_null("Icon_news") as Button
	if icon == null:
		return
	var unread: int = News.unread_count()
	icon.text = Loc.t("Новости (%d)") % unread if unread > 0 else Loc.t("Новости")


## Непрочитанные письма — числом на иконке: «Почта (2)».
func _refresh_mail_icon() -> void:
	var icon: Button = _icons.get_node_or_null("Icon_mail") as Button
	if icon == null:
		return
	var unread: int = Mailbox.unread_count()
	icon.text = Loc.t("Почта (%d)") % unread if unread > 0 else Loc.t("Почта")


func _on_notes_changed(_id: String) -> void:
	_refresh_notes_icon()


## Непрочитанные статьи — числом в углу значка: в подписи «Справочник (12)» оно раздвигало бы столбец значков.
func _refresh_notes_icon() -> void:
	var icon: Button = _icons.get_node_or_null("Icon_notes") as Button
	if icon == null:
		return
	var unread: int = Notes.unread_count()
	var badge: Label = icon.get_node_or_null("Unread") as Label
	if badge == null:
		badge = Label.new()
		badge.name = "Unread"
		badge.theme_type_variation = "TodayLabel"
		badge.add_theme_font_size_override("font_size", 12)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 6)
		badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		icon.add_child(badge)
	badge.text = str(unread)
	badge.visible = unread > 0


## Открыть справочник на статье (памятка в письме). Ворота закрыты — ничего.
func open_note(id: String) -> void:
	var window: DesktopWindow = open_app("notes")
	if window != null:
		(window.body.get_child(0) as NotesApp).open(id)


# --- Приложения ----------------------------------------------------------------

static func app_definition(app_id: String) -> Dictionary:
	for app: Dictionary in APPS:
		if str(app["id"]) == app_id:
			return app
	return {}


## Видно ли приложение: ворота открыты (нет `gate` — всегда) и ОС та, в комплекте которой оно стоит.
static func is_shown(app: Dictionary) -> bool:
	var os_id: String = str(GameState.get_var_or("pc.os", "normal"))
	if str(app.get("os", os_id)) != os_id:
		return false
	var gate: String = str(app.get("gate", ""))
	return gate.is_empty() or Gates.is_open(gate)


static func is_available(app: Dictionary) -> bool:
	if not is_shown(app):
		return false
	if bool(app.get("stub", false)):
		return false
	return Conditions.check_all(app.get("requires", []) as Array)


## Открыть приложение или поднять уже открытое: одно окно на приложение.
func open_app(app_id: String) -> DesktopWindow:
	var app: Dictionary = app_definition(app_id)
	if app.is_empty() or not is_available(app):
		return null
	# Открыл мессенджер — уведомления о сообщениях больше не нужны.
	if app_id == "messenger" and _toasts != null:
		_toasts.clear()
	var existing: DesktopWindow = _open.get(app_id) as DesktopWindow
	if existing != null:
		if existing.is_minimized:
			existing.restore()
		focus(existing)
		return existing

	var window := DesktopWindow.new()
	window.app_id = app_id
	window.title = str(app["title"])
	window.icon_id = str(APP_ICONS.get(app_id, ""))
	window.set_minimum(app["min"] as Vector2)
	window.body.add_child(_make_content(app_id))
	# Консоль — свой экран во всё окно, как у настоящего эмулятора терминала.
	# Приложения с боковой панелью — тоже: панель доходит до рамки.
	var fills: bool = app_id == "terminal" or app_id == "map"
	window.set_flush(fills or (SPLIT_APPS.has(app_id) and GameTheme.has_role("chrome", window.theme_id)))
	attach_window(window, app["size"] as Vector2)
	# Приложение помнит, где его закрыли: открываем там же (в пределах сессии).
	var remembered: Rect2 = _remembered.get(app_id, Rect2()) as Rect2
	if remembered.size != Vector2.ZERO:
		window.position = remembered.position
		window.size = remembered.size
	return window


## Поставить окно на стол: подписки, размер, место каскадом, панель задач, фокус. Общее для
## приложений, головоломки и удалённого сеанса.
func attach_window(window: DesktopWindow, size: Vector2) -> void:
	window.closed.connect(_on_window_closed)
	window.focus_requested.connect(focus)
	window.state_changed.connect(func(_w: DesktopWindow) -> void: _sync_taskbar())
	_windows.add_child(window)
	window.size = size
	window.position = beside_goal(WindowRules.cascade(_opened_count, window.size, windows_area()), window.size)
	_open[window.app_id] = window
	_opened_count += 1
	focus(window)
	window.play_open()
	if at_pc():
		UiSound.window(true)


## Содержимое окна. Терминал и остальное подключаются здесь, остальные приложения — заглушки M1.
func _make_content(app_id: String) -> Control:
	if app_id == "map":
		var map := MapView.new()
		map.setup(terminal)
		return map
	if app_id == "files":
		var files := HomeFiles.new()
		files.setup(terminal, Terminal.DESKTOP_DIR)
		files.browser.fetch = _remote.fetch_file
		files.changed.connect(_fill_icons)
		files.app_requested.connect(open_app)
		files.edit_requested.connect(func(request: Dictionary) -> void: open_editor(request, null))
		return files
	if app_id == "bank":
		return BankApp.new()
	if app_id == "shop":
		return ShopApp.new()
	if app_id == "mail":
		var mail := MailApp.new()
		mail.note_requested.connect(open_note)
		mail.text_requested.connect(open_text)
		mail.file_requested.connect(show_file)
		mail.use_files_window(open_files_beside_mail)
		return mail
	if app_id == "notes":
		return NotesApp.new()
	if app_id == "news":
		return NewsApp.new()
	if app_id == "messenger":
		# На ПК — два столбца, как в мессенджере на компьютере.
		var messages := MessagesApp.new()
		messages.set_wide(true)
		return messages
	if app_id == "tasks":
		return PlannerApp.new()
	if app_id == "terminal":
		var view := TerminalView.new()
		view.setup(terminal)
		_connect_view(view)
		return view
	var label := Label.new()
	label.text = Loc.t("Здесь будет приложение «%s».\nВ M1 это заглушка.") % str(app_definition(app_id).get("title", app_id))
	label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


func focus(window: DesktopWindow) -> void:
	# Перешёл в другое окно — письмо дочитал: мысль о нём сейчас, а не посреди следующего дела.
	var mail: DesktopWindow = window_of("mail")
	if mail != null and mail != window and mail.is_focused:
		(mail.find_child("MailApp", true, false) as MailApp).put_away()
	for other: DesktopWindow in open_windows():
		other.is_focused = other == window
	window.move_to_front()
	# Как в настоящей консоли: окно терминала стало активным — курсор сразу в строке ввода.
	if window.app_id == "terminal" and window.body.get_child_count() > 0:
		var view: TerminalView = window.body.get_child(0) as TerminalView
		if view != null:
			view.focus_entry.call_deferred()
	_sync_taskbar()


## Окно копирования встаёт над окном `source`; остальной стол при этом доступен.
func show_copying(window: CopyWindow, source: DesktopWindow) -> void:
	_progress.add_child(window)
	var rect := Rect2(source.global_position - _progress.global_position, source.size)
	window.place_over(rect, windows_area())
	window.play_open()


## Новое окно по возможности не ложится на строку цели.
func beside_goal(at: Vector2, size: Vector2) -> Vector2:
	return WindowRules.beside(at, size, _tracker.reserved_rect(), windows_area())


## Место под окна; пока стол не разложен, это весь экран без панели задач.
func windows_area() -> Vector2:
	var area: Vector2 = _windows.size
	if area.x < WindowRules.SMALLEST_AREA.x or area.y < WindowRules.SMALLEST_AREA.y:
		area = get_viewport_rect().size - Vector2(0, _taskbar.custom_minimum_size.y)
	return area


func open_windows() -> Array[DesktopWindow]:
	var result: Array[DesktopWindow] = []
	for window: Variant in _open.values():
		if is_instance_valid(window):
			result.append(window as DesktopWindow)
	return result


func window_of(app_id: String) -> DesktopWindow:
	var window: DesktopWindow = _open.get(app_id) as DesktopWindow
	return window if is_instance_valid(window) else null


func _on_window_closed(window: DesktopWindow) -> void:
	_remembered[window.app_id] = Rect2(window.position, window.size)
	# При выключении окна закрываются сами одно за другим: дробь тут не нужна.
	if at_pc() and PcPower.is_on():
		UiSound.window(false)
	_open.erase(window.app_id)
	_taskbar.remove_window(window.app_id)
	_sync_taskbar()


func _sync_taskbar() -> void:
	for window: DesktopWindow in open_windows():
		_taskbar.set_window(window.app_id, window.title, window.is_focused, window.is_minimized,
				GameTheme.icon(window.icon_id, theme_id) if not window.icon_id.is_empty() else null)


func _on_taskbar_button(app_id: String) -> void:
	var window: DesktopWindow = window_of(app_id)
	if window == null:
		return
	if window.is_minimized:
		window.restore()
	elif window.is_focused:
		window.minimize()
	else:
		focus(window)


## Вырубился: реплика, экран гаснет, сон — и проснётся в комнате, а не за монитором
## (gameplay/needs.md, «Вырубание»).
func _on_passed_out() -> void:
	# Спрятанный стол (герой в комнате) не отвечает: занавес покажет комната.
	if not at_pc():
		return
	NeedsManager.claim_pass_out(self)
	_thoughts.forget()
	DialogueManager.hush()
	var curtain := PassOutCurtain.new()
	add_child(curtain)
	curtain.finished.connect(func() -> void:
		NeedsManager.sleep_after_pass_out()
		curtain.queue_free()
		leave_to(Screens.ROOM))
	curtain.play_falling_asleep()


func _on_menu(action: String) -> void:
	match action:
		"terminal":
			open_app("terminal")
		"files":
			open_app("files")
		"reboot":
			PcPower.reboot()
		"shut_down":
			shut_down()


## Отойти от ПК: кнопка справа на панели задач или Esc. Стол прячется, всё идёт фоном.
func leave_pc() -> void:
	if not at_pc():
		return
	# ПК перезагружается: окна закрыты, после загрузки стол всё равно собирается заново.
	if PcPower.is_booting():
		_leave_for_good()
	else:
		leave_to(Screens.ROOM)


## Esc — отойти от ПК, если клавишу не забрало окно (диалог, всплывающее меню).
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and at_pc() and not DialogueManager.is_active():
		get_viewport().set_input_as_handled()
		leave_pc()


## За ПК телефона на экране нет: всё нужное продублировано приложениями стола, а состояние
## (энергия, деньги) — в панели задач. Игра при этом идёт, инвентарь и сцена держатся на `in_game`.
func _attach_phone() -> void:
	PhoneOverlay.attach(self, _taskbar.custom_minimum_size.y, false)


func _exit_tree() -> void:
	PhoneOverlay.detach(self)


## Ручное сохранение. Итог — сообщением системы вверху стола (не мыслью героя).
func save_game() -> String:
	var error: String = SaveSystem.save(SaveSystem.SLOT_MANUAL)
	var notice: SystemNotice = find_child("SystemNotice", true, false) as SystemNotice
	if notice != null:
		notice.show_text(SaveSystem.result_text(error))
	return error


# --- Отойти от ПК и вернуться -------------------------------------------------------

## Выключить ПК из меню: стол не прячется, а закрывается насовсем, герой — в комнате.
func shut_down() -> void:
	# В комнату стол уйдёт сам, когда окна закроются и экран погаснет (`_leave_if_off`).
	PcPower.shut_down()


## ПК выключился и не грузится (перезагрузку прервали посреди установки): за столом сидеть не за
## Пауза между закрытием окон при выключении.
const CLOSE_STEP_SECONDS: float = 0.12

## чем — герой в комнате. Перезагрузка, которая идёт дальше, сюда не попадает: ПК уже грузится.
func _on_power_off() -> void:
	# Окна закрываются по одному и при выключении, и при перезагрузке (разработчик, 26.11.2026).
	await _close_windows_one_by_one()
	_leave_if_off()


func _leave_if_off() -> void:
	if not is_inside_tree() or PcPower.is_on() or PcPower.is_booting():
		return
	_leave_for_good()


## Игрок уходит от ПК: открытое письмо и файл он дочитал, ждущие мысли — сейчас.
func _finish_reading() -> void:
	var mail: DesktopWindow = window_of("mail")
	if mail != null:
		(mail.find_child("MailApp", true, false) as MailApp).put_away()
	_file_reading.finish()
	_thoughts.flush()


## Игрок закрыл «Блокнот» в трансляции.
func finish_file() -> void:
	_file_reading.finish()


## Уйти в комнату, не сохраняя стол.
func _leave_for_good() -> void:
	_finish_reading()
	if _kept == self:
		_kept = null
	_left_pc = true
	get_tree().change_scene_to_file(Screens.ROOM)


## Выключение (разработчик, 26.11.2026): окна закрываются по одному, потом экран гаснет
## (`BootOverlay`). Ждём, пока пройдёт минута выключения; часы стоят (тесты) — сразу.
func _close_windows_one_by_one() -> void:
	if not Clock.is_fast_forwarding():
		return
	for window: DesktopWindow in _windows.get_children().filter(func(n: Node) -> bool: return n is DesktopWindow):
		if is_instance_valid(window):
			window.close()
		await get_tree().create_timer(CLOSE_STEP_SECONDS).timeout
	# Выключение без загрузки — ждём, пока погаснет экран; перезагрузка идёт дальше сама.
	while is_inside_tree() and Clock.is_fast_forwarding() and not PcPower.is_booting():
		await get_tree().process_frame


## Собрать стол заново после загрузки ПК.
func _restart() -> void:
	if _kept == self:
		_kept = null
	get_tree().change_scene_to_file(Screens.DESKTOP)


## Герой сидит за этим столом (а не видит его на мониторе из комнаты).
func at_pc() -> bool:
	return is_inside_tree() and is_visible_in_tree() and not PcScreen.holds(self)


## Отойти от ПК: стол уходит на монитор (а не уничтожается) и глохнет, открывается другая сцена.
## Сцену меняем после того, как стол перестал быть текущей сценой, — иначе смена его освободит.
func leave_to(path: String) -> void:
	var tree: SceneTree = get_tree()
	if tree.current_scene == self:
		tree.current_scene = null
	hide_pc()
	_left_pc = path == Screens.ROOM
	tree.change_scene_to_file(path)


## Герой только что встал из-за ПК? Спрашивает открывшаяся комната, один раз: раньше неё событие
## `pc_left` услышал бы только спрятанный стол.
static func take_left() -> bool:
	var left: bool = _left_pc
	_left_pc = false
	return left


## Убрать стол из окна игры на экран монитора: не слышно, ввод не принимает. Время и логика при этом
## идут — трейс, фоновые задачи, таймеры головоломок (не успел — провал, как при выходе).
func hide_pc() -> void:
	if _kept != self:
		discard_kept()
	_finish_reading()
	_kept = self
	var root: Window = get_tree().root
	visible = false
	set_pc_sound(false)
	PhoneOverlay.detach(self)
	var screen := PcScreen.new()
	root.add_child(screen)
	get_parent().remove_child(self)
	screen.add_child(self)
	_dress_for_room(true)
	visible = true


## Вернуть спрятанный стол как был. Режим (аварийная консоль) перепроверяется: пока герой был в
## комнате, ПК могли починить флешкой.
func show_pc() -> void:
	# Скрыть и показать: окна узнают, что их снова видит игрок (чат отмечает прочитанное).
	visible = false
	if PcScreen.holds(self):
		var root: Window = get_tree().root
		get_parent().remove_child(self)
		root.add_child(self)
	_dress_for_room(false)
	visible = true
	set_pc_sound(true)
	_attach_phone()
	apply_mode()
	if _kept == self:
		_kept = null
	if is_instance_valid(_login):
		if _login.mode == PcLogin.LOGIN:
			PcPassword.take_login()
		_login.start()
	else:
		_refocus()


## Окно, с которым герой работал, снова принимает ввод.
func _refocus() -> void:
	for window: DesktopWindow in open_windows():
		if window.is_focused and not window.is_minimized:
			focus(window)
			return


## На мониторе в комнате — только то, что показывает сам ПК: без интерфейса игры.
func _dress_for_room(away: bool) -> void:
	_game_hud.visible = not away
	_goal_layer.visible = not away
	var back: Control = find_child("BackToRoom", true, false) as Control
	if back != null:
		back.visible = not away


## Сесть за ПК: вернуть спрятанный стол, а если его нет — собрать новый.
static func enter_pc(tree: SceneTree) -> void:
	if not is_instance_valid(_kept):
		_kept = null
		tree.change_scene_to_file(Screens.DESKTOP)
		return
	var desktop: Desktop = _kept
	var old: Node = tree.current_scene
	desktop.show_pc()
	tree.current_scene = desktop
	if old != null and old != desktop:
		old.queue_free()


static func kept() -> Desktop:
	return _kept if is_instance_valid(_kept) else null


## Герой отошёл от аварийной консоли (сломанная система, терминал работает).
static func kept_console() -> bool:
	return kept() != null and _kept.is_emergency() and Room.os_level() != Terminal.OS_OLD


## Экран для монитора в комнате. Стола ещё нет (загрузили сейв, включили ПК из комнаты) — собирается
## тот, за который герой сядет. null — показывать нечего: система не загрузилась (`BootOverlay`).
static func on_monitor(tree: SceneTree) -> PcScreen:
	if kept() == null:
		if not PcPower.is_on() or not Room.failed_screen().is_empty():
			return null
		var screen := PcScreen.new()
		tree.root.add_child(screen)
		_kept = (load(Screens.DESKTOP) as PackedScene).instantiate() as Desktop
		set_pc_sound(false)
		screen.add_child(_kept)
	return _kept.get_viewport() as PcScreen


## Новая игра или выход в меню: спрятанный стол прошлой игры уничтожается.
static func discard_kept() -> void:
	_left_pc = false
	if is_instance_valid(_kept):
		_kept.queue_free()
	_kept = null


## Звук ПК включить или заглушить (шина `PC` создаётся при первом обращении).
static func set_pc_sound(on: bool) -> void:
	var index: int = AudioServer.get_bus_index(PC_BUS)
	if index < 0:
		AudioServer.add_bus()
		index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, PC_BUS)
	AudioServer.set_bus_mute(index, not on)


static func pc_sound_on() -> bool:
	var index: int = AudioServer.get_bus_index(PC_BUS)
	return index < 0 or not AudioServer.is_bus_mute(index)


# --- Окна головоломки и удалённого сеанса ------------------------------------------

## Окно консоли подписывается на всё, что она может попросить у стола.
func _connect_view(view: TerminalView) -> void:
	view.puzzle_requested.connect(func(request: Dictionary) -> void: _puzzles.show(request, view))
	view.remote_requested.connect(func(request: Dictionary) -> void:
		if _remote.open(request, view):
			_widgets.place_remote())
	view.probe_requested.connect(func(request: Dictionary) -> void: _widgets.open_defense(str(request["node"])))
	view.edit_requested.connect(func(request: Dictionary) -> void: open_editor(request, view))
	view.result_shown.connect(_on_result_shown)
	view.ready.connect(view.focus_entry)


## Отладка: головоломка без взлома и без подключения (команда `play` в консоли F1).
## Итог в игру не попадает, возвращается числом слоёв через `practice_finished`.
signal practice_finished(gained: int)


func play_puzzle(kind: String, level: int, seed_value: int) -> bool:
	return _puzzles.play(kind, level, seed_value)


func has_puzzle_open() -> bool:
	return _puzzles.is_open()


## Действие мышью в трансляции — команда той же консоли (см. RemoteWindows).
func run_remote_command(line: String) -> String:
	return _remote.run_command(line)


## «Вставить» на своём столе: скачать файл из буфера трансляции.
func paste_to_own_desktop() -> void:
	_remote.paste()


## Команда выполнена: окна, карта и режим стола перечитывают состояние.
func _on_result_shown() -> void:
	_puzzles.close_stale()
	_remote.sync()
	_sync_taskbar()
	_widgets.sync()
	# Команда могла положить файл на стол или убрать ярлык; «Файлы» показывают свежий каталог.
	_fill_icons()
	var files: DesktopWindow = window_of("files")
	if files != null:
		(files.body.get_child(0) as HomeFiles).refresh()
	var map: DesktopWindow = window_of("map")
	if map != null:
		(map.body.get_child(0) as MapView).refresh()
	apply_mode()


# --- Аварийная консоль ----------------------------------------------------------

## Рабочий стол держится на x-server.sys и на ОС: нет их — вместо стола консоль на весь экран
## (hacking.md, «Свой ПК можно сломать»). Игрок видит, что натворил, и у него остаётся терминал.
func apply_mode() -> void:
	var report: Dictionary = Room.monitor(Filesystem.for_node(Network.HOME_ID))
	var broken: bool = not bool(report["desktop"])
	_rows.visible = not broken
	if broken and _emergency == null:
		_emergency = _make_emergency(report["lines"] as PackedStringArray) if bool(report["console"]) else _make_boot_error()
		add_child(_emergency)
		EventBus.emergency_console_shown.emit()
	elif not broken and _emergency != null:
		_emergency.queue_free()
		_emergency = null
	if not broken:
		_apply_login()


## Пароль своего ПК (`PcPassword`): не задан на хакерской ОС — «задайте пароль»; ПК только что
## загрузился — экран входа, где пароль печатается сам.
func _apply_login() -> void:
	if is_instance_valid(_login):
		return
	var what: String = ""
	if PcPassword.needs_setup():
		what = PcLogin.SETUP
	elif PcPassword.login_pending():
		# Экран входа на мониторе ждёт героя: загрузил сейв из комнаты — вход всё ещё впереди.
		if at_pc():
			PcPassword.take_login()
		what = PcLogin.LOGIN
	if what.is_empty():
		return
	_login = PcLogin.new(what)
	_login.finished.connect(func() -> void: GameSound.play("login"))
	add_child(_login)


func login_screen() -> PcLogin:
	return _login if is_instance_valid(_login) else null


func is_emergency() -> bool:
	return _emergency != null and is_instance_valid(_emergency)


## Система не загрузилась вовсе: тот же экран, что был на мониторе в комнате, без терминала.
func _make_boot_error() -> Control:
	var screen := BootErrorScreen.new()
	screen.show_lines(Room.failed_screen())
	screen.add_child(PassageButton.leave_pc(func() -> void: leave_to(Screens.ROOM)))
	return screen


func _make_emergency(lines: PackedStringArray) -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = Color(0, 0, 0)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(background)

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(box)

	var view := TerminalView.new()
	view.setup(terminal)
	view.print_lines(lines)
	_connect_view(view)
	box.add_child(view)
	# Под консолью остаётся полоса для плашки: на строку ввода она лечь не должна.
	var strip := Control.new()
	strip.custom_minimum_size.y = 72.0
	box.add_child(strip)
	root.add_child(PassageButton.leave_pc(func() -> void: leave_to(Screens.ROOM)))
	return root
