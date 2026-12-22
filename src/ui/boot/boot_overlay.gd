extends CanvasLayer
## Экран своего ПК, пока он выключается, загружается или ставит систему с флешки (шаг 7.5).
## Чёрный экран с текстом, как у настоящего железа, и полоской: минуты идут ускоренно
## (`Clock.fast_forward`), как у программы. Во время загрузки и установки — «Выключить питание»:
## установка прерывается без последствий (`PcPower.abort_boot`).
##
## Где его видно (баг разработчика 25.11.2026): в комнате — **на мониторе**, в перспективе экрана
## на фоне (углы — поле `screen` у объекта-монитора в данных локации, `ScreenQuad`); за ПК
## (перезагрузка со стола) — на весь экран. Сам экран рисуется в свой буфер (`SubViewport`).
##
## Клик по монитору во время загрузки (разработчик, 22.12.2026): герой садится за ПК — экран на весь
## вид, загрузка идёт дальше, в конце открывается стол (`sit_down`).
##
## Система не загрузилась (`Room.failed_screen`) — строки ошибки остаются на мониторе в комнате, пока
## ПК включён: отошёл и вернулся, загрузил сейв — они там же. Поэтому экран считается из состояния.
##
## Правил здесь нет: когда загрузка закончилась и что поставлено, решает `PcPower`; окно только
## показывает. Пока минуты не идут (часы стоят, тесты), экрана нет.

const SHUTDOWN: String = "shutdown"
const BOOT: String = "boot"
const INSTALL: String = "install"
## ПК включён, но система не загрузилась: только на мониторе в комнате.
const FAILED: String = "failed"
## Буфер экрана на мониторе в комнате. Крупнее — мельче текст на мониторе: при 640×400 строки
## растягивались почти до размера монитора (баг разработчика 25.11.2026).
const MONITOR_BUFFER: Vector2i = Vector2i(1280, 800)
## Запас по краю монитора, доля высоты вида (полтора пикселя при 1080).
const EDGE_SHARE: float = 0.0014
## Слой экрана: на мониторе в комнате — часть сцены, под инвентарём, телефоном и окнами
## (поверх них он ложился, баг разработчика 25.11.2026); за ПК — поверх всего.
const LAYER_MONITOR: int = 1
const LAYER_FULL: int = 70

## Загрузка как у настоящего железа (разработчик, 26.11.2026): сначала проверка комплектующих
## по-английски (доля пройденного → строка), потом заставка — название ОС по центру и бегущая
## полоска, как у Windows XP. Установка с флешки — те же проверки и строки установщика.
## Сведения BIOS в начале — как у настоящей платы (образец разработчика, 26.11.2026); производитель
## вымышленный.
const POST_LINES: Array = [
	[0.0, "KBIOS (C) 2019 Kestrel Systems, Inc."],
	[0.0, "KX-B450 ACPI BIOS Revision 0412"],
	[0.0, "CPU : 4-Core Processor @ 3.20GHz"],
	[0.0, " Speed : 3.20 GHz    Count : 4"],
	[0.0, ""],
	[0.01, "Press DEL to run Setup"],
	[0.01, "Press F8 for Boot Menu"],
	[0.02, "DDR4-2666 in Dual-Channel Mode"],
	[0.03, "Initializing USB Controllers .. Done."],
	[0.035, "16384MB OK"],
	[0.04, ""],
	[0.05, "CPU .................................... ok"],
	[0.10, "Memory test: 16384 MB .................. ok"],
	[0.18, "GPU .................................... ok"],
	[0.24, "SSD 512 GB ............................. ok"],
	[0.30, "Ethernet ............................... ok"],
	[0.35, "USB controller ......................... ok"],
	[0.40, "Audio .................................. ok"],
]
## Доля загрузки, после которой проверки сменяются заставкой.
const POST_SHARE: float = 0.55
const INSTALL_LINES: Array = [
	[0.0, "Boot device: USB"],
	[0.06, "установщик системы"],
	[0.1, "разметка диска .......... ок"],
	[0.25, "копирование файлов системы .........."],
	[0.7, "восстановление /sys .........."],
	[0.9, "настройка загрузчика .........."],
]
## Выключение: первая часть — окна закрываются по одному (это делает стол), вторая — гаснет экран.
const SHUTDOWN_FADE_FROM: float = 0.55
## Название обычной ОС на заставке (разработчик, 12.12.2026: Cirrus; старая ОС — её старая версия).
const OS_TITLE: String = "Cirrus"
## Хакерская ОС на заставке: логотип — голова лисы без надписи, имя пишет движок, чтобы смена
## названия не требовала перерисовки (разработчик, 02.12.2026: VulpeOS вместо HiddenFox).
const HACKER_LOGO: String = "res://assets/ui/icons/hacker/vulpeos_logo.png"
const HACKER_TITLE: String = "VulpeOS"
## Строки внизу экрана сведений BIOS.
const FOOTER_TEXT: String = "(C) Kestrel Systems, Inc.\n64-0412-000001-00101111-031519-Kx450-B0820000-K2PC"

