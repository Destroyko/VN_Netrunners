extends CanvasLayer
## Смартфон (docs/gameplay/devices.md, «Смартфон»): поверх сцены квартиры и рабочего стола.
## Убранного телефона на экране нет: о новом сообщает значок в интерфейсе комнаты (`HudIcons`). `Q` или
## значок — достать, телефон выезжает из-под нижнего края; `Q`, `Esc`, клик по строке состояния — убрать.
## Кнопка «домой» на рамке под экраном: из приложения — на домашний экран, с домашнего — убрать.
## `J` — сразу на «Задачах» (планировщик); на них же `J` убирает телефон.
##
## Правил здесь нет: приложения те же, что на ПК (данные одни), и читают свои системы.
## Телефон есть только в игре: сцена его «берёт» (`attach`) и «отдаёт» (`detach`); в главном
## меню и настройках его нет. Пока открыто меню игры, телефон спрятан.

## Размеры телефона — из рендера модели разработчика (`assets/ui/phone/phone_screen.json`,
## `tools/blockout/phone_frames.py`): экран 9:19 с закруглёнными углами. Интерфейс рисуется в экране
## шириной SCREEN_WIDTH логических пикселей, всё остальное пересчитывается от рендера.
const SCREEN_WIDTH: float = 360.0
const MARGIN: float = 12.0
const LAYOUT_PATH: String = "res://assets/ui/phone/phone_screen.json"
const MASK_PATH: String = "res://assets/ui/phone/phone_screen_mask.png"
const BEZEL_PATH: String = "res://assets/ui/phone/phone_%s.png"
## Запасные размеры, если рендера нет: пропорции прежнего замера.
const DEFAULT_LAYOUT: Dictionary = {"x": 75, "y": 111, "w": 680, "h": 1457, "image_w": 830, "image_h": 1700,
	"safe_inset": 30, "home_button": {"x": 361, "y": 1599, "w": 108, "h": 35}}
## Сколько места над телефоном остаётся значкам интерфейса, для экрана 720 px высотой: телефон — доля
## экрана, одинаковая на любом разрешении.
const TOP_SPACE: float = 66.0
const MIN_SCALE: float = 0.4
## Полоса «назад» внизу сцены (доля высоты 0.07): облачко стоит над ней.
const BACK_BAR: float = 50.0
const SLIDE_SECONDS: float = 0.28
const MAX_STEP: float = 1.0 / 30.0

## Без экрана (тесты) — сразу; тест самого движения включает анимацию.
static var animate: bool = DisplayServer.get_name() != "headless"

const APP_HOME: String = "home"
## Почту читают за ПК (разработчик, 25.12.2026): в письмах вложения и ответы, а папок и файлов в телефоне нет.
## Вернуть её в телефон — поставить true: значок, счётчик и открытие по уведомлению включатся вместе.
const HAS_MAIL: bool = false
## Значки домашнего экрана по порядку. `stub` — приложение следующих шагов: значок серый.
const APPS: Array[Dictionary] = [
	{"id": "messages", "title": "Сообщения"},
	{"id": "mail", "title": "Почта"},
	{"id": "bank", "title": "Банк"},
	{"id": "news", "title": "Новости"},
	{"id": "shop", "title": "Магазин"},
	{"id": "alarm", "title": "Будильник"},
	{"id": "tasks", "title": "Задачи"},
	{"id": "map", "title": "Карта", "stub": true},
]

