class_name GameTheme
extends RefCounted
## Темы оформления (docs/art/themes.md): тема — папка `data/themes/<id>/theme.json` (роли цветов, форма,
## цвета значков) и значки `assets/ui/icons/<id>/`. Темы MVP: `phone` (телефон, меню и комната), `standard`
## (обычный ПК), `hacker` (хакерская ОС). Игрок может скачать файл темы с чужого ПК и подменить свою (после
## перезагрузки тема ПК обновляется), поэтому тема выбирается данными: переменная `pc.theme` или по `pc.os`.
##
## Цвета берутся только через роли (`color`, `build`): тема целиком меняется сменой id. Шрифты — тоже роли
## (`font`): текст — IBM Plex Sans, заголовки, имена и код — IBM Plex Mono (решено 25.11.2026, OFL,
## `assets/fonts/`). Шрифты общие для всех тем: меняется цвет, а не начертание.

const THEMES_DIR: String = "res://data/themes"
const ICONS_DIR: String = "res://assets/ui/icons"
const DEFAULT_ID: String = "phone"
## Переменная GameState: id темы ПК, подменённой игроком ("" — по `pc.os`).
const VAR_PC_THEME: String = "pc.theme"
const PC_THEME_BY_OS: Dictionary = {"normal": "standard", "hacker": "hacker"}
const DEFAULT_COLORS: Dictionary = {
	"background": "#1C1E23", "panel": "#2E3A55", "panel_raised": "#46587A", "border": "#6E7B88",
	"text": "#E6EAEF", "text_dim": "#8D929B", "accent": "#E87B2E", "accent_alt": "#3FB3C4",
	"ok": "#3E9E5C", "warn": "#F0C330", "danger": "#D8453C",
}

## Тема, которой сейчас рисуются общие экраны (меню, комната, телефон). Окна ПК берут тему ПК отдельно.
static var current_id: String = DEFAULT_ID
## Разобранные описания и собранные Theme по id: окна пересобирают оформление при каждой смене фокуса,
## а файл темы во время игры не меняется.
static var _loaded: Dictionary = {}
static var _built: Dictionary = {}
static var _desk_icons: Dictionary = {}


## Цвет роли в теме `theme_id` (по умолчанию — общая). Нет роли — белый, чтобы ошибка была видна.
static func color(role: String, theme_id: String = "") -> Color:
	var colors: Dictionary = load_theme(theme_id if not theme_id.is_empty() else current_id).get("colors", DEFAULT_COLORS) as Dictionary
	if colors.has(role):
		return Color(str(colors[role]))
	return Color.WHITE


## Есть ли в теме необязательная роль. Роль `chrome` (тон панелей отдельно от листа окна) включает
## оформление с боковыми панелями; темы без неё выглядят как прежде.
static func has_role(role: String, theme_id: String) -> bool:
	return (load_theme(theme_id).get("colors", {}) as Dictionary).has(role)


## Цвет необязательной роли, а если темы она не задана — роли `fallback`.
static func color_or(role: String, fallback: String, theme_id: String) -> Color:
	return color(role if has_role(role, theme_id) else fallback, theme_id)


static func window_radius(theme_id: String) -> int:
	var shape: Dictionary = load_theme(theme_id).get("shape", {}) as Dictionary
	return int(shape.get("window_radius", int(shape.get("radius", 4)) + 1))


## Картинка фона рабочего стола; у темы её нет — null, стол заливается цветом `background`.
static func wallpaper(theme_id: String) -> Texture2D:
	var path: String = str(load_theme(theme_id).get("wallpaper", ""))
	return load(path) as Texture2D if not path.is_empty() and ResourceLoader.exists(path) else null


## Id темы ПК героя: подмена игрока, иначе по ОС (`pc.os`).
static func pc_theme_id() -> String:
	var custom: String = str(GameState.get_var_or(VAR_PC_THEME, ""))
	if not custom.is_empty() and theme_exists(custom):
		return custom
	return str(PC_THEME_BY_OS.get(str(GameState.get_var_or("pc.os", "normal")), "standard"))


static func theme_exists(theme_id: String) -> bool:
	return FileAccess.file_exists(THEMES_DIR.path_join(theme_id).path_join("theme.json"))


