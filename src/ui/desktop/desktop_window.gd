class_name DesktopWindow
extends Control
## Окно рабочего стола: заголовок с кнопками, перетаскивание за заголовок, растягивание за угол,
## фокус по клику (docs/tech/desktop-layout.md, «Окна»). Содержимое — любой Control в `body`.
##
## Окно только показывает и не хранит правил игры: закрытие ничего не ломает в логике.

signal closed(window: DesktopWindow)
signal focus_requested(window: DesktopWindow)
signal state_changed(window: DesktopWindow)

## Шаг сетки отступов: 4, 8, 12, 16 (docs/tech/desktop-ui-spec.md).
const GAP: int = 8
const PAD: int = 12
const ICON_SIZE: int = 20
const BUTTON_SIZE: Vector2 = Vector2(32, 24)
## Длительность анимаций окна: появление, сворачивание, разворачивание (не дольше 200 мс).
const OPEN_TIME: float = 0.16
const HIDE_TIME: float = 0.14
const RESIZE_TIME: float = 0.18
const START_SCALE: float = 0.96

## Анимации стола (окна, подсветка на панели задач). Тесты выключают, как `PassOutCurtain.animate`:
## состояние окна меняется сразу, а время анимации не влияет на проверки.
static var animate: bool = true


var app_id: String = ""
var title: String = "":
	set(value):
		title = value
		if _title_label != null:
			_title_label.text = value
var minimum_window_size: Vector2 = Vector2(320, 200)
var is_minimized: bool = false
var is_maximized: bool = false
var is_focused: bool = false:
	set(value):
		is_focused = value
		if _frame != null:
			_apply_theme()


## Куда складывать содержимое.
var body: VBoxContainer

var _panel: Panel
var _frame: StyleBoxFlat
var _rows: VBoxContainer
var _title_label: Label
var _title_bar: HBoxContainer
var _title_panel: PanelContainer
var _title_style: StyleBoxFlat
var _icon_rect: TextureRect
var _margin: MarginContainer
var _buttons: Array[WindowButton] = []
var _maximize_button: WindowButton
var _handle: Control
var _grip_color: Color = Color.WHITE
## Содержимое во всё окно, без полей (терминал: у консоли свой край).
var _flush: bool = false
var _saved_rect: Rect2 = Rect2()
var _tween: Tween
## Окошко-вопрос: только «Закрыть», размер по содержимому (DesktopDialog).
var _is_dialog: bool = false
var _dragging: bool = false
var _resizing: bool = false
var _drag_offset: Vector2 = Vector2.ZERO
## Тема оформления окна: у окна своего ПК — тема ПК героя, у окна чужого узла — тема этого узла
## (docs/art/themes.md). Задаётся до `_build`, поэтому окно удалённого сеанса создаёт `theme_id` заранее.
var theme_id: String = GameTheme.pc_theme_id():
	set(value):
		theme_id = value
		if _frame != null:
			_apply_theme()
## Мельче обычного — окна чужого ПК внутри трансляции. Меняет настоящие размеры шрифтов, кнопок и полей.
var ui_scale: float = 1.0:
	set(value):
		ui_scale = value
		_title_panel.custom_minimum_size.y = roundf(WindowRules.TITLE_HEIGHT * value)
		_icon_rect.custom_minimum_size = (Vector2(ICON_SIZE, ICON_SIZE) * value).round()
		for button: WindowButton in _buttons:
			button.custom_minimum_size = (BUTTON_SIZE * value).round()
			button.glyph = roundf(WindowButton.GLYPH * value)
		body.add_theme_constant_override("separation", roundi(GAP * value))
		_apply_margins()
		_apply_theme()
## Значок приложения в шапке (имя из `assets/ui/icons/<тема>/glyph/`), "" — без значка.
var icon_id: String = "":
	set(value):
		icon_id = value
		_refresh_icon()


func _init() -> void:
	custom_minimum_size = minimum_window_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()


