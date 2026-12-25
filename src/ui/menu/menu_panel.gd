class_name MenuPanel
extends Panel
## Панель меню игры у левого края: главное меню, пауза, настройки, «Об игре» (docs/art/themes.md,
## «Меню игры»). Пункты — простым текстом, выбранный цветом акцента и с чертой слева. Тон и линия — как у
## панели реплики (`DialogueSkin`). Содержимое — столбец `rows` экрана; здесь только вид и размеры.

const WIDTH: float = 624.0
const WIDTH_NARROW: float = 440.0
const INSET: float = 90.0
const INSET_NARROW: float = 60.0
const TOP: float = 150.0
const TOP_LOW: float = 90.0
const ITEM_HEIGHT: float = 54.0
## Длинный столбец (настройки) поджимается до этих отступов, чтобы не уйти за нижний край.
const TOP_LEAST: float = 44.0
const GAP_LEAST: float = 6.0
const TITLE_LEAST: float = 44.0
const SPACER_LEAST: float = 4.0
const SECTION_LEAST: float = 28.0
const BOTTOM: float = 24.0
## Перед городом панель уходит в прозрачность вправо (выбрал разработчик 24.12.2026). Затемнение шире панели, чтобы
## край не читался. Доли ширины и плотность: у главного меню текст слева, у настроек поля стоят до правого края.
const VEIL_WIDTH: float = 1.25
const VEIL_STOPS: Array[float] = [0.0, 0.45, 0.72, 1.0]
const VEIL_MENU: Array[float] = [0.90, 0.76, 0.38, 0.0]
const VEIL_FIELDS: Array[float] = [0.92, 0.90, 0.84, 0.0]
const TITLE_SIZE: float = 34.0
const GAME_TITLE_SIZE: float = 55.0
const ITEM_SIZE: float = 26.0
const TEXT_SIZE: float = 18.0

var _rows: VBoxContainer
var _narrow: bool = false
## Своя копия темы: размер шрифта меню свой, а тема диалога меняет его под себя.
var _theme_copy: Theme
var _city: CityBackdrop
var _veil: TextureRect


## Поставить столбец `rows` экрана на панель. `backdrop` — поставить позади живой город
## (за паузой видна комната).
static func attach(screen: Control, rows: VBoxContainer, backdrop: bool = true, narrow: bool = false) -> MenuPanel:
	var panel := MenuPanel.new()
	panel.name = "MenuPanel"
	panel._rows = rows
	panel._narrow = narrow
	# До добавления в дерево: от города зависит вид самой панели.
	if backdrop:
		panel._city = add_city(screen)
	screen.add_child(panel)
	screen.move_child(panel, rows.get_index())
	if backdrop:
		EventBus.settings_changed.connect(panel._apply_settings)
	return panel


## Живой город позади всего экрана.
static func add_city(screen: Control) -> CityBackdrop:
	var back := ColorRect.new()
	back.name = "Backdrop"
	back.color = DialogueSkin.color("background")
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(back)
	screen.move_child(back, 0)
	var city: CityBackdrop = CityBackdrop.create(city_folder(), is_city_dark())
	city.name = "City"
	_animate_by_settings(city)
	back.add_child(city)
	return city


## За меню город без света. Без ночного набора показать его нечем.
static func is_city_dark() -> bool:
	return CityOutage.is_on() and CityBackdrop.has_set(CityBackdrop.FOLDER_NIGHT)


## Какой город за меню: после погасания — ночной; последний сейв сделан ночью — ночной, в остальное время суток и без сейвов — закат.
static func city_folder() -> String:
	if is_city_dark():
		return CityBackdrop.FOLDER_NIGHT
	var saves: Array = SaveSystem.list()
	if saves.is_empty() or not CityBackdrop.has_set(CityBackdrop.FOLDER_NIGHT):
		return CityBackdrop.FOLDER_MENU
	return city_folder_at(int(((saves[0] as Dictionary)["meta"] as Dictionary).get("minute", 12 * 60)))


static func city_folder_at(minute: int) -> String:
	return CityBackdrop.FOLDER_NIGHT if Clock.time_of_day(minute) == "night" else CityBackdrop.FOLDER_MENU


func _ready() -> void:
	if _city != null:
		_add_veil()
	_theme_copy = DialogueSkin.theme().duplicate() as Theme
	_rows.theme = _theme_copy
	set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	_rows.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_rows.grow_horizontal = Control.GROW_DIRECTION_END
	_rows.grow_vertical = Control.GROW_DIRECTION_END
	for child: Node in _rows.get_children():
		if _is_item(child):
			_wire(child as Button)
	for control: Control in _rows.find_children("*", "Control", true, false):
		if control is BaseButton or control is Slider:
			control.mouse_entered.connect(_on_hover.bind(control))
	get_viewport().size_changed.connect(fit)
	fit()


## Выключатель анимации действует сразу, прямо на экране настроек.
func _apply_settings() -> void:
	_animate_by_settings(_city)


static func _animate_by_settings(city: CityBackdrop) -> void:
	var settings := AppSettings.new()
	settings.load_from()
	if city.animated != settings.menu_animation:
		city.animated = settings.menu_animation