## Значок приложения в теме (без плашки на ПК, на плашке у телефона). Нет файла — null.
static func icon(icon_id: String, theme_id: String = "") -> Texture2D:
	var id: String = theme_id if not theme_id.is_empty() else current_id
	var kind: String = "tile" if bool((load_theme(id).get("icons", {}) as Dictionary).get("tiles", false)) else "glyph"
	var path: String = ICONS_DIR.path_join(id).path_join(kind).path_join(icon_id + ".svg")
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## Значок без плашки в любой теме (мелкие значки в списках и кнопках, где плашка лишняя). Нет — null.
static func glyph(icon_id: String, theme_id: String = "") -> Texture2D:
	var id: String = theme_id if not theme_id.is_empty() else current_id
	var path: String = ICONS_DIR.path_join(id).path_join("glyph").path_join(icon_id + ".svg")
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## Значок рабочего стола. С ролью `desk_tile` — на светлой плашке: тёмный значок не читается на обоях.
static func desk_icon(icon_id: String, theme_id: String) -> Texture2D:
	var plain: Texture2D = icon(icon_id, theme_id)
	if plain == null or not has_role("desk_tile", theme_id):
		return plain
	var key: String = theme_id + "/" + icon_id
	if _desk_icons.has(key):
		return _desk_icons[key] as Texture2D
	var mark: Image = plain.get_image()
	if mark == null:
		return plain
	var tile: Image = _svg_icon('<rect x="1" y="1" width="94" height="94" rx="23" fill="%s"/>' % _hex(color("desk_tile", theme_id)), 96).get_image()
	mark.convert(Image.FORMAT_RGBA8)
	tile.convert(Image.FORMAT_RGBA8)
	mark.resize(68, 68, Image.INTERPOLATE_LANCZOS)
	tile.blend_rect(mark, Rect2i(0, 0, 68, 68), Vector2i(14, 14))
	var result: Texture2D = ImageTexture.create_from_image(tile)
	_desk_icons[key] = result
	return result


const FONT_FILES: Dictionary = {
	"body": "res://assets/fonts/IBMPlexSans-Variable.ttf",
	"italic": "res://assets/fonts/IBMPlexSans-Italic-Variable.ttf",
	"mono": "res://assets/fonts/IBMPlexMono-Regular.ttf",
	"heading": "res://assets/fonts/IBMPlexMono-SemiBold.ttf",
}
## Знаки каомодзи, которых нет в IBM Plex. Без него их брал бы шрифт системы — на каждом компьютере свой.
const KAOMOJI_FONT: String = "res://assets/fonts/NotoKaomoji-Regular.ttf"
## Жирный — тот же переменный шрифт текста, отдельного файла нет.
const BOLD_WEIGHT: int = 700
static var _fonts: Dictionary = {}


## Шрифт роли: `body` — текст, `bold` — он же жирный, `italic` — мысли и пометки, `mono` — терминал и код, `heading` —
## заголовки окон, имена персонажей, названия программ. Нет файла — шрифт по умолчанию движка.
static func font(role: String) -> Font:
	if _fonts.has(role):
		return _fonts[role] as Font
	if role == "bold":
		var heavy := FontVariation.new()
		heavy.base_font = font("body")
		heavy.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): BOLD_WEIGHT}
		_fonts[role] = heavy
		return heavy
	var path: String = str(FONT_FILES.get(role, FONT_FILES["body"]))
	var loaded: Font = load(path) as Font if ResourceLoader.exists(path) else ThemeDB.fallback_font
	if ResourceLoader.exists(KAOMOJI_FONT):
		loaded.fallbacks = [load(KAOMOJI_FONT) as Font]
	_fonts[role] = loaded
	return loaded


static func build(theme_id: String = "") -> Theme:
	var id: String = theme_id if not theme_id.is_empty() else current_id
	if _built.has(id):
		return _built[id] as Theme
	var theme: Theme = _make(id)
	_built[id] = theme
	return theme


## Та же тема мельче или крупнее: шрифты, поля и отступы — настоящими размерами, а не сжатием картинки,
## поэтому буквы остаются чёткими. Так выглядит стол чужого ПК внутри трансляции.
static func scaled(theme_id: String, factor: float) -> Theme:
	if is_equal_approx(factor, 1.0):
		return build(theme_id)
	var key: String = "%s@%.2f" % [theme_id, factor]
	if _built.has(key):
		return _built[key] as Theme
	var theme: Theme = build(theme_id).duplicate() as Theme
	theme.default_font_size = scaled_font(factor)
	for type: String in theme.get_font_size_type_list():
		for name: String in theme.get_font_size_list(type):
			theme.set_font_size(name, type, roundi(theme.get_font_size(name, type) * factor))
	for type: String in theme.get_constant_type_list():
		for name: String in theme.get_constant_list(type):
			theme.set_constant(name, type, roundi(theme.get_constant(name, type) * factor))
	for type: String in theme.get_stylebox_type_list():
		for name: String in theme.get_stylebox_list(type):
			var box: StyleBox = theme.get_stylebox(name, type).duplicate() as StyleBox
			for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
				# Отрицательное поле — «как у рамки»: его не трогаем.
				if box.get_content_margin(side) > 0.0 and box.get("content_margin_" + ["left", "top", "right", "bottom"][side]) >= 0.0:
					box.set_content_margin(side, roundf(box.get_content_margin(side) * factor))
			theme.set_stylebox(name, type, box)
	_built[key] = theme
	return theme