func _build() -> void:
	_frame = StyleBoxFlat.new()
	_panel = Panel.new()
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)

	# Рамка в 1 px: содержимое отступает на неё, чтобы не перекрывать скругление.
	var rows := VBoxContainer.new()
	_rows = rows
	# Содержимое не рисуется поверх обоев, даже если ему тесно.
	rows.clip_contents = true
	rows.set_anchors_preset(Control.PRESET_FULL_RECT)
	rows.offset_left = 1
	rows.offset_top = 1
	rows.offset_right = -1
	rows.offset_bottom = -1
	rows.add_theme_constant_override("separation", 0)
	add_child(rows)

	# Шапка — отдельная плашка своего тона: значок, название, три кнопки.
	_title_style = StyleBoxFlat.new()
	_title_panel = PanelContainer.new()
	_title_panel.custom_minimum_size = Vector2(0, WindowRules.TITLE_HEIGHT)
	_title_panel.gui_input.connect(_on_title_input)
	rows.add_child(_title_panel)
	_title_bar = HBoxContainer.new()
	_title_bar.add_theme_constant_override("separation", GAP)
	_title_panel.add_child(_title_bar)

	_icon_rect = TextureRect.new()
	_icon_rect.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	_icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_bar.add_child(_icon_rect)

	_title_label = Label.new()
	_title_label.text = title
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Заголовки окон — шрифтом заголовков (моноширинный, «машинный»), текст внутри — обычным.
	_title_label.add_theme_font_override("font", GameTheme.font("heading"))
	_title_bar.add_child(_title_label)
	_buttons.append(_add_title_button(WindowButton.Kind.MINIMIZE, Loc.t("Свернуть"), minimize))
	_maximize_button = _add_title_button(WindowButton.Kind.MAXIMIZE, Loc.t("Развернуть"), toggle_maximize)
	_buttons.append(_maximize_button)
	_buttons.append(_add_title_button(WindowButton.Kind.CLOSE, Loc.t("Закрыть"), close))

	# Содержимое не липнет к рамке: поле вокруг тела окна.
	_margin = MarginContainer.new()
	_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.add_child(_margin)
	_apply_margins()
	body = VBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", GAP)
	body.clip_contents = true
	_margin.add_child(body)

	# Уголок для растягивания: три косые черты, как у настоящих окон; у развёрнутого окна его нет.
	_handle = Control.new()
	_handle.name = "ResizeHandle"
	_handle.custom_minimum_size = Vector2(16, 16)
	_handle.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_handle.offset_left = -16
	_handle.offset_top = -16
	_handle.mouse_default_cursor_shape = Control.CURSOR_FDIAGSIZE
	_handle.gui_input.connect(_on_handle_input)
	_handle.draw.connect(_draw_grip)
	add_child(_handle)
	_apply_theme()


func _draw_grip() -> void:
	if is_maximized:
		return
	for step: int in 3:
		var d: float = 4.0 + float(step) * 4.0
		_handle.draw_line(Vector2(14.0 - d, 13.0), Vector2(14.0, 13.0 - d), _grip_color, 1.0, true)


## Кнопка шапки: одного размера, без фона; при наведении тон плашки, у «закрыть» — `danger`.
func _add_title_button(kind: WindowButton.Kind, tip: String, action: Callable) -> WindowButton:
	var button := WindowButton.new()
	button.kind = kind
	button.tooltip_text = tip
	button.custom_minimum_size = BUTTON_SIZE
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(action)
	_title_bar.add_child(button)
	return button


## Поля вокруг содержимого: обычное окно — по сетке, «во всё окно» — без полей.
func _apply_margins() -> void:
	var sides: Dictionary = {"margin_left": PAD, "margin_right": PAD, "margin_top": GAP + 4, "margin_bottom": PAD}
	for side: String in sides.keys():
		_margin.add_theme_constant_override(side, 0 if _flush else roundi(int(sides[side]) * ui_scale))


## Содержимое во всё окно без полей: у терминала свой край и свой фон.
func set_flush(flush: bool) -> void:
	_flush = flush
	_apply_margins()
	_apply_theme()