var _mode: String = ""
var _buffer: SubViewport
var _display: TextureRect
var _text: RichTextLabel
var _bar: Label
var _console: Control
var _splash: Control
var _runner: Control
var _title: Label
var _logo: TextureRect
var _footer: Label
var _time: float = 0.0
## Доля общего отрезка, которую ещё занимает выключение (перезагрузка); 0 — сразу загрузка.
var _boot_from: float = 0.0
var _off: Button
var _perspective: ShaderMaterial
var _error: BootErrorScreen
var _leave: Button
## Герой сел за ПК, пока он загружается.
var _seated: bool = false
## Герой в месте, откуда монитора не видно: загрузка идёт без него.
var _away: bool = false
## Загрузка кончилась, стол открывается: экран держится, пока сцена не сменилась.
var _entering: bool = false
## Для какой сцены и состояния уже решено, есть ли на мониторе ошибка.
var _failed_key: String = ""
## Чем открыть стол; тест подменяет, чтобы не менять сцену.
var enter_pc: Callable = func() -> void: Desktop.enter_pc(get_tree())


func _ready() -> void:
	layer = LAYER_FULL
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_hide()
	EventBus.pc_boot_started.connect(_on_boot_started)
	EventBus.pc_power_changed.connect(func(on: bool) -> void:
		if not on and Clock.is_fast_forwarding():
			_show(SHUTDOWN))
	# Героя подняли из-за ПК: вырубился, сюжет перенёс в другое место.
	EventBus.passed_out.connect(stand_up)
	EventBus.location_entered.connect(func(_id: String) -> void: stand_up())


func mode() -> String:
	return _mode if _display.visible else ""


## Сесть за ПК посреди загрузки: экран крупно, загрузка продолжается.
func sit_down() -> void:
	_seated = PcPower.is_booting()
	if _seated:
		_place()


func stand_up() -> void:
	_seated = false


func is_seated() -> bool:
	return _seated


## Экран на мониторе в комнате (true) или на весь экран (false).
func on_monitor() -> bool:
	return _display.material != null


## Загрузка началась. Сразу после выключения (перезагрузка) минуты идут одним отрезком: первая
## его часть — ещё выключение, загрузка показывается после неё.
func _on_boot_started(install: bool, minutes: int) -> void:
	var shutdown_left: bool = _display.visible and _mode == SHUTDOWN
	_boot_from = 0.0
	if shutdown_left:
		var total: float = float(minutes) + float(_shutdown_minutes())
		_boot_from = float(_shutdown_minutes()) / total if total > 0.0 else 0.0
	_show(INSTALL if install else BOOT)


static func _shutdown_minutes() -> int:
	return int((DataLoader.balance().get("pc", {}) as Dictionary).get("shutdown_minutes", 1))


func _show(what: String) -> void:
	_mode = what
	_display.visible = true
	_error.visible = what == FAILED
	_off.visible = what != SHUTDOWN and what != FAILED
	_place()
	if what == FAILED:
		_display.modulate.a = 1.0
	else:
		_redraw()


func _hide() -> void:
	_display.visible = false
	_off.visible = false
	_leave.visible = false
	_seated = false
	_entering = false
	_failed_key = ""
	_mode = ""


## Есть ли что показать на мониторе, когда загрузка не идёт. Пересчёт — когда сменились сцена, место
## или состояние ПК, а не каждый кадр.
func _watch_failed() -> void:
	var scene: Node = get_tree().current_scene
	var key: String = "%d|%s|%s|%s" % [scene.get_instance_id() if scene != null else 0,
		Locations.current(), PcPower.is_on(), Room.os_level()]
	if key != _failed_key:
		_failed_key = key
		var lines: PackedStringArray = Room.failed_screen() if _monitor_quad().size() == 4 else PackedStringArray()
		if lines.is_empty():
			_mode = ""
			_display.visible = false
		else:
			_error.show_lines(lines)
			_show(FAILED)
	if _mode == FAILED:
		_place()