var frame: Control
var _layout: Dictionary = {}
var _k: float = 1.0
var _bezel: TextureRect
var _bezel_phase: String = ""
var _screen_pos: Vector2 = Vector2.ZERO
var _screen_size: Vector2 = Vector2.ZERO
var _image_size: Vector2 = Vector2.ZERO
var _inset: float = 16.0
var _status_height: float = 34.0
var _status: PhoneStatus
## Сколько уведомлений видно сразу, как и за ПК.
const MAX_BANNERS: int = MessageToasts.MAX_SHOWN
## Просвет между уведомлениями стопки.
const BANNER_GAP: float = 8.0
## Уведомления у края, из-под которого выезжает телефон (когда герой не за ПК): снизу последнее, выше прежние.
var _banners: Array[PhoneBanner] = []
## Пришли во время разговора: покажутся, когда он закончится.
var _held: Array[Callable] = []
var _screen: MarginContainer
var _home_button: PhoneHomeButton
var _app: String = APP_HOME
var _open: bool = false
## Насколько телефон выехал: 0 — за нижним краем, 1 — на месте.
var _slide: float = 0.0
## Чья сцена сейчас держит телефон (null — телефона нет на экране).
var _owner: Node = null
var _bottom: float = 0.0
## Телефон показывается на экране у этой сцены (false — только держится для игры, см. attach).
var _phone_shown: bool = true


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_apply()
	EventBus.message_received.connect(func(uid: String, _id: String) -> void: _on_message(uid))
	# Интерфейс на время разговора прячется — телефон в руках тоже.
	EventBus.mail_received.connect(func(_uid: String, _id: String) -> void: _on_mail())
	EventBus.dialogue_started.connect(func(_id: String) -> void:
		_dismiss_banners()
		close())
	EventBus.dialogue_ended.connect(func(_id: String) -> void: _show_held())
	EventBus.game_loaded.connect(func(_slot: String) -> void: _held.clear())
	EventBus.game_started.connect(func() -> void: _held.clear())


## Новое сообщение: телефон под рукой и не открыт на «Сообщениях» — облачко внизу справа. За ПК телефона
## на экране нет — там уведомления показывает стол (`MessageToasts`).
func _on_message(uid: String) -> void:
	if not is_available() or (_open and _app == "messages"):
		return
	var entry: Dictionary = Messenger.entry(uid)
	if entry.is_empty():
		return
	var contact: String = Messenger.contact_of(entry)
	_notify(func(banner: PhoneBanner) -> void: banner.show_message(contact, MessagesApp.name_of(contact)))


func _on_mail() -> void:
	if not is_available() or (_open and _app == "mail"):
		return
	_notify(func(banner: PhoneBanner) -> void: banner.show_mail())


## В разговоре интерфейс спрятан — облачко подождёт его конца.
func _notify(show: Callable) -> void:
	if DialogueManager.is_active():
		_held.append(show)
		return
	show.call(_next_banner())
	_place_banners()


## Место для нового уведомления — внизу стопки. Свободного нет — уходит верхнее.
func _next_banner() -> PhoneBanner:
	var next: PhoneBanner = _banners[0]
	for one: PhoneBanner in _banners:
		if not one.visible:
			next = one
			break
	_banners.erase(next)
	_banners.append(next)
	return next


func _dismiss_banners() -> void:
	for one: PhoneBanner in _banners:
		one.dismiss()


func _show_held() -> void:
	if DialogueManager.is_continuing() or _held.is_empty():
		return
	# Больше трёх всё равно не поместится — остались бы последние.
	var shows: Array[Callable] = _held.slice(-MAX_BANNERS)
	_held.clear()
	if is_available():
		for show: Callable in shows:
			_notify(show)


## Открыть телефон сразу на чате собеседника (клик по уведомлению). Остальные сообщения видны там же.
func open_chat(contact: String) -> void:
	_dismiss_banners()
	open("messages")
	var app: MessagesApp = app_node() as MessagesApp
	if app != null:
		app.open_chat(contact)


# --- Кто держит телефон ----------------------------------------------------------------

## Сцена игры держит телефон. `bottom` — сколько места внизу занято (панель задач ПК).
## `phone_shown` — false: игра идёт, но телефона на экране нет (за ПК: всё нужное продублировано
## приложениями стола, 24.11.2026); Q и J тогда ничего не делают.
func attach(owner: Node, bottom: float = 0.0, phone_shown: bool = true) -> void:
	_owner = owner
	_bottom = bottom
	_phone_shown = phone_shown
	close()


func detach(owner: Node) -> void:
	if _owner != owner:
		return
	_owner = null
	close()