## Тон шапки и рамки по теме и по фокусу: активное окно заметнее неактивного.
func _apply_theme() -> void:
	var panel: Color = GameTheme.color("panel", theme_id)
	var background: Color = GameTheme.color("background", theme_id)
	var accent: Color = GameTheme.color("accent", theme_id)
	var border: Color = GameTheme.color("border", theme_id)
	var raised: Color = GameTheme.color("panel_raised", theme_id)
	var text: Color = GameTheme.color("text", theme_id)
	var dim: Color = GameTheme.color("text_dim", theme_id)
	var radius: int = GameTheme.button_radius(theme_id)
	var dark: bool = panel.get_luminance() < 0.4

	theme = GameTheme.scaled(theme_id, ui_scale)
	# Развёрнутое окно прилегает к краям: без скруглений и тени.
	var corner: int = 0 if is_maximized else GameTheme.window_radius(theme_id)
	var framed: bool = GameTheme.has_role("chrome", theme_id)
	_frame.bg_color = panel
	_frame.border_color = accent if is_focused else border
	if framed:
		_frame.border_color = GameTheme.color_or("window_border_active" if is_focused else "window_border", "border", theme_id)
	_frame.set_border_width_all(1)
	_frame.set_corner_radius_all(corner)
	# Скруглена только шапка: рабочая область прямоугольная (docs/art/themes.md, «Углы»).
	if framed:
		_frame.corner_radius_bottom_left = 0
		_frame.corner_radius_bottom_right = 0
	# На светлой теме тень мягче: тёмный ореол на светлом фоне читается грязным пятном.
	var shadow: float = (0.35 if is_focused else 0.2) * (1.0 if dark else 0.5)
	_frame.shadow_color = Color(0, 0, 0, shadow)
	_frame.shadow_size = 0 if is_maximized else (12 if is_focused else 6)
	_frame.shadow_offset = Vector2(0, 3)
	# Над обоями окно держит глубина, а не яркая рамка: тень шире и ниже.
	if framed and not is_maximized:
		_frame.shadow_color = Color(GameTheme.color_or("desk_shadow", "text", theme_id), 0.3 if is_focused else 0.2)
		_frame.shadow_size = 22 if is_focused else 12
		_frame.shadow_offset = Vector2(0, 8 if is_focused else 4)
	_panel.add_theme_stylebox_override("panel", _frame)

	var bar: Color
	if dark:
		bar = background.lerp(accent, 0.3) if is_focused else background.lerp(panel, 0.3)
	else:
		bar = raised if is_focused else panel.darkened(0.06)
	if framed:
		bar = GameTheme.color("chrome", theme_id) if is_focused else GameTheme.color_or("titlebar", "background", theme_id)
	_title_style.bg_color = bar
	_title_style.corner_radius_top_left = maxi(corner - 1, 0)
	_title_style.corner_radius_top_right = maxi(corner - 1, 0)
	_title_style.border_color = border
	_title_style.border_width_bottom = 1
	_title_style.content_margin_left = roundf(PAD * ui_scale)
	_title_style.content_margin_right = roundf(GAP * ui_scale)
	_title_style.content_margin_top = 0
	_title_style.content_margin_bottom = 0
	_title_panel.add_theme_stylebox_override("panel", _title_style)
	_title_label.add_theme_color_override("font_color", text if is_focused else dim)
	_icon_rect.modulate = Color(1, 1, 1, 1.0 if is_focused else 0.6)

	for button: WindowButton in _buttons:
		var is_close: bool = button.kind == WindowButton.Kind.CLOSE
		var hover := StyleBoxFlat.new()
		hover.bg_color = GameTheme.color("danger", theme_id) if is_close else bar.lerp(text, 0.12)
		hover.set_corner_radius_all(radius)
		var pressed := hover.duplicate() as StyleBoxFlat
		pressed.bg_color = hover.bg_color.darkened(0.12) if is_close else bar.lerp(text, 0.2)
		var empty := StyleBoxEmpty.new()
		for state: String in ["normal", "focus", "disabled"]:
			button.add_theme_stylebox_override(state, empty)
		button.add_theme_stylebox_override("hover", hover)
		button.add_theme_stylebox_override("pressed", pressed)
		button.add_theme_stylebox_override("hover_pressed", pressed)
		button.glyph_color = text if is_focused else dim
		button.glyph_hover_color = Color.WHITE if is_close else text
		button.queue_redraw()
	_grip_color = dim
	_handle.queue_redraw()
	_refresh_icon()