## Обычный размер текста, умноженный на `factor`.
static func scaled_font(factor: float) -> int:
	return roundi(ThemeDB.fallback_font_size * factor)


static func _make(id: String) -> Theme:
	var theme := Theme.new()
	theme.default_font = font("body")
	var text: Color = color("text", id)
	var dim: Color = color("text_dim", id)
	var accent: Color = color("accent", id)
	var background: Color = color("background", id)
	var panel: Color = color("panel", id)
	var raised: Color = color("panel_raised", id)
	var border: Color = color("border", id)

	theme.set_color("font_color", "Label", text)
	# Вариации подписи для приложений: второстепенный текст, заголовок письма или новости, предупреждение.
	theme.set_type_variation("DimLabel", "Label")
	theme.set_color("font_color", "DimLabel", dim)
	theme.set_type_variation("HeaderLabel", "Label")
	theme.set_color("font_color", "HeaderLabel", text)
	theme.set_font_size("font_size", "HeaderLabel", 18)
	theme.set_type_variation("WarnLabel", "Label")
	theme.set_color("font_color", "WarnLabel", color("warn", id))
	theme.set_type_variation("DangerLabel", "Label")
	theme.set_color("font_color", "DangerLabel", color("danger", id))
	# Заголовок раздела списка (задачи) и своя реплика в переписке.
	theme.set_type_variation("SectionLabel", "Label")
	theme.set_color("font_color", "SectionLabel", accent)
	theme.set_type_variation("MineLabel", "Label")
	theme.set_color("font_color", "MineLabel", color("accent_alt", id))
	theme.set_type_variation("SmallLabel", "Label")
	theme.set_color("font_color", "SmallLabel", dim)
	theme.set_font_size("font_size", "SmallLabel", 12)
	theme.set_color("default_color", "RichTextLabel", text)
	var dark: bool = panel.get_luminance() < 0.4
	for kind: String in ["Button", "CheckBox", "CheckButton", "OptionButton", "MenuButton"]:
		theme.set_color("font_color", kind, text)
		theme.set_color("font_hover_color", kind, text)
		theme.set_color("font_pressed_color", kind, text)
		theme.set_color("font_hover_pressed_color", kind, text)
		theme.set_color("font_focus_color", kind, text)
		theme.set_color("font_disabled_color", kind, dim)
		theme.set_constant("h_separation", kind, 8)
	# Кнопка: заливка чуть выше тона панели, под мышью — тон плашки и рамка акцента, нажатая — темнее.
	var button_fill: Color = panel.lerp(raised, 0.45) if dark else panel.lerp(Color.WHITE, 0.5)
	for kind: String in ["Button", "OptionButton", "MenuButton"]:
		theme.set_stylebox("normal", kind, _button_box(button_fill, border, id))
		theme.set_stylebox("hover", kind, _button_box(raised, accent, id))
		theme.set_stylebox("pressed", kind, _button_box(raised.darkened(0.08), accent, id))
		theme.set_stylebox("hover_pressed", kind, _button_box(raised.darkened(0.08), accent, id))
		theme.set_stylebox("disabled", kind, _button_box(panel, border.lerp(panel, 0.5), id))
		theme.set_stylebox("focus", kind, cut_corners(_soft(_outline(accent, id), id), id))
	# Главное действие окна («Написать», «Оплатить», «Отправить»): заливка акцентом.
	var on_accent: Color = Color.WHITE if accent.get_luminance() < 0.6 else background
	theme.set_type_variation("AccentButton", "Button")
	theme.set_stylebox("normal", "AccentButton", _button_box(accent, accent, id))
	theme.set_stylebox("hover", "AccentButton", _button_box(accent.lightened(0.1), accent.lightened(0.1), id))
	theme.set_stylebox("pressed", "AccentButton", _button_box(accent.darkened(0.12), accent.darkened(0.12), id))
	theme.set_stylebox("hover_pressed", "AccentButton", _button_box(accent.darkened(0.12), accent.darkened(0.12), id))
	theme.set_stylebox("disabled", "AccentButton", _button_box(accent.lerp(panel, 0.6), accent.lerp(panel, 0.6), id))
	for role: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		theme.set_color(role, "AccentButton", on_accent)
	theme.set_color("font_disabled_color", "AccentButton", on_accent.lerp(panel, 0.4))
	# Кнопка без подложки (значки стола, пункты меню): фон появляется только под мышью.
	theme.set_type_variation("FlatButton", "Button")
	var clear := StyleBoxEmpty.new()
	clear.set_content_margin_all(6)
	theme.set_stylebox("normal", "FlatButton", clear)
	theme.set_stylebox("focus", "FlatButton", StyleBoxEmpty.new())
	theme.set_stylebox("disabled", "FlatButton", clear)
	theme.set_stylebox("hover", "FlatButton", _button_box(Color(raised, 0.6), Color(raised, 0.0), id, 6))
	theme.set_stylebox("pressed", "FlatButton", _button_box(raised, raised, id, 6))
	theme.set_stylebox("hover_pressed", "FlatButton", _button_box(raised, raised, id, 6))

	# Строка списка кнопкой (чаты, книги): вид кнопки, но углы прямые.
	theme.set_type_variation("ListRow", "Button")
	theme.set_stylebox("normal", "ListRow", _control_box(button_fill, border, id))
	theme.set_stylebox("hover", "ListRow", _control_box(raised, accent, id))
	theme.set_stylebox("pressed", "ListRow", _control_box(raised.darkened(0.08), accent, id))
	theme.set_stylebox("hover_pressed", "ListRow", _control_box(raised.darkened(0.08), accent, id))
	theme.set_stylebox("disabled", "ListRow", _control_box(panel, border.lerp(panel, 0.5), id))
	theme.set_stylebox("focus", "ListRow", _outline(accent, id))

	_add_panes(theme, id)

	# Флажки — свои значки по цветам темы, без стандартных из Godot.
	for kind: String in ["CheckBox", "CheckButton"]:
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			var none := StyleBoxEmpty.new()
			none.set_content_margin_all(4)
			if kind == "CheckButton":
				# Подпись переключателя — вровень с подписями соседних строк.
				none.content_margin_left = 0
				none.content_margin_right = 0
			theme.set_stylebox(state, kind, none)
	var tick: int = mini(3, button_radius(id))
	theme.set_icon("unchecked", "CheckBox", _svg_icon(
		'<rect x="1.5" y="1.5" width="15" height="15" rx="%d" fill="%s" stroke="%s" stroke-width="1.5"/>' % [tick, _hex(background), _hex(border)]))
	theme.set_icon("checked", "CheckBox", _svg_icon(
		'<rect x="1.5" y="1.5" width="15" height="15" rx="%d" fill="%s" stroke="%s" stroke-width="1.5"/>' % [tick, _hex(accent), _hex(accent)]
		+ '<path d="M5 9.5 L8 12.5 L13 6" fill="none" stroke="%s" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>' % _hex(on_accent)))
	theme.set_icon("radio_unchecked", "CheckBox", _svg_icon(
		'<circle cx="9" cy="9" r="7.5" fill="%s" stroke="%s" stroke-width="1.5"/>' % [_hex(background), _hex(border)]))
	theme.set_icon("radio_checked", "CheckBox", _svg_icon(
		'<circle cx="9" cy="9" r="7.5" fill="%s" stroke="%s" stroke-width="1.5"/><circle cx="9" cy="9" r="3.5" fill="%s"/>' % [_hex(background), _hex(accent), _hex(accent)]))
	theme.set_icon("unchecked_disabled", "CheckBox", theme.get_icon("unchecked", "CheckBox"))
	theme.set_icon("checked_disabled", "CheckBox", theme.get_icon("checked", "CheckBox"))
	theme.set_icon("arrow", "OptionButton", _svg_icon(
		'<path d="M5 7 L9 11 L13 7" fill="none" stroke="%s" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>' % _hex(dim)))

	# Переключатель и ползунок — той же формы, что и всё внутри окна.
	for on: bool in [false, true]:
		var knob: Texture2D = _svg_icon('<rect x="1" y="7" width="38" height="20" rx="%d" fill="%s" stroke="%s" stroke-width="1.5"/><rect x="%d" y="11" width="12" height="12" rx="%d" fill="%s"/>' % [
			tick * 3, _hex(accent if on else background), _hex(accent if on else border), 23 if on else 5, tick * 2, _hex(on_accent if on else dim)], 40)
		var state_name: String = "checked" if on else "unchecked"
		for suffix: String in ["", "_disabled", "_mirrored", "_disabled_mirrored"]:
			theme.set_icon(state_name + suffix, "CheckButton", knob)
	var rail := StyleBoxFlat.new()
	rail.bg_color = background
	rail.border_color = border
	rail.set_border_width_all(1)
	rail.set_corner_radius_all(tick)
	rail.content_margin_top = 4
	rail.content_margin_bottom = 4
	var filled := rail.duplicate() as StyleBoxFlat
	filled.bg_color = accent
	filled.border_color = accent
	theme.set_stylebox("slider", "HSlider", rail)
	theme.set_stylebox("grabber_area", "HSlider", filled)
	theme.set_stylebox("grabber_area_highlight", "HSlider", filled)
	for grabber: String in ["grabber", "grabber_highlight", "grabber_disabled"]:
		theme.set_icon(grabber, "HSlider", _svg_icon('<rect x="4" y="0" width="10" height="18" rx="%d" fill="%s"/>' % [tick, _hex(text)]))

	# Полосы прокрутки — тонкие, ползунок цвета рамки, под мышью темнее, при перетаскивании акцент.
	for kind: String in ["VScrollBar", "HScrollBar"]:
		var track := StyleBoxFlat.new()
		track.bg_color = Color(0, 0, 0, 0)
		track.set_content_margin_all(2)
		theme.set_stylebox("scroll", kind, track)
		theme.set_stylebox("scroll_focus", kind, track)
		theme.set_stylebox("grabber", kind, _pill(border, id))
		theme.set_stylebox("grabber_highlight", kind, _pill(dim, id))
		theme.set_stylebox("grabber_pressed", kind, _pill(accent, id))
		for icon: String in ["increment", "decrement", "increment_highlight", "decrement_highlight", "increment_pressed", "decrement_pressed"]:
			theme.set_icon(icon, kind, _svg_icon("", 2))
	var line := StyleBoxLine.new()
	line.color = border.lerp(panel, 0.3)
	line.thickness = 1
	theme.set_stylebox("separator", "HSeparator", line)
	theme.set_constant("separation", "HSeparator", 9)
	var vline := StyleBoxLine.new()
	vline.color = line.color
	vline.vertical = true
	theme.set_stylebox("separator", "VSeparator", vline)
	theme.set_constant("separation", "VSeparator", 9)

	theme.set_stylebox("panel", "PanelContainer", _box(panel, border, id))
	theme.set_stylebox("panel", "Panel", _box(panel, border, id))
	# Само окно или отдельная плашка на экране.
	theme.set_type_variation("WindowPanel", "PanelContainer")
	theme.set_stylebox("panel", "WindowPanel", cut_corners(_box(panel, border, id), id))

	theme.set_color("font_color", "LineEdit", text)
	theme.set_color("caret_color", "LineEdit", accent)
	theme.set_color("selection_color", "LineEdit", raised)
	theme.set_color("font_placeholder_color", "LineEdit", dim)
	theme.set_color("clear_button_color", "LineEdit", dim)
	theme.set_color("clear_button_color_pressed", "LineEdit", accent)
	var field: Color = background if dark else panel.lerp(Color.WHITE, 0.6)
	theme.set_stylebox("normal", "LineEdit", _control_box(field, border, id, 8))
	theme.set_stylebox("focus", "LineEdit", _control_box(field, accent, id, 8))
	theme.set_stylebox("read_only", "LineEdit", _control_box(panel, border, id, 8))

	# Списки и текстовые поля внутри окон (почта, файлы, блокнот): тон вдавленной области, без серого по умолчанию.
	var inset: StyleBoxFlat = _box(field, border.lerp(panel, 0.3), id)
	inset.set_content_margin_all(6)
	theme.set_stylebox("panel", "ItemList", inset)
	theme.set_stylebox("focus", "ItemList", _outline(accent, id))
	theme.set_stylebox("selected", "ItemList", _control_box(raised, raised, id, 6))
	theme.set_stylebox("selected_focus", "ItemList", _control_box(raised, raised, id, 6))
	theme.set_stylebox("hovered", "ItemList", _control_box(Color(raised, 0.45), Color(raised, 0.0), id, 6))
	theme.set_stylebox("cursor", "ItemList", StyleBoxEmpty.new())
	theme.set_stylebox("cursor_unfocused", "ItemList", StyleBoxEmpty.new())
	theme.set_color("guide_color", "ItemList", Color(0, 0, 0, 0))
	theme.set_color("font_color", "ItemList", text)
	theme.set_color("font_selected_color", "ItemList", text)
	# Выбранная строка под курсором: у Godot свой цвет и плашка, по умолчанию белый текст —
	# на светлой теме название пропадало (баг разработчика 25.11.2026).
	theme.set_color("font_hovered_color", "ItemList", text)
	theme.set_color("font_hovered_selected_color", "ItemList", text)
	theme.set_stylebox("hovered_selected", "ItemList", _control_box(raised, raised, id, 6))
	theme.set_stylebox("hovered_selected_focus", "ItemList", _control_box(raised, raised, id, 6))
	theme.set_color("font_hovered_color", "ItemList", text)
	theme.set_constant("v_separation", "ItemList", 6)
	theme.set_stylebox("normal", "TextEdit", inset)
	theme.set_stylebox("panel", "Tree", inset)
	_add_tree(theme, id)
	# Карточка внутри окна (баланс в банке): тон поля, поля по сетке.
	var card: StyleBoxFlat = _box(field, border.lerp(panel, 0.3), id)
	card.set_content_margin_all(12)
	theme.set_type_variation("CardPanel", "PanelContainer")
	theme.set_stylebox("panel", "CardPanel", card)
	theme.set_color("font_color", "Tree", text)
	theme.set_stylebox("read_only", "TextEdit", inset)
	theme.set_stylebox("focus", "TextEdit", _box(field, accent, id))
	theme.set_color("font_color", "TextEdit", text)
	theme.set_color("font_readonly_color", "TextEdit", text)
	theme.set_color("caret_color", "TextEdit", accent)
	theme.set_color("selection_color", "TextEdit", raised)

	theme.set_stylebox("background", "ProgressBar", _box(background, border, id))
	theme.set_stylebox("fill", "ProgressBar", _box(accent, accent, id, 0))
	theme.set_color("font_color", "ProgressBar", text)

	# «Пуск» и контекстные меню — в тоне панели, пункт под мышью — тон плашки.
	var popup: StyleBoxFlat = cut_corners(_box(panel, border, id), id)
	popup.set_content_margin_all(6)
	popup.shadow_color = Color(0, 0, 0, 0.3 if dark else 0.15)
	popup.shadow_size = 8
	popup.shadow_offset = Vector2(0, 3)
	theme.set_stylebox("panel", "PopupMenu", popup)
	theme.set_stylebox("panel", "PopupPanel", popup)
	theme.set_stylebox("hover", "PopupMenu", _control_box(raised, raised, id, 6))
	theme.set_stylebox("separator", "PopupMenu", line)
	theme.set_constant("item_start_padding", "PopupMenu", 10)
	theme.set_constant("item_end_padding", "PopupMenu", 16)
	theme.set_color("font_color", "PopupMenu", text)
	theme.set_color("font_hover_color", "PopupMenu", text)
	theme.set_color("font_disabled_color", "PopupMenu", dim)
	theme.set_constant("v_separation", "PopupMenu", 8)

	# Подсказка — тёмная плашка на светлой теме. На тёмной — приподнятая, с рамкой: иначе сливается
	# с ячейками и полями под ней.
	var tip: StyleBoxFlat = cut_corners(_box(raised if dark else text, border if dark else text, id), id)
	tip.content_margin_left = 8
	tip.content_margin_right = 8
	tip.content_margin_top = 4
	tip.content_margin_bottom = 4
	theme.set_stylebox("panel", "TooltipPanel", tip)
	theme.set_color("font_color", "TooltipLabel", text if dark else background)
	return theme