## Телефон можно достать.
func is_available() -> bool:
	return _phone_shown and in_game()


## Идёт игра (сцена держит телефон, меню не открыто), с телефоном на экране или без него.
## От этого зависят и другие слои игры, например инвентарь.
func in_game() -> bool:
	return is_instance_valid(_owner) and not Clock.is_paused_by(PauseMenu.PAUSE_REASON)


# --- Открыть и закрыть -----------------------------------------------------------------

func open(app: String = "") -> void:
	if not is_available():
		return
	_open = true
	show_app(app if not app.is_empty() else _app)


func close() -> void:
	if _open:
		# Кнопка под фокусом уезжает вместе с телефоном — пробел не должен её нажать.
		var focus: Control = get_viewport().gui_get_focus_owner()
		if focus != null and frame.is_ancestor_of(focus):
			focus.release_focus()
	_open = false
	_app = APP_HOME
	_apply()


## Кнопка «домой» на рамке: из приложения на домашний экран, с домашнего экрана — убрать телефон.
func press_home() -> void:
	if _open and _app != APP_HOME:
		show_app(APP_HOME)
	else:
		close()


func toggle() -> void:
	if _open:
		close()
	else:
		open()


## `J` и значок журнала: телефон сразу на «Задачах»; уже на них — убрать.
func toggle_tasks() -> void:
	if _open and _app == "tasks":
		close()
	else:
		open("tasks")


func is_open() -> bool:
	return _open


func current_app() -> String:
	return _app if _open else ""


## Будильник от объекта в мире: кровать даёт «Спать», скамейка — «Подождать».
func open_alarm(modes: PackedStringArray, sitting: bool = false) -> void:
	open("alarm")
	var alarm: AlarmApp = _screen.get_child(0) as AlarmApp if _screen.get_child_count() > 0 else null
	if alarm != null:
		alarm.set_modes(modes, sitting)


static func has_app(app: String) -> bool:
	return app != "mail" or HAS_MAIL


func show_app(app: String) -> void:
	if not has_app(app):
		app = APP_HOME
	var mail: MailApp = app_node() as MailApp
	if mail != null:
		mail.put_away()
	_app = app
	for child: Node in _screen.get_children():
		_screen.remove_child(child)
		child.queue_free()
	_screen.add_child(_make_app(app))
	_apply()


func _make_app(app: String) -> Control:
	match app:
		"messages":
			return MessagesApp.new()
		"mail":
			return MailApp.new()
		"bank":
			return BankApp.new()
		"news":
			return NewsApp.new()
		"shop":
			return ShopApp.new()
		"tasks":
			return PlannerApp.new()
		"alarm":
			var alarm := AlarmApp.new()
			alarm.rested.connect(func(_mode: String) -> void: close())
			return alarm
	return _home()


func _home() -> Control:
	var grid := GridContainer.new()
	grid.name = "Home"
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	for app: Dictionary in APPS:
		if not has_app(str(app["id"])):
			continue
		var button := Button.new()
		button.name = "App_" + str(app["id"])
		button.custom_minimum_size = Vector2(0, 72)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.text = str(app["title"]) + _badge(str(app["id"]))
		button.disabled = bool(app.get("stub", false))
		button.pressed.connect(show_app.bind(str(app["id"])))
		grid.add_child(button)
	return grid


func _badge(app: String) -> String:
	var count: int = 0
	if app == "messages":
		count = Messenger.unread_count()
	elif app == "mail":
		count = Mailbox.unread_count()
	return "\n● %d" % count if count > 0 else ""


func _apply() -> void:
	if not is_available():
		# Ушли со сцены, открыли меню игры или сели за ПК — телефона нет сразу, без движения.
		_open = false
		_slide = 0.0
		_dismiss_banners()
	elif not animate:
		_slide = 1.0 if _open else 0.0
	if _open:
		_dismiss_banners()
	# Пока телефон уезжает, его кнопки не нажимаются: двойной клик по «Спать» не усыпит дважды.
	frame.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED if _open else Control.MOUSE_BEHAVIOR_DISABLED
	_refresh_bezel()
	_place()