## Окно, в котором лежит узел; вне окна (телефон) — null.
static func host_of(node: Node) -> DesktopWindow:
	var parent: Node = node.get_parent()
	while parent != null:
		if parent is DesktopWindow:
			return parent as DesktopWindow
		parent = parent.get_parent()
	return null


## Тема этого окна; вне окна — "".
static func theme_of(node: Node) -> String:
	var window: DesktopWindow = host_of(node)
	return window.theme_id if window != null else ""


func _refresh_icon() -> void:
	if _icon_rect == null:
		return
	var texture: Texture2D = GameTheme.icon(icon_id, theme_id) if not icon_id.is_empty() else null
	_icon_rect.texture = texture
	_icon_rect.visible = texture != null


# --- Состояние ----------------------------------------------------------------

func set_minimum(size: Vector2) -> void:
	minimum_window_size = size
	custom_minimum_size = size


func set_dialog() -> void:
	_is_dialog = true
	_handle.hide()
	for button: WindowButton in _buttons:
		button.visible = button.kind == WindowButton.Kind.CLOSE


## Экран, на котором лежит окно, сменил размер (трансляцию растянули): окно занимает на нём ту же долю.
func follow_area(old: Vector2, now: Vector2) -> void:
	if old.x <= 0.0 or old.y <= 0.0:
		return
	if is_maximized:
		_reset_motion()
		_saved_rect = _scaled(_saved_rect, old, now)
		position = Vector2.ZERO
		size = now
		return
	var rect: Rect2 = _scaled(Rect2(position, size), old, now)
	position = rect.position
	size = rect.size


func _scaled(rect: Rect2, old: Vector2, now: Vector2) -> Rect2:
	var part: Vector2 = now / old
	var fitted: Vector2 = (rect.size * part).max(smallest_size())
	return Rect2(WindowRules.clamp_position(rect.position * part, fitted, now), fitted)


## Сколько места нужно содержимому вместе с шапкой и рамкой.
func content_minimum() -> Vector2:
	return _rows.get_combined_minimum_size() + Vector2(2, 2)


## Меньше этого окно не ужать: содержимое в нём уже не помещалось бы и вылезало за рамку.
func smallest_size() -> Vector2:
	return minimum_window_size.max(content_minimum())


func close() -> void:
	closed.emit(self)
	queue_free()


## Окно появилось на столе: короткое проявление с лёгким увеличением.
func play_open() -> void:
	if not _can_animate():
		return
	_reset_motion()
	pivot_offset = size / 2.0
	scale = Vector2(START_SCALE, START_SCALE)
	modulate.a = 0.0
	_tween = _new_tween()
	_tween.tween_property(self, "scale", Vector2.ONE, OPEN_TIME)
	_tween.tween_property(self, "modulate:a", 1.0, OPEN_TIME)


## Свернуть: состояние меняется сразу, окно уходит вниз к панели и гаснет, потом прячется.
func minimize() -> void:
	is_minimized = true
	state_changed.emit(self)
	if not _can_animate():
		_reset_motion()
		visible = false
		return
	_reset_motion()
	pivot_offset = Vector2(size.x / 2.0, size.y)
	_tween = _new_tween()
	_tween.tween_property(self, "scale", Vector2(START_SCALE, START_SCALE), HIDE_TIME)
	_tween.tween_property(self, "modulate:a", 0.0, HIDE_TIME)
	_tween.chain().tween_callback(func() -> void:
		visible = false
		_reset_motion())