func _input(event: InputEvent) -> void:
	if not _seated or not (event is InputEventKey):
		return
	# Комната под экраном клавиш не получает: инвентарь открылся бы невидимым.
	if event.is_action_pressed("ui_cancel"):
		stand_up()
	elif (event as InputEventKey).keycode in [KEY_F1, KEY_F9]:
		return
	get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if _entering:
		if get_tree().current_scene is Desktop:
			_hide()
		return
	if not _display.visible or _mode == FAILED:
		_watch_failed()
		return
	# Разговор важнее экрана: он идёт в комнате, под этим слоем его не видно.
	if _seated and DialogueManager.is_active():
		stand_up()
	_time += _delta
	_runner.queue_redraw()
	# Минуты прошли (или их бросили) — экран больше не нужен: дальше стол или комната.
	if not Clock.is_fast_forwarding() and not PcPower.is_booting():
		if _seated and PcPower.is_on():
			_seated = false
			_entering = true
			_leave.visible = false
			_off.visible = false
			enter_pc.call()
			return
		_hide()
		_watch_failed()
		return
	_place()
	_redraw()


## Куда показывать: монитор текущей сцены, если он есть, иначе весь экран.
func _place() -> void:
	var view: Vector2 = _display.get_viewport_rect().size
	var quad: PackedVector2Array = _monitor_quad() if not _seated else PackedVector2Array()
	_leave.visible = _seated
	_away = quad.is_empty() and not _seated and _in_location()
	_display.self_modulate.a = 0.0 if _away else 1.0
	if quad.size() == 4:
		layer = LAYER_MONITOR
		_buffer.size = MONITOR_BUFFER
		var to_screen: Basis = ScreenQuad.square_to_quad(_over_edge(quad, view.y))
		_perspective.set_shader_parameter("screen_to_uv", to_screen.inverse())
		_perspective.set_shader_parameter("view_size", view)
		_display.material = _perspective
		_display.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Кнопка — под левым нижним углом монитора: в комнате игрок смотрит на ПК со стороны.
		_off.position = quad[3] + Vector2(0, 12)
	else:
		layer = LAYER_FULL
		_buffer.size = Vector2i(view)
		_display.material = null
		_display.mouse_filter = Control.MOUSE_FILTER_IGNORE if _away else Control.MOUSE_FILTER_STOP
		_off.position = view - _off.get_combined_minimum_size() - Vector2(48, 48)
		_leave.position = Vector2(48, view.y - _leave.get_combined_minimum_size().y - 48)


## Чуть шире экрана на фоне: иначе по краю остаётся светлая кайма включённого монитора.
func _over_edge(quad: PackedVector2Array, view_height: float) -> PackedVector2Array:
	var center: Vector2 = (quad[0] + quad[1] + quad[2] + quad[3]) / 4.0
	var grown := PackedVector2Array()
	for corner: Vector2 in quad:
		grown.append(corner + (corner - center).sign() * view_height * EDGE_SHARE)
	return grown


func _in_location() -> bool:
	var scene: Node = get_tree().current_scene
	return scene != null and scene.has_method("monitor_screen_quad")


func _monitor_quad() -> PackedVector2Array:
	var scene: Node = get_tree().current_scene if get_tree() != null else null
	if scene != null and scene.has_method("monitor_screen_quad"):
		return scene.call("monitor_screen_quad") as PackedVector2Array
	return PackedVector2Array()


func _redraw() -> void:
	var progress: float = Clock.fast_progress()
	var shutting: bool = _mode == SHUTDOWN or progress < _boot_from
	if _mode != SHUTDOWN and not shutting and _boot_from > 0.0:
		progress = (progress - _boot_from) / (1.0 - _boot_from)
	if shutting:
		if _mode != SHUTDOWN:
			progress = progress / _boot_from
		# Сначала стол закрывает окна, потом экран гаснет.
		_console.visible = false
		_splash.visible = false
		_footer.visible = false
		_off.visible = false
		_display.modulate.a = clampf((progress - SHUTDOWN_FADE_FROM) / (1.0 - SHUTDOWN_FADE_FROM), 0.0, 1.0)
		return
	_off.visible = not _away
	_display.modulate.a = 1.0
	var install: bool = _mode == INSTALL
	var splash: bool = not install and progress >= POST_SHARE
	_console.visible = not splash
	_footer.visible = not splash
	_splash.visible = splash
	# Заставка: у хакерской ОС — логотип и её имя, у обычной — только название.
	var hacker: bool = str(GameState.get_var_or("pc.os", "normal")) == "hacker"
	_logo.visible = hacker
	_title.text = HACKER_TITLE if hacker else OS_TITLE
	if splash:
		return
	var post: float = progress / POST_SHARE if not install else minf(1.0, progress * 6.0)
	var shown: PackedStringArray = []
	for line: Array in POST_LINES:
		if post >= float(line[0]) / POST_LINES[POST_LINES.size() - 1][0] * 0.9:
			shown.append(str(line[1]))
	if install:
		var plugged: Dictionary = Room.inserted()
		for line: Array in INSTALL_LINES:
			if progress >= float(line[0]):
				shown.append(Loc.t(str(line[1])))
		if not plugged.is_empty():
			shown.insert(mini(POST_LINES.size() + 1, shown.size()), Loc.t("носитель: %s") % Inventory.label_of(plugged))
		_bar.text = TerminalView.progress_text(progress).replace("[lb]", "[").replace("[rb]", "]")
	else:
		if post >= 0.95:
			shown.append(Loc.t("загружена тема: %s") % GameTheme.pc_theme_id())
		_bar.text = ""
	_text.text = "\n".join(shown)


