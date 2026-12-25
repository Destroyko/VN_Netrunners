class_name DialogueSkin
extends RefCounted
## Оформление окна диалога: тема `data/themes/dialogue` («тёплая ночь», docs/art/dialogue-ui-prompt.md).
## Формы — срезанные углы, тонкая линия цвета акцента; цвета — роли темы. Здесь только стили, где что
## стоит — решает окно (`dialogue_overlay.gd`).

const THEME_ID: String = "dialogue"
## Срез угла, px (StyleBoxFlat с одним шагом скругления рисует срез, а не дугу).
const CUT: int = 14
const CUT_SMALL: int = 6
## Насколько линия панели ближе к акценту, чем к рамке: заметна, но не кричит.
const LINE_ACCENT: float = 0.6

static var _theme: Theme


static func color(role: String) -> Color:
	return GameTheme.color(role, THEME_ID)


## Линия панели и ярлыка имени — одна на всё окно.
static func line() -> Color:
	return color("border").lerp(color("accent"), LINE_ACCENT)


## Тема окна: общая сборка по цветам окна плюс свои кнопки вариантов, строки кнопок, поле ввода, прокрутка.
static func theme() -> Theme:
	if _theme != null:
		return _theme
	var built: Theme = GameTheme.build(THEME_ID).duplicate(true) as Theme
	var panel: Color = color("panel")
	var raised: Color = color("panel_raised")
	var accent: Color = color("accent")
	var border: Color = color("border")
	var text: Color = color("text")
	var dim: Color = color("text_dim")

	built.set_type_variation("DialogueChoice", "Button")
	var normal: StyleBoxFlat = _cut_box(Color(raised, 0.96), border, CUT_SMALL)
	var hover: StyleBoxFlat = _cut_box(raised.lerp(accent, 0.08), accent, CUT_SMALL)
	# Свечение под мышью — тень цвета акцента, без смещения.
	hover.shadow_color = Color(accent, 0.35)
	hover.shadow_size = 6
	var pressed: StyleBoxFlat = _cut_box(accent, accent, CUT_SMALL)
	var disabled: StyleBoxFlat = _cut_box(Color(panel, 0.9), border.lerp(panel, 0.5), CUT_SMALL)
	for box: StyleBoxFlat in [normal, hover, pressed, disabled]:
		box.content_margin_left = 18
		box.content_margin_right = 40
		box.content_margin_top = 9
		box.content_margin_bottom = 9
	built.set_stylebox("normal", "DialogueChoice", normal)
	built.set_stylebox("hover", "DialogueChoice", hover)
	built.set_stylebox("pressed", "DialogueChoice", pressed)
	built.set_stylebox("hover_pressed", "DialogueChoice", pressed)
	built.set_stylebox("disabled", "DialogueChoice", disabled)
	built.set_stylebox("focus", "DialogueChoice", StyleBoxEmpty.new())
	for role: String in ["font_color", "font_hover_color", "font_focus_color"]:
		built.set_color(role, "DialogueChoice", text)
	built.set_color("font_pressed_color", "DialogueChoice", panel)
	built.set_color("font_hover_pressed_color", "DialogueChoice", panel)
	built.set_color("font_disabled_color", "DialogueChoice", dim.lerp(panel, 0.3))

	# Строка кнопок внизу панели — текстом, без плашек: под мышью текст цвета акцента.
	built.set_type_variation("DialogueQuick", "Button")
	var bare := StyleBoxEmpty.new()
	bare.set_content_margin_all(2)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		built.set_stylebox(state, "DialogueQuick", bare)
	built.set_color("font_color", "DialogueQuick", dim)
	built.set_color("font_focus_color", "DialogueQuick", dim)
	for role: String in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		built.set_color(role, "DialogueQuick", accent)

	# Кнопка «Готово» у поля ввода — акцентом, как главное действие.
	built.set_stylebox("normal", "AccentButton", _cut_box(accent, accent, CUT_SMALL, 18))
	built.set_stylebox("hover", "AccentButton", _cut_box(accent.lightened(0.1), accent.lightened(0.1), CUT_SMALL, 18))
	built.set_stylebox("disabled", "AccentButton", _cut_box(Color(panel, 0.9), border, CUT_SMALL, 18))
	built.set_color("font_disabled_color", "AccentButton", dim)
	for state: String in ["normal", "focus"]:
		var field: StyleBoxFlat = _cut_box(Color(panel, 0.96), accent if state == "focus" else border, 0, 12)
		built.set_stylebox(state, "LineEdit", field)

	# Полоса прокрутки истории — тонкая, ползунок цвета акцента.
	var grabber := StyleBoxFlat.new()
	grabber.bg_color = Color(accent, 0.7)
	grabber.content_margin_left = 2
	grabber.content_margin_right = 2
	built.set_stylebox("grabber", "VScrollBar", grabber)
	var grabber_on: StyleBoxFlat = grabber.duplicate() as StyleBoxFlat
	grabber_on.bg_color = accent
	built.set_stylebox("grabber_highlight", "VScrollBar", grabber_on)
	built.set_stylebox("grabber_pressed", "VScrollBar", grabber_on)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(border, 0.35)
	track.content_margin_left = 2
	track.content_margin_right = 2
	built.set_stylebox("scroll", "VScrollBar", track)
	_theme = built
	return built