## Дерево папок и таблица файлов. По умолчанию у `Tree` серые плашки и белые стрелки движка.
static func _add_tree(theme: Theme, id: String) -> void:
	var text: Color = color("text", id)
	var dim: Color = color("text_dim", id)
	var raised: Color = color("panel_raised", id)
	var picked: StyleBoxFlat = _control_box(raised, raised, id, 6)
	for state: String in ["selected", "selected_focus", "hovered_selected", "hovered_selected_focus"]:
		theme.set_stylebox(state, "Tree", picked)
	theme.set_stylebox("hovered", "Tree", _control_box(Color(raised, 0.45), Color(raised, 0.0), id, 6))
	for state: String in ["focus", "cursor", "cursor_unfocused"]:
		theme.set_stylebox(state, "Tree", StyleBoxEmpty.new())
	for role: String in ["font_selected_color", "font_hovered_color", "font_hovered_selected_color"]:
		theme.set_color(role, "Tree", text)
	theme.set_color("guide_color", "Tree", Color(0, 0, 0, 0))
	theme.set_constant("draw_guides", "Tree", 0)
	theme.set_constant("v_separation", "Tree", 6)
	theme.set_constant("h_separation", "Tree", 6)
	theme.set_constant("item_margin", "Tree", 16)
	var stroke: String = '<path d="%s" fill="none" stroke="' + _hex(dim) + '" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/>'
	theme.set_icon("arrow", "Tree", _svg_icon(stroke % "M3 4.5 L6 7.5 L9 4.5", 12))
	theme.set_icon("arrow_collapsed", "Tree", _svg_icon(stroke % "M4.5 3 L7.5 6 L4.5 9", 12))
	# Заголовки столбцов — строкой с линией снизу, без вида кнопок: нажимать на них незачем.
	var title := StyleBoxFlat.new()
	title.bg_color = color("panel", id)
	title.border_color = color("border", id)
	title.border_width_bottom = 1
	title.content_margin_left = 6
	title.content_margin_top = 4
	title.content_margin_bottom = 4
	for state: String in ["title_button_normal", "title_button_hover", "title_button_pressed"]:
		theme.set_stylebox(state, "Tree", title)
	theme.set_color("title_button_color", "Tree", dim)
	theme.set_font("title_button_font", "Tree", font("body"))
	# Половины окна «Файлов»: дерево — в тоне боковой панели, таблица — лист до самой рамки.
	theme.set_type_variation("FolderTree", "Tree")
	theme.set_type_variation("FileTable", "Tree")
	theme.set_type_variation("FileStatus", "PanelContainer")
	theme.set_stylebox("panel", "FileStatus", StyleBoxEmpty.new())
	if not has_role("chrome", id):
		return
	var side := StyleBoxFlat.new()
	side.bg_color = color("chrome", id)
	side.border_color = color("border", id)
	side.border_width_right = 1
	side.border_width_top = 1
	side.set_content_margin_all(6)
	theme.set_stylebox("panel", "FolderTree", side)
	var sheet := StyleBoxFlat.new()
	sheet.bg_color = color("panel", id)
	sheet.border_color = color("border", id)
	sheet.border_width_top = 1
	sheet.set_content_margin_all(1)
	theme.set_stylebox("panel", "FileTable", sheet)
	var status := StyleBoxFlat.new()
	status.bg_color = color("chrome", id)
	status.border_color = color("border", id)
	status.border_width_top = 1
	theme.set_stylebox("panel", "FileStatus", status)