## Цвет бегущей строки — как у логотипа ОС (разработчик, 26.11.2026); у обычной ОС — синий.
const HACKER_COLOR: Color = Color8(70, 107, 108)
const NORMAL_COLOR: Color = Color(0.35, 0.6, 1.0)


func _runner_color() -> Color:
	return HACKER_COLOR if str(GameState.get_var_or("pc.os", "normal")) == "hacker" else NORMAL_COLOR


## Бегущие блоки заставки: три квадрата едут слева направо по дорожке, снова и снова.
func _draw_runner() -> void:
	var track: Vector2 = _runner.size
	var block: float = track.y - 6.0
	var span: float = track.x + block * 3.0
	var head: float = fmod(_time * 140.0, span) - block * 3.0
	_runner.draw_rect(Rect2(Vector2.ZERO, track), _runner_color().lightened(0.2), false, 2.0)
	for i: int in 3:
		var x: float = head + i * (block + 4.0)
		if x > 2.0 and x + block < track.x - 2.0:
			_runner.draw_rect(Rect2(x, 3.0, block, block), _runner_color())


func _build() -> void:
	_buffer = SubViewport.new()
	_buffer.name = "ScreenBuffer"
	_buffer.size = MONITOR_BUFFER
	_buffer.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_buffer)
	var screen := ColorRect.new()
	screen.name = "BootScreen"
	screen.color = Color.BLACK
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_buffer.add_child(screen)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 48)
	screen.add_child(margin)
	_console = margin
	_splash = CenterContainer.new()
	_splash.name = "Splash"
	_splash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_splash.visible = false
	screen.add_child(_splash)
	var splash_column := VBoxContainer.new()
	splash_column.add_theme_constant_override("separation", 24)
	_splash.add_child(splash_column)
	_logo = TextureRect.new()
	_logo.name = "OsLogo"
	_logo.texture = load(HACKER_LOGO) as Texture2D
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo.custom_minimum_size = Vector2(200, 180)
	splash_column.add_child(_logo)
	_title = Label.new()
	_title.name = "OsTitle"
	_title.text = OS_TITLE
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_override("font", GameTheme.font("heading"))
	_title.add_theme_font_size_override("font_size", 40)
	_title.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
	splash_column.add_child(_title)
	_footer = Label.new()
	_footer.name = "Footer"
	_footer.text = FOOTER_TEXT
	_footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 48)
	_footer.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_footer.add_theme_font_override("font", GameTheme.font("mono"))
	_footer.add_theme_color_override("font_color", Color(0.78, 0.8, 0.82))
	screen.add_child(_footer)
	_runner = Control.new()
	_runner.name = "Runner"
	_runner.custom_minimum_size = Vector2(180, 18)
	_runner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_runner.draw.connect(_draw_runner)
	splash_column.add_child(_runner)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	var font: Font = GameTheme.font("mono")
	_text = RichTextLabel.new()
	_text.name = "Text"
	_text.fit_content = true
	_text.scroll_active = false
	_text.add_theme_font_override("normal_font", font)
	_text.add_theme_color_override("default_color", Color(0.78, 0.8, 0.82))
	column.add_child(_text)
	_bar = Label.new()
	_bar.name = "Bar"
	_bar.add_theme_font_override("font", font)
	_bar.add_theme_color_override("font_color", Color(0.78, 0.8, 0.82))
	column.add_child(_bar)

	_error = BootErrorScreen.new()
	_error.visible = false
	screen.add_child(_error)

	_display = TextureRect.new()
	_display.name = "Display"
	_display.set_anchors_preset(Control.PRESET_FULL_RECT)
	_display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_display.stretch_mode = TextureRect.STRETCH_SCALE
	_display.texture = _buffer.get_texture()
	add_child(_display)
	_perspective = ShaderMaterial.new()
	_perspective.shader = load("res://src/ui/boot/screen_quad.gdshader") as Shader

	_off = Button.new()
	_off.name = "PowerOff"
	_off.text = Loc.t("Выключить питание")
	_off.focus_mode = Control.FOCUS_NONE
	_off.pressed.connect(func() -> void: PcPower.abort_boot())
	add_child(_off)
	_leave = Button.new()
	_leave.name = "StandUp"
	_leave.text = Loc.t("Отойти от компьютера")
	_leave.focus_mode = Control.FOCUS_NONE
	_leave.visible = false
	_leave.pressed.connect(stand_up)
	add_child(_leave)