## Панель реплики: прижата к левому и нижнему краю экрана — линия только сверху и справа, верхний
## правый угол срезан. Поля растут вместе с экраном (`unit`).
static func panel_box(unit: float = 1.0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color("panel")
	box.border_color = line()
	box.border_width_top = 1
	box.border_width_right = 1
	box.corner_radius_top_right = CUT
	box.corner_detail = 1
	box.content_margin_left = 30 * unit
	box.content_margin_right = 30 * unit
	box.content_margin_top = 14 * unit
	box.content_margin_bottom = 8 * unit
	box.shadow_color = Color(0, 0, 0, 0.35)
	box.shadow_size = 14
	return box


## Всплывающее (подсказка, история): плашка выше тоном, линия окна, срезанные углы, тень.
static func floating_box(margin: float) -> StyleBoxFlat:
	var box: StyleBoxFlat = _cut_box(color("panel"), line(), CUT)
	box.set_content_margin_all(margin)
	box.shadow_color = Color(0, 0, 0, 0.45)
	box.shadow_size = 10
	box.shadow_offset = Vector2(0, 3)
	return box


## Плашка интерфейса комнаты (карточка сцены): тон панели диалога, но сквозь неё видна сцена.
static func hud_box(unit: float) -> StyleBoxFlat:
	var box: StyleBoxFlat = _cut_box(Color(color("panel"), 0.86), color("border"), CUT_SMALL)
	box.content_margin_left = 14 * unit
	box.content_margin_right = 16 * unit
	box.content_margin_top = 8 * unit
	box.content_margin_bottom = 9 * unit
	return box


## Плашка в одну строку рядом со значками: деньги, место.
static func plate_box(unit: float) -> StyleBoxFlat:
	var box: StyleBoxFlat = hud_box(unit)
	box.content_margin_left = 12 * unit
	box.content_margin_right = 12 * unit
	box.content_margin_top = 3 * unit
	box.content_margin_bottom = 3 * unit
	return box


## Подпись значка под мышью.
static func caption_box(unit: float) -> StyleBoxFlat:
	var box: StyleBoxFlat = _cut_box(color("panel"), line(), CUT_SMALL)
	box.content_margin_left = 10 * unit
	box.content_margin_right = 10 * unit
	box.content_margin_top = 4 * unit
	box.content_margin_bottom = 4 * unit
	return box


## Стандартные подсказки игрового экрана — та же плашка, что подпись значка. В теме только они: ставится
## на узел интерфейса, а всё остальное под ним берёт свою тему как раньше.
static func hint_theme(unit: float) -> Theme:
	var hints := Theme.new()
	hints.set_stylebox("panel", "TooltipPanel", caption_box(unit))
	hints.set_color("font_color", "TooltipLabel", color("text"))
	hints.set_font_size("font_size", "TooltipLabel", roundi(HudIcons.CAPTION_FONT_SIZE * unit))
	return hints


## Кружок со счётчиком на значке.
static func badge_box(side: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color("accent")
	box.set_corner_radius_all(ceili(side * 0.5))
	return box


## Кнопка-значок: плашка карточки, под мышью — линия и свечение акцента, как у вариантов ответа.
static func style_icon_button(button: Button) -> void:
	var normal: StyleBoxFlat = _cut_box(Color(color("panel"), 0.86), color("border"), CUT_SMALL)
	var hover: StyleBoxFlat = _cut_box(color("panel_raised"), color("accent"), CUT_SMALL)
	hover.shadow_color = Color(color("accent"), 0.35)
	hover.shadow_size = 6
	var pressed: StyleBoxFlat = _cut_box(color("panel_raised").lerp(color("accent"), 0.35), color("accent"), CUT_SMALL)
	var disabled: StyleBoxFlat = _cut_box(Color(color("panel"), 0.6), Color(color("border"), 0.5), CUT_SMALL)
	for entry: Array in [["normal", normal], ["hover", hover], ["pressed", pressed], ["hover_pressed", pressed], ["disabled", disabled]]:
		button.add_theme_stylebox_override(str(entry[0]), entry[1] as StyleBox)


static func _cut_box(fill: Color, border: Color, cut: int, horizontal: float = -1.0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(1)
	# Срезаны два угла по диагонали — верхний левый и нижний правый: форма своя, без «стандартной».
	box.corner_radius_top_left = cut
	box.corner_radius_bottom_right = cut
	box.corner_detail = 1
	box.anti_aliasing = true
	if horizontal >= 0.0:
		box.content_margin_left = horizontal
		box.content_margin_right = horizontal
		box.content_margin_top = 7
		box.content_margin_bottom = 7
	return box


## Окно поверх сцены (инвентарь, USB): плашка всплывающего с полями под экран.
static func window_box(unit: float) -> StyleBoxFlat:
	var box: StyleBoxFlat = floating_box(roundf(16 * unit))
	box.content_margin_top = roundf(11 * unit)
	return box


## Меню у курсора. Срез малый, как у кнопок: с большим прямой угол крайней строки заходит на него.
static func menu_box(unit: float) -> StyleBoxFlat:
	var box: StyleBoxFlat = floating_box(roundf(9 * unit))
	box.corner_radius_top_left = CUT_SMALL
	box.corner_radius_bottom_right = CUT_SMALL
	return box


## Ячейка инвентаря, углы прямые (срез — у окон и кнопок): пустая — темнее окна, с вещью — плашка, выбранная — рамка и свечение акцента.
## `fits` — сюда подходит выбранная вещь: тоже светится.
static func style_cell(button: Button, fits: bool) -> void:
	var accent: Color = color("accent")
	var normal: StyleBoxFlat = _cut_box(color("panel_raised"), color("border"), 0)
	var hover: StyleBoxFlat = _cut_box(color("panel_raised").lerp(accent, 0.08), accent, 0)
	var selected: StyleBoxFlat = _glow(_cut_box(color("panel_raised").lerp(accent, 0.12), accent, 0))
	var empty: StyleBoxFlat = _cut_box(color("background"), color("border").lerp(color("panel"), 0.5), 0)
	if fits:
		normal = selected
		empty = selected
	for entry: Array in [["normal", normal], ["hover", hover], ["pressed", selected], ["hover_pressed", selected], ["disabled", empty]]:
		button.add_theme_stylebox_override(str(entry[0]), entry[1] as StyleBox)


## Ячейка, которой пока нет: без заливки, рамка едва видна.
static func style_locked_cell(button: Button) -> void:
	button.add_theme_stylebox_override("disabled", _cut_box(Color(color("panel"), 0.0), Color(color("border"), 0.35), 0))


## Строка меню, углы прямые: без плашки, под мышью — рамка акцента (без свечения: оно ложилось на срез меню).
static func style_menu_row(button: Button) -> void:
	var hover: StyleBoxFlat = _cut_box(color("panel_raised").lerp(color("accent"), 0.08), color("accent"), 0)
	for state: String in ["normal", "disabled", "focus"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	for state: String in ["hover", "pressed", "hover_pressed"]:
		button.add_theme_stylebox_override(state, hover)


## Кнопка действия в окне. `role` — "" (обычная), "accent" (главная), "danger" (опасная).
static func style_action(button: Button, role: String, unit: float) -> void:
	var tone: Color = color(role) if not role.is_empty() else color("border")
	var fill: Color = tone if role == "accent" else color("panel_raised")
	var lit: Color = color("accent") if role.is_empty() else tone
	var normal: StyleBoxFlat = _cut_box(fill, tone, CUT_SMALL)
	var hover: StyleBoxFlat = _glow(_cut_box(fill.lerp(lit, 0.12) if role != "accent" else fill.lightened(0.1), lit, CUT_SMALL))
	var pressed: StyleBoxFlat = _cut_box(lit, lit, CUT_SMALL)
	var disabled: StyleBoxFlat = _cut_box(Color(color("panel_raised"), 0.5), Color(color("border"), 0.5), CUT_SMALL)
	for entry: Array in [["normal", normal], ["hover", hover], ["pressed", pressed], ["hover_pressed", pressed], ["disabled", disabled]]:
		var box: StyleBoxFlat = entry[1] as StyleBoxFlat
		box.content_margin_left = 10 * unit
		box.content_margin_right = 10 * unit
		box.content_margin_top = 4 * unit
		box.content_margin_bottom = 4 * unit
		button.add_theme_stylebox_override(str(entry[0]), box)
	var text: Color = color("panel") if role == "accent" else color("text")
	for state: String in ["font_color", "font_hover_color", "font_focus_color"]:
		button.add_theme_color_override(state, text)
	for state: String in ["font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, color("panel"))
	button.add_theme_color_override("font_disabled_color", color("text_dim").lerp(color("panel"), 0.5))


static func _glow(box: StyleBoxFlat) -> StyleBoxFlat:
	box.shadow_color = Color(box.border_color, 0.35)
	box.shadow_size = 6
	return box