## Части окна с боковой панелью: `SidePanel` — список, `ReaderPanel` — лист справа, `RowButton` — строка
## списка, `TaskCard` — карточка задачи, `BubbleLabel` и `MyBubbleLabel` — реплики переписки. В теме без роли `chrome` они невидимы и ведут себя как прежние отступы и `FlatButton`.
static func _add_panes(theme: Theme, id: String) -> void:
	theme.set_type_variation("SidePanel", "PanelContainer")
	theme.set_type_variation("ReaderPanel", "PanelContainer")
	theme.set_type_variation("RowButton", "FlatButton")
	theme.set_type_variation("TaskCard", "PanelContainer")
	theme.set_type_variation("TodayLabel", "Label")
	theme.set_type_variation("BubbleLabel", "Label")
	theme.set_type_variation("MyBubbleLabel", "MineLabel")
	if not has_role("chrome", id):
		theme.set_stylebox("panel", "SidePanel", StyleBoxEmpty.new())
		theme.set_stylebox("panel", "ReaderPanel", StyleBoxEmpty.new())
		theme.set_stylebox("panel", "TaskCard", StyleBoxEmpty.new())
		var lit: Color = color("panel_raised", id)
		theme.set_stylebox("hover", "RowButton", _control_box(Color(lit, 0.6), Color(lit, 0.0), id, 6))
		theme.set_stylebox("pressed", "RowButton", _control_box(lit, lit, id, 6))
		theme.set_stylebox("hover_pressed", "RowButton", _control_box(lit, lit, id, 6))
		return
	var border: Color = color("border", id)
	var accent: Color = color("accent", id)
	var wash: Color = color("panel_raised", id)
	var side := StyleBoxFlat.new()
	side.bg_color = color("chrome", id)
	side.border_color = border
	side.border_width_right = 1
	theme.set_stylebox("panel", "SidePanel", side)
	var reader := StyleBoxEmpty.new()
	reader.set_content_margin_all(16)
	reader.content_margin_top = 12
	theme.set_stylebox("panel", "ReaderPanel", reader)
	var row := StyleBoxFlat.new()
	row.bg_color = Color(wash, 0.0)
	row.border_color = border
	row.border_width_bottom = 1
	row.content_margin_left = 12
	row.content_margin_right = 12
	row.content_margin_top = 8
	row.content_margin_bottom = 8
	var row_hover := row.duplicate() as StyleBoxFlat
	row_hover.bg_color = Color(wash, 0.55)
	var row_on := StyleBoxFlat.new()
	row_on.bg_color = wash
	row_on.border_color = accent
	row_on.border_width_left = 3
	row_on.content_margin_left = 12
	row_on.content_margin_right = 12
	row_on.content_margin_top = 8
	row_on.content_margin_bottom = 8
	theme.set_stylebox("normal", "RowButton", row)
	theme.set_stylebox("hover", "RowButton", row_hover)
	theme.set_stylebox("pressed", "RowButton", row_on)
	theme.set_stylebox("hover_pressed", "RowButton", row_on)
	for role: String in ["font_pressed_color", "font_hover_pressed_color"]:
		theme.set_color(role, "FlatButton", accent)
	theme.set_font_size("font_size", "HeaderLabel", 22)
	var card: StyleBoxFlat = _box(color("chrome", id), border, id)
	card.set_content_margin_all(12)
	theme.set_stylebox("panel", "TaskCard", card)
	var today: StyleBoxFlat = _soft(_control_box(wash, wash, id, 8), id)
	today.content_margin_top = 2
	today.content_margin_bottom = 2
	theme.set_stylebox("normal", "TodayLabel", today)
	theme.set_color("font_color", "TodayLabel", accent)
	theme.set_stylebox("normal", "BubbleLabel", _soft(_control_box(color("chrome", id), border, id, 10), id))
	theme.set_stylebox("normal", "MyBubbleLabel", _soft(_control_box(wash, wash, id, 10), id))
	theme.set_color("font_color", "MyBubbleLabel", color("text", id))