func fit() -> void:
	var unit: float = RoomHud.unit_for(get_viewport_rect().size)
	var width: float = roundf((WIDTH_NARROW if _narrow else WIDTH) * unit)
	var inset: float = roundf((INSET_NARROW if _narrow else INSET) * unit)
	offset_right = width
	var style: StyleBoxFlat = DialogueSkin.panel_box(unit)
	# Панель во всю высоту: линия только справа, срезать нечего.
	style.border_width_top = 0
	style.corner_radius_top_right = 0
	if _veil == null:
		add_theme_stylebox_override("panel", style)
	else:
		add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		_veil.offset_right = roundf(width * (VEIL_WIDTH - 1.0))
	_theme_copy.default_font_size = roundi(TEXT_SIZE * unit)
	_theme_copy.merge_with(DialogueSkin.hint_theme(unit))
	var game_title: bool = _rows.has_node("Subtitle")
	_rows.position = Vector2(inset, roundf((TOP if game_title or _narrow else TOP_LOW) * unit))
	_rows.size = Vector2(width - inset * 1.7, 0)
	_rows.add_theme_constant_override("separation", roundi((6.0 if game_title or _narrow else 12.0) * unit))
	for child: Node in _rows.get_children():
		if _is_item(child):
			_style_item(child as Button, unit)
		elif child.name == "Title":
			var title: Label = child as Label
			title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			title.add_theme_font_override("font", GameTheme.font("heading"))
			title.add_theme_font_size_override("font_size", roundi((GAME_TITLE_SIZE if game_title else TITLE_SIZE) * unit))
			# Под заголовком экрана — воздух; у названия игры его даёт подпись и отступ.
			title.custom_minimum_size.y = 0.0 if game_title else roundf(66 * unit)
		elif child.name == "Subtitle":
			(child as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			(child as Label).add_theme_color_override("font_color", DialogueSkin.color("text_dim"))
		elif child.name == "Spacer":
			(child as Control).custom_minimum_size.y = roundf(28 * unit)
	_squeeze.call_deferred(unit)


func _add_veil() -> void:
	_veil = TextureRect.new()
	_veil.name = "Veil"
	_veil.texture = veil_texture(VEIL_MENU if _rows.has_node("Subtitle") else VEIL_FIELDS)
	_veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_veil)


## Подложка, которая тает вправо. Ею же пользуются титры.
static func veil_texture(alphas: Array[float]) -> Texture2D:
	var tone: Color = DialogueSkin.color("panel")
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array(VEIL_STOPS)
	var colors := PackedColorArray()
	for alpha: float in alphas:
		colors.append(Color(tone, alpha))
	ramp.colors = colors
	var texture := GradientTexture2D.new()
	texture.gradient = ramp
	texture.width = 512
	texture.height = 4
	return texture


## Не помещается по высоте — сначала поднять столбец, потом сблизить строки.
func _squeeze(unit: float) -> void:
	var over: float = _rows.position.y + _rows.get_combined_minimum_size().y - (get_viewport_rect().size.y - BOTTOM * unit)
	if over <= 0.0:
		return
	var lift: float = clampf(_rows.position.y - TOP_LEAST * unit, 0.0, over)
	_rows.position.y -= ceilf(lift)
	over -= lift
	var gaps: int = maxi(1, _rows.get_child_count() - 1)
	var before: float = _rows.get_theme_constant("separation")
	var gap: float = before - ceilf(maxf(over, 0.0) / gaps)
	_rows.add_theme_constant_override("separation", roundi(maxf(gap, GAP_LEAST * unit)))
	over -= gaps * (before - _rows.get_theme_constant("separation"))
	if over > 0.0:
		_take_air(over, unit)
	# Столбец сам не сжимается, когда строкам нужно меньше места.
	_rows.size.y = 0.0


## Строки уже вплотную, а столбец всё ещё длинный: убавить воздух под заголовком, над разделами и над «Назад».
func _take_air(over: float, unit: float) -> void:
	var spare: Dictionary = {}
	var total: float = 0.0
	for child: Node in _rows.get_children():
		var least: float = TITLE_LEAST if child.name == "Title" else SPACER_LEAST if child.name == "Spacer" else SECTION_LEAST
		if child.name != "Title" and child.name != "Spacer" and not str(child.name).ends_with("Section"):
			continue
		var can: float = maxf(0.0, (child as Control).custom_minimum_size.y - least * unit)
		spare[child] = can
		total += can
	for child: Control in spare:
		child.custom_minimum_size.y -= ceilf(float(spare[child]) * minf(1.0, over / maxf(total, 1.0)))


## Пункт меню — обычная кнопка; выпадающие списки и переключатели остаются собой.
func _is_item(node: Node) -> bool:
	return node.get_class() == "Button"


## Касание при наведении — на всём, что в меню нажимается или двигается.
func _on_hover(control: Control) -> void:
	if not (control is BaseButton and (control as BaseButton).disabled):
		UiSound.hover()


## Мышь и клавиатура ведут один и тот же выбор: подсвечен всегда один пункт.
func _wire(button: Button) -> void:
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.mouse_entered.connect(func() -> void:
		if not button.disabled:
			button.grab_focus())


func _style_item(button: Button, unit: float) -> void:
	button.custom_minimum_size.y = roundf(ITEM_HEIGHT * unit)
	button.add_theme_font_size_override("font_size", roundi(ITEM_SIZE * unit))
	var accent: Color = DialogueSkin.color("accent")
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var box := StyleBoxFlat.new()
		box.draw_center = false
		box.border_width_left = roundi(3 * unit)
		box.border_color = accent if state == "focus" else Color(accent, 0.0)
		box.content_margin_left = roundf(20 * unit)
		button.add_theme_stylebox_override(state, box)
	button.add_theme_color_override("font_color", DialogueSkin.color("text"))
	for role: String in ["font_focus_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(role, accent)
	# На городе серый пункт теряется, там он светлее.
	var fade: float = 0.4 if _veil == null else 0.1
	button.add_theme_color_override("font_disabled_color", DialogueSkin.color("text_dim").lerp(DialogueSkin.color("panel"), fade))