## Телефон — у правого края; высота — доля экрана, низ едет от-под края на своё место.
func _place() -> void:
	frame.visible = _slide > 0.0
	var view: Vector2 = get_viewport().get_visible_rect().size
	var unit: float = RoomHud.unit_for(view)
	var margin: float = MARGIN * unit
	var scale_now: float = maxf((view.y - _bottom - margin - TOP_SPACE * unit) / _image_size.y, MIN_SCALE)
	frame.scale = Vector2(scale_now, scale_now)
	var height: float = _image_size.y * scale_now
	var left: float = -margin - _image_size.x * scale_now
	# Быстро вначале, мягко в конце.
	var top: float = lerpf(0.0, -_bottom - margin - height, 1.0 - pow(1.0 - _slide, 3.0))
	frame.offset_left = left
	frame.offset_top = top
	frame.offset_right = left + _image_size.x
	frame.offset_bottom = top + _image_size.y
	_place_banners()


## Стопка — от правого нижнего угла вверх.
func _place_banners() -> void:
	if _banners.is_empty() or frame == null:
		return
	var unit: float = RoomHud.unit_for(get_viewport().get_visible_rect().size)
	var taken: float = _bottom + BACK_BAR * unit
	for i: int in range(_banners.size() - 1, -1, -1):
		_banners[i].fit(unit, MARGIN * unit, taken)
		if _banners[i].visible:
			taken += _banners[i].get_combined_minimum_size().y + BANNER_GAP * unit


## Рамка по времени суток комнаты: день, вечер или ночь (утро как день).
func _refresh_bezel() -> void:
	if _bezel == null:
		return
	var phase: String = Clock.time_of_day()
	phase = "day" if phase == "morning" else phase
	if phase == _bezel_phase:
		return
	_bezel_phase = phase
	var path: String = BEZEL_PATH % phase
	_bezel.texture = load(path) as Texture2D if ResourceLoader.exists(path) else null


# --- Ввод -------------------------------------------------------------------------------

func _process(delta: float) -> void:
	# Меню игры открылось или закрылось — телефон прячется и возвращается.
	if (_open or _slide > 0.0) and not is_available():
		_apply()
		return
	var target: float = 1.0 if _open else 0.0
	if _slide != target:
		_slide = move_toward(_slide, target, minf(delta, MAX_STEP) / SLIDE_SECONDS)
		_place()


## Esc закрывает открытый телефон раньше, чем его увидит сцена (иначе откроется меню игры).
func _input(event: InputEvent) -> void:
	if _open and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func _unhandled_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or not [KEY_Q, KEY_J].has(key.keycode):
		return
	# Пока печатают, буквы — это текст; пока идёт диалог, телефон не достать.
	if _typing_in_field() or DialogueManager.is_active() or not is_available():
		return
	get_viewport().set_input_as_handled()
	if key.keycode == KEY_Q:
		toggle()
	else:
		toggle_tasks()


func _typing_in_field() -> bool:
	var focus: Control = get_viewport().gui_get_focus_owner()
	return focus is LineEdit or focus is TextEdit


func _on_status_input(event: InputEvent) -> void:
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	if mouse != null and mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
		toggle()


# --- Сборка -----------------------------------------------------------------------------

func _load_layout() -> void:
	_layout = DEFAULT_LAYOUT.duplicate()
	if FileAccess.file_exists(LAYOUT_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT_PATH))
		if parsed is Dictionary:
			_layout.merge(parsed as Dictionary, true)
	_k = SCREEN_WIDTH / float(_layout["w"])
	_screen_pos = Vector2(float(_layout["x"]), float(_layout["y"])) * _k
	_screen_size = Vector2(float(_layout["w"]), float(_layout["h"])) * _k
	_image_size = Vector2(float(_layout["image_w"]), float(_layout["image_h"])) * _k
	_inset = ceilf(float(_layout["safe_inset"]) * _k)