## Срез угла темы, px; 0 — тема без срезов, углы по `radius`.
static func corner_cut(theme_id: String) -> int:
	return int((load_theme(theme_id).get("shape", {}) as Dictionary).get("cut", 0))


## Скругление темы. У темы со срезами его нет: всё внутри окна, кроме кнопок, — с прямыми углами
## (docs/art/themes.md, «Углы»).
static func corner_radius(theme_id: String) -> int:
	if corner_cut(theme_id) > 0:
		return 0
	return int((load_theme(theme_id).get("shape", {}) as Dictionary).get("radius", 4))


## Скругление кнопок, флажков, ползунков и облачков переписки: в обычной ОС поля прямые, а кнопки мягче
## (docs/art/themes.md, «Углы»). Не задано — как у всего остального.
static func button_radius(theme_id: String) -> int:
	if corner_cut(theme_id) > 0:
		return 0
	var shape: Dictionary = load_theme(theme_id).get("shape", {}) as Dictionary
	return int(shape.get("button_radius", shape.get("radius", 4)))


static func _soft(box: StyleBoxFlat, theme_id: String) -> StyleBoxFlat:
	box.set_corner_radius_all(button_radius(theme_id))
	return box


## Срезать левый верхний и правый нижний угол: так выглядят окна, отдельные плашки и кнопки. Тема без
## срезов — плашка остаётся как есть.
static func cut_corners(box: StyleBoxFlat, theme_id: String) -> StyleBoxFlat:
	var cut: int = corner_cut(theme_id)
	if cut > 0:
		box.set_corner_radius_all(0)
		box.corner_radius_top_left = cut
		box.corner_radius_bottom_right = cut
		# Один шаг скругления рисует срез, а не дугу.
		box.corner_detail = 1
	return box