func restore() -> void:
	is_minimized = false
	_reset_motion()
	visible = true
	if _can_animate():
		pivot_offset = Vector2(size.x / 2.0, size.y)
		scale = Vector2(START_SCALE, START_SCALE)
		modulate.a = 0.0
		_tween = _new_tween()
		_tween.tween_property(self, "scale", Vector2.ONE, OPEN_TIME)
		_tween.tween_property(self, "modulate:a", 1.0, OPEN_TIME)
	state_changed.emit(self)
	focus_requested.emit(self)


## Развернуть во всю область или вернуть прежний размер; без анимации — сразу.
func toggle_maximize() -> void:
	var area: Vector2 = _area()
	var target: Rect2
	if is_maximized:
		target = _saved_rect
	else:
		_saved_rect = Rect2(position, size)
		target = Rect2(Vector2.ZERO, area)
	_reset_motion()
	if _can_animate():
		_tween = _new_tween()
		_tween.tween_property(self, "position", target.position, RESIZE_TIME)
		_tween.tween_property(self, "size", target.size, RESIZE_TIME)
	else:
		position = target.position
		size = target.size
	is_maximized = not is_maximized
	_maximize_button.kind = WindowButton.Kind.RESTORE if is_maximized else WindowButton.Kind.MAXIMIZE
	_maximize_button.tooltip_text = Loc.t("Восстановить") if is_maximized else Loc.t("Развернуть")
	_apply_theme()
	state_changed.emit(self)


func _can_animate() -> bool:
	return animate and is_inside_tree() and is_visible_in_tree()


func _new_tween() -> Tween:
	return create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## Прервать идущую анимацию и вернуть обычный вид (масштаб 1, полная непрозрачность).
func _reset_motion() -> void:
	if _tween != null:
		_tween.kill()
		_tween = null
	scale = Vector2.ONE
	modulate.a = 1.0


## Область, в которой живут окна: родитель окна (слой окон рабочего стола).
func _area() -> Vector2:
	var parent_control: Control = get_parent() as Control
	return parent_control.size if parent_control != null else get_viewport_rect().size


# --- Мышь ----------------------------------------------------------------------

## Клик левой или правой кнопкой в любом месте окна делает его активным. Поля, списки и кнопки забирают
## клик себе, поэтому смотрим до них; сам клик идёт дальше и срабатывает там, куда нажали. Колёсико
## только прокручивает (разработчик, 25.12.2026).
func _input(event: InputEvent) -> void:
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button == null or not button.pressed or not [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT].has(button.button_index):
		return
	var under: Control = get_viewport().gui_get_hovered_control()
	if under == null or not (under == self or is_ancestor_of(under)):
		return
	focus_requested.emit(self)
	# Печатать дальше в окне, с которого ушли, нельзя: курсор ставит тот, на кого нажали.
	var typing: Control = get_viewport().gui_get_focus_owner()
	if typing != null and not _is_dialog and not is_ancestor_of(typing):
		typing.release_focus()


func _on_title_input(event: InputEvent) -> void:
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		_dragging = button.pressed and not is_maximized
		_drag_offset = get_global_mouse_position() - global_position
		if button.pressed and button.double_click and not _is_dialog:
			toggle_maximize()
		return
	if _dragging and event is InputEventMouseMotion:
		var target: Vector2 = get_global_mouse_position() - _drag_offset - _parent_origin()
		position = WindowRules.clamp_position(target, size, _area())


func _on_handle_input(event: InputEvent) -> void:
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		_resizing = button.pressed and not is_maximized
		return
	if _resizing and event is InputEventMouseMotion:
		var wanted: Vector2 = get_global_mouse_position() - global_position
		size = WindowRules.clamp_size(wanted, smallest_size(), position, _area())


func _parent_origin() -> Vector2:
	var parent_control: Control = get_parent() as Control
	return parent_control.global_position if parent_control != null else Vector2.ZERO