func _build() -> void:
	_load_layout()
	frame = Control.new()
	frame.name = "Phone"
	# Телефон — на своём CanvasLayer, тема корневого окна сюда не доходит.
	frame.theme = GameTheme.build()
	# Телефон стоит на месте строки цели — пока он на экране, её нет.
	frame.add_to_group(QuestTracker.COVER_GROUP)
	frame.anchor_left = 1.0
	frame.anchor_right = 1.0
	frame.anchor_top = 1.0
	frame.anchor_bottom = 1.0
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)

	# Экран: скруглённая маска обрезает всё, что внутри (clip_children), поэтому приложения не
	# заходят за закруглённые углы; внутренние отступы — safe_inset рендера.
	var clip := TextureRect.new()
	clip.name = "ScreenClip"
	clip.position = _screen_pos
	clip.size = _screen_size
	clip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	clip.stretch_mode = TextureRect.STRETCH_SCALE
	if ResourceLoader.exists(MASK_PATH):
		clip.texture = load(MASK_PATH) as Texture2D
	clip.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	frame.add_child(clip)
	var back := ColorRect.new()
	back.color = GameTheme.color("background")
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.add_child(back)
	var pad := MarginContainer.new()
	pad.name = "Pad"
	pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, int(_inset))
	clip.add_child(pad)
	var column := VBoxContainer.new()
	pad.add_child(column)
	_status = PhoneStatus.new()
	_status.gui_input.connect(_on_status_input)
	_status.mouse_filter = Control.MOUSE_FILTER_STOP
	_status.tooltip_text = Loc.t("Телефон (Q)")
	_status.theme = DialogueSkin.hint_theme(RoomHud.unit_for(get_viewport().get_visible_rect().size))
	_status.custom_minimum_size = Vector2(0, _status_height)
	column.add_child(_status)
	_screen = MarginContainer.new()
	_screen.name = "Screen"
	_screen.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_screen.clip_contents = true
	column.add_child(_screen)
	_screen.add_child(_home())

	# Рамка корпуса поверх интерфейса: экран в ней вырезан, мышь она не трогает.
	_bezel = TextureRect.new()
	_bezel.name = "Bezel"
	_bezel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bezel.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bezel.stretch_mode = TextureRect.STRETCH_SCALE
	_bezel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_bezel)
	# Кнопка «домой» нарисована на корпусе; поверх неё — узел, который ловит клик (над рамкой).
	_home_button = PhoneHomeButton.new()
	_home_button.name = "HomeButton"
	_home_button.tooltip_text = Loc.t("Домой. На главном экране: убрать телефон (Q)")
	_home_button.theme = _status.theme
	_home_button.pressed.connect(press_home)
	var home: Dictionary = _layout.get("home_button", DEFAULT_LAYOUT["home_button"]) as Dictionary
	_home_button.place(Rect2(Vector2(float(home["x"]), float(home["y"])) * _k,
		Vector2(float(home["w"]), float(home["h"])) * _k))
	frame.add_child(_home_button)
	frame.size = _image_size
	for i: int in MAX_BANNERS:
		var one := PhoneBanner.new()
		one.chat_requested.connect(open_chat)
		# Почты в телефоне нет — щелчок только убирает уведомление.
		one.mail_requested.connect(func() -> void:
			if HAS_MAIL:
				open("mail"))
		one.visibility_changed.connect(func() -> void:
			if not one.visible:
				_place_banners())
		add_child(one)
		_banners.append(one)
	get_viewport().size_changed.connect(_apply)


# --- Для тестов --------------------------------------------------------------------------

func status() -> PhoneStatus:
	return _status


## Последнее уведомление.
func banner() -> PhoneBanner:
	return _banners.back() as PhoneBanner


func banner_count() -> int:
	return _banners.filter(func(one: PhoneBanner) -> bool: return one.visible).size()


func app_node() -> Control:
	return _screen.get_child(_screen.get_child_count() - 1) as Control if _screen.get_child_count() > 0 else null