## Прямоугольник с рамкой по форме темы. Внутри окна — такой; окну, плашке и кнопке — ещё `cut_corners`.
static func _box(fill: Color, border: Color, theme_id: String, width: int = -1) -> StyleBoxFlat:
	var shape: Dictionary = load_theme(theme_id).get("shape", {}) as Dictionary
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(int(shape.get("border_width", 1)) if width < 0 else width)
	box.set_corner_radius_all(corner_radius(theme_id))
	box.set_content_margin_all(float(shape.get("padding", 8)))
	return box


## Плашка элемента управления: форма темы, поля по сетке (по бокам `horizontal`, сверху и снизу 6).
static func _control_box(fill: Color, border: Color, theme_id: String, horizontal: float = 12.0) -> StyleBoxFlat:
	var box: StyleBoxFlat = _box(fill, border, theme_id)
	box.content_margin_left = horizontal
	box.content_margin_right = horizontal
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	return box


static func _button_box(fill: Color, border: Color, theme_id: String, horizontal: float = 12.0) -> StyleBoxFlat:
	return cut_corners(_soft(_control_box(fill, border, theme_id, horizontal), theme_id), theme_id)


## Ползунок полосы прокрутки: скруглённая «таблетка», в теме со срезами — прямой.
static func _pill(fill: Color, theme_id: String) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(mini(3, button_radius(theme_id)))
	box.set_content_margin_all(3)
	return box


## Мелкий значок интерфейса из SVG-разметки (`size`×`size` единиц).
static func _svg_icon(shapes: String, size: int = 18) -> Texture2D:
	var svg: String = '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">%s</svg>' % [
		size, size, size, size, shapes]
	var image := Image.new()
	image.load_svg_from_string(svg, 1.0)
	return ImageTexture.create_from_image(image)


static func _hex(value: Color) -> String:
	return "#" + value.to_html(false)


## Контур вокруг сфокусированной кнопки (клавиатура), без заливки.
static func _outline(border: Color, theme_id: String) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0, 0, 0, 0)
	box.border_color = border
	box.set_border_width_all(2)
	box.set_corner_radius_all(corner_radius(theme_id))
	return box


## Описание темы из данных ({} — такой нет).
static func load_theme(theme_id: String) -> Dictionary:
	if _loaded.has(theme_id):
		return _loaded[theme_id] as Dictionary
	var path: String = THEMES_DIR.path_join(theme_id).path_join("theme.json")
	var result: Dictionary = {}
	if FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		result = parsed as Dictionary if parsed is Dictionary else {}
	_loaded[theme_id] = result
	return result
