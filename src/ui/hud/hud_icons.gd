class_name HudIcons
extends HBoxContainer
## Ряд справа вверху: деньги и значки — карта, журнал, телефон, инвентарь, меню игры (docs/gameplay/locations.md,
## «Интерфейс комнаты»). Под мышью — подпись и горячая клавиша, под самим значком. На телефоне — счётчик непрочитанного:
## свёрнутого телефона на экране нет, о новом сообщает значок.
##
## Правил здесь нет: клик — сигнал `pressed(id)`, что открыть, решает сцена.

signal pressed(id: String)

## Порядок — разработчика (22.12.2026). `stub` — раздела ещё нет: значок неактивный.
const ICONS: Array[Dictionary] = [
	{"id": "map", "node": "Map", "glyph": "citymap", "title": "Карта города", "stub": true},
	{"id": "journal", "node": "JournalIcon", "glyph": "journal", "title": "Журнал", "key": "J"},
	{"id": "phone", "node": "PhoneIcon", "glyph": "phone", "title": "Телефон", "key": "Q"},
	{"id": "inventory", "node": "InventoryIcon", "glyph": "inventory", "title": "Инвентарь", "key": "I"},
	{"id": "menu", "node": "Menu", "glyph": "menu", "title": "Меню игры", "key": "Esc"},
]
const BUTTON_SIZE: float = 42.0
const GLYPH_SIZE: float = 24.0
const GAP: float = 6.0
const CAPTION_FONT_SIZE: int = 14
const BADGE_FONT_SIZE: int = 11
const BADGE_SIZE: float = 17.0
## Сколько непрочитанного пишем числом; больше — «9+».
const BADGE_MAX: int = 9
const STUB_ALPHA: float = 0.4
## Подпись ложится поверх открытого телефона (слой 40).
const CAPTION_LAYER: int = 41

var money: MoneyPlate

var _unit: float = 1.0
var _buttons: Dictionary = {}
var _caption: PanelContainer
var _caption_text: Label
var _badge: Label


func _init() -> void:
	name = "HudIcons"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	money = MoneyPlate.new()
	add_child(money)
	for spec: Dictionary in ICONS:
		_add(spec)
	_badge = Label.new()
	_badge.name = "Badge"
	_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge.add_theme_font_override("font", GameTheme.font("heading"))
	_badge.add_theme_color_override("font_color", DialogueSkin.color("panel"))
	button("phone").add_child(_badge)
	# Подпись — своим слоем: под значками лежат место, строка цели и открытый телефон.
	var layer := CanvasLayer.new()
	layer.layer = CAPTION_LAYER
	add_child(layer)
	_caption = PanelContainer.new()
	_caption.name = "Caption"
	_caption.visible = false
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_caption)
	_caption_text = Label.new()
	_caption_text.add_theme_color_override("font_color", DialogueSkin.color("text"))
	_caption.add_child(_caption_text)
	fit(1.0)


func _ready() -> void:
	for sig: Signal in [EventBus.mail_received, EventBus.message_received, EventBus.mail_read]:
		sig.connect(func(_uid: String, _id: String) -> void: refresh_badge())
	EventBus.messages_read.connect(func(_contact: String) -> void: refresh_badge())
	visibility_changed.connect(_hide_caption)
	refresh_badge()


## Размеры под экран: `unit` — во сколько раз экран больше 1280×720.
func fit(unit: float) -> void:
	_unit = unit
	add_theme_constant_override("separation", roundi(GAP * unit))
	money.fit(unit, roundf(BUTTON_SIZE * unit))
	var pad: int = roundi((BUTTON_SIZE - GLYPH_SIZE) * 0.5 * unit)
	for key: String in _buttons:
		var control: Button = _buttons[key] as Button
		control.custom_minimum_size = (Vector2(BUTTON_SIZE, BUTTON_SIZE) * unit).round()
		var glyph: Control = control.get_node("Glyph") as Control
		glyph.offset_left = pad
		glyph.offset_top = pad
		glyph.offset_right = -pad
		glyph.offset_bottom = -pad
	_caption.add_theme_stylebox_override("panel", DialogueSkin.caption_box(unit))
	_caption_text.add_theme_font_size_override("font_size", roundi(CAPTION_FONT_SIZE * unit))
	var side: float = roundf(BADGE_SIZE * unit)
	_badge.add_theme_font_size_override("font_size", roundi(BADGE_FONT_SIZE * unit))
	_badge.custom_minimum_size = Vector2(side, side)
	_badge.add_theme_stylebox_override("normal", DialogueSkin.badge_box(side))
	_badge.size = Vector2(side, side)
	_badge.position = Vector2(roundf(BUTTON_SIZE * unit) - side * 0.7, -side * 0.3)


func refresh_badge() -> void:
	var count: int = PhoneStatus.unread_total()
	_badge.visible = count > 0
	_badge.text = str(count) if count <= BADGE_MAX else "%d+" % BADGE_MAX


func button(id: String) -> Button:
	return _buttons.get(id) as Button


func _add(spec: Dictionary) -> void:
	var control := Button.new()
	control.name = str(spec["node"])
	control.disabled = bool(spec.get("stub", false))
	# Без фокуса: иначе пробел после клика снова нажимал бы значок.
	control.focus_mode = Control.FOCUS_NONE
	DialogueSkin.style_icon_button(control)
	var glyph := TextureRect.new()
	glyph.name = "Glyph"
	glyph.texture = GameTheme.glyph(str(spec["glyph"]), GameTheme.DEFAULT_ID)
	glyph.set_anchors_preset(Control.PRESET_FULL_RECT)
	glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if control.disabled:
		glyph.modulate.a = STUB_ALPHA
	control.add_child(glyph)
	control.pressed.connect(func() -> void:
		_hide_caption()
		pressed.emit(str(spec["id"])))
	control.mouse_entered.connect(_show_caption.bind(spec))
	control.mouse_exited.connect(_hide_caption)
	add_child(control)
	_buttons[str(spec["id"])] = control


static func caption_of(spec: Dictionary) -> String:
	var title: String = Loc.t(str(spec["title"]))
	if bool(spec.get("stub", false)):
		return Loc.t("%s — пока недоступна") % title
	return "%s · %s" % [title, str(spec["key"])]


## Подпись — под значком, по его середине; у крайних значков не вылезает за край ряда.
func _show_caption(spec: Dictionary) -> void:
	_caption_text.text = caption_of(spec)
	_caption.visible = true
	_caption.reset_size()
	var icon: Rect2 = button(str(spec["id"])).get_global_rect()
	var left: float = minf(icon.get_center().x - _caption.size.x * 0.5, get_global_rect().end.x - _caption.size.x)
	_caption.position = Vector2(left, icon.end.y + 6.0 * _unit).round()


func _hide_caption() -> void:
	_caption.visible = false


# --- Для тестов --------------------------------------------------------------------------

func badge_text() -> String:
	return _badge.text if _badge.visible else ""


func caption_rect() -> Rect2:
	return _caption.get_rect()


func caption_text() -> String:
	return _caption_text.text if _caption.visible else ""
