class_name QuestTracker
extends PanelContainer
## Строка цели в правом верхнем углу (docs/gameplay/planner.md, «Как подаём»): название задачи, за
## которой следит игрок, и под ним одна текущая цель. Что дальше — не показываем: игрок не должен
## знать этапы наперёд. Клик открывает «Задачи» (`open_requested`: стол открывает окно, комната —
## телефон). Задача закончена — «выполнено», потом следующая.
##
## Срочная цель (`QuestTimer`): под целью — «осталось 00:30», рамка красная. Цель сменилась посреди
## этапа — строка вспыхивает, чтобы замену заметили.
##
## Строки нет, когда цели нет, во время диалога и под тем, что накрывает экран (меню паузы, затемнение
## вырубания): такие узлы входят в группу `COVER_GROUP`. Правил здесь нет: что показать, решает `Planner`.

signal open_requested

const MAX_WIDTH: float = 320.0
const TITLE_FONT_SIZE: int = 12
const GOAL_FONT_SIZE: int = 16
## Отступ строки от верхнего и правого края экрана.
const TOP_OFFSET: float = 72.0
const SIDE_OFFSET: float = 16.0
const TWO_GOALS_HEIGHT: float = 80.0
## Сколько секунд держится «выполнено», прежде чем строка перейдёт к следующей задаче.
const DONE_SECONDS: float = 4.0
## Группа узлов, которые накрывают экран: пока такой узел виден, строки цели нет.
const COVER_GROUP: String = "covers_goal_line"
const TIME_FONT_SIZE: int = 20
## Вспышка сменившейся цели: сколько раз и как долго одна.
const FLASHES: int = 4
const FLASH_SECONDS: float = 0.35

## Во сколько раз крупнее обычного (в комнате растёт вместе с экраном, на столе ПК — 1).
var _unit: float = 1.0
## Что показывать: на столе ПК обычная цель лежит под окнами, а отсчёт — отдельной строкой поверх них.
enum Show { ALL, CALM, URGENT }
var _show: Show = Show.ALL
## Отступ отсчёта от нижнего края; меньше нуля — строка не внизу.
var _bottom: float = -1.0
## Отступ от правого края; меньше нуля — строку в угол не ставили.
var _side: float = -1.0
var _title: Label
var _goal: Label
var _time: Label
## Строка показывает срочную цель.
var _urgent: bool = false
var _flash: Tween
var _border: Color = Color.TRANSPARENT
var _danger: Color = Color("#ff5a4d")
var _done_left: float = 0.0
var _style: StyleBoxFlat
var _hover_style: StyleBoxFlat
var _in_dialogue: bool = false
## Есть ли что показать (без учёта диалога и накрытия).
var _has_goal: bool = false


func _init() -> void:
	name = "QuestTracker"
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = Loc.t("Открыть «Задачи»")
	_style = StyleBoxFlat.new()
	_style.bg_color = Color(0.05, 0.06, 0.09, 0.78)
	_style.set_corner_radius_all(6)
	_style.content_margin_left = 12
	_style.content_margin_right = 12
	_style.content_margin_top = 6
	_style.content_margin_bottom = 6
	_hover_style = _style.duplicate() as StyleBoxFlat
	add_theme_stylebox_override("panel", _style)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 0)
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rows)
	_title = Label.new()
	_title.name = "Title"
	_title.add_theme_font_size_override("font_size", TITLE_FONT_SIZE)
	_title.add_theme_color_override("font_color", Color("#ffcf5a"))
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(_title)
	_goal = Label.new()
	_goal.name = "Goal"
	_goal.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_goal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(_goal)
	_time = Label.new()
	_time.name = "Time"
	_time.visible = false
	_time.add_theme_font_override("font", GameTheme.font("mono"))
	_time.add_theme_font_size_override("font_size", TIME_FONT_SIZE)
	_time.add_theme_color_override("font_color", _danger)
	_time.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(_time)
	mouse_entered.connect(func() -> void: add_theme_stylebox_override("panel", _hover_style))
	mouse_exited.connect(func() -> void: add_theme_stylebox_override("panel", _style))


## Размер строки под экран.
func fit(unit: float) -> void:
	_unit = unit
	_title.add_theme_font_size_override("font_size", roundi(TITLE_FONT_SIZE * unit))
	_goal.add_theme_font_size_override("font_size", roundi(GOAL_FONT_SIZE * unit))
	_time.add_theme_font_size_override("font_size", roundi(TIME_FONT_SIZE * unit))
	_fit_width()


## Поставить строку в правый верхний угол экрана-хозяина.
func place_top_right(top: float = TOP_OFFSET, side: float = SIDE_OFFSET) -> void:
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	offset_top = top
	_side = side
	_fit_width()


## Только обычные цели: отсчёт покажет другая строка (`make_countdown`).
func leave_countdown() -> void:
	_show = Show.CALM


## Только отсчёт: внизу слева (справа внизу сообщения, посередине мысли), мышь проходит сквозь него.
func make_countdown(side: float = SIDE_OFFSET) -> void:
	_show = Show.URGENT
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	tooltip_text = ""
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_left = side
	_bottom = side
	_fit_width()


## Место, которое новым окнам лучше не занимать: строка с двумя целями, даже если сейчас одна.
func reserved_rect() -> Rect2:
	if not visible:
		return Rect2()
	var rect: Rect2 = get_rect()
	rect.size.y = maxf(rect.size.y, TWO_GOALS_HEIGHT * _unit)
	return rect


## Строка на экране в теме этого экрана: тон панели, рамка, название задачи цветом акцента.
func use_theme(theme_id: String) -> void:
	theme = GameTheme.build(theme_id)
	var panel: Color = GameTheme.color("panel", theme_id)
	_style.bg_color = Color(panel, 0.94)
	_border = GameTheme.color("border", theme_id)
	_danger = GameTheme.color("danger", theme_id)
	_time.add_theme_color_override("font_color", _danger)
	_style.border_color = _border
	_style.set_border_width_all(1)
	_style.set_corner_radius_all(GameTheme.button_radius(theme_id) + 1)
	GameTheme.cut_corners(_style, theme_id)
	_style.shadow_color = Color(0, 0, 0, 0.18)
	_style.shadow_size = 6
	_style.shadow_offset = Vector2(0, 2)
	_hover_style = _style.duplicate() as StyleBoxFlat
	_hover_style.bg_color = Color(GameTheme.color("panel_raised", theme_id), 0.96)
	_hover_style.border_color = GameTheme.color("accent", theme_id)
	add_theme_stylebox_override("panel", _style)
	_title.add_theme_color_override("font_color", GameTheme.color("accent", theme_id))
	_goal.add_theme_color_override("font_color", GameTheme.color("text", theme_id))
	refresh()


func _ready() -> void:
	EventBus.quest_stage_changed.connect(func(_q: String, _s: String) -> void:
		var was_urgent: bool = _urgent
		refresh()
		# Начался отсчёт — игрок должен заметить новую цель сразу.
		if _urgent and not was_urgent:
			flash())
	EventBus.task_tracked.connect(func(_q: String) -> void: refresh())
	EventBus.quest_objective_done.connect(func(_q: String, _k: String, _o: bool) -> void: refresh())
	EventBus.quest_completed.connect(_on_completed)
	EventBus.quest_interrupted.connect(func(_q: String) -> void: flash())
	EventBus.dialogue_started.connect(func(_id: String) -> void:
		_in_dialogue = true
		_apply_visibility())
	EventBus.dialogue_ended.connect(func(_id: String) -> void:
		_in_dialogue = false
		_apply_visibility())
	refresh()


func _process(delta: float) -> void:
	# Меню паузы и затемнение появляются и уходят сами: проверяем их каждый кадр, это дёшево.
	_apply_visibility()
	if _urgent:
		_show_time()
	if _done_left <= 0.0:
		return
	_done_left -= delta
	if _done_left <= 0.0:
		refresh()


func _gui_input(event: InputEvent) -> void:
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		UiSound.click()
		open_requested.emit()


## Закончилась задача из строки — показать «выполнено» (мини-квесты внутри неё — нет: их итог виден
## по следующей цели). Провал — строка пропадает сразу.
func _on_completed(id: String, outcome: String) -> void:
	if outcome == Quests.OUTCOME_FAILED or Quests.definition(id).has("parent") or _title.text != Planner.title_of(id):
		refresh()
		return
	_goal.text = Loc.t("выполнено")
	_urgent = false
	_time.visible = false
	_style.border_color = _border
	_fit_width()
	_done_left = DONE_SECONDS


func refresh() -> void:
	var id: String = Planner.tracked()
	_urgent = Planner.urgent_seconds(id) >= 0.0
	# Срочная цель не ждёт, пока погаснет «выполнено» прошлой задачи.
	if _urgent:
		_done_left = 0.0
	if _done_left > 0.0:
		return
	_time.visible = _urgent
	_style.border_color = _danger if _urgent else _border
	if _urgent:
		_show_time()
	_has_goal = not id.is_empty()
	if _has_goal:
		_title.text = Planner.title_of(id)
		_goal.text = "\n".join(goals(id))
	_fit_width()
	_apply_visibility()


func _show_time() -> void:
	_time.text = Loc.t("осталось %s") % QuestTimer.text(Planner.urgent_seconds(Planner.tracked()))


## Привлечь внимание: строка несколько раз ярко вспыхивает.
func flash() -> void:
	if not is_inside_tree():
		return
	if _flash != null:
		_flash.kill()
	modulate = Color.WHITE
	_flash = create_tween().set_loops(FLASHES)
	_flash.tween_property(self, "modulate", Color(1.9, 1.9, 1.9), FLASH_SECONDS * 0.4)
	_flash.tween_property(self, "modulate", Color.WHITE, FLASH_SECONDS * 0.6)


## Текущая цель задачи: первая невыполненная обязательная, иначе первая невыполненная необязательная.
## Пусто — все видимые цели выполнены (ждём перехода к следующему этапу).
static func current_goal(id: String) -> String:
	var optional: String = ""
	for step: Dictionary in Planner.current_steps(id):
		if bool(step["done"]):
			continue
		if not bool(step["optional"]):
			return str(step["text"])
		if optional.is_empty():
			optional = str(step["text"])
	return optional


## Всё, что строка показывает: текущая цель, под ней — невыполненные дополнительные.
static func goals(id: String) -> PackedStringArray:
	var lines: PackedStringArray = [current_goal(id)]
	for step: Dictionary in Planner.current_steps(id):
		if bool(step["optional"]) and not bool(step["done"]) and not lines.has(str(step["text"])):
			lines.append(str(step["text"]))
	return lines


## Строка по ширине текста, но не шире `MAX_WIDTH` (длинное — с многоточием).
func _fit_width() -> void:
	var font: Font = get_theme_default_font()
	var wanted: float = 0.0
	if font != null:
		wanted = font.get_string_size(_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _title.get_theme_font_size("font_size")).x
		for line: String in _goal.text.split("\n"):
			wanted = maxf(wanted, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, _goal.get_theme_font_size("font_size")).x)
	custom_minimum_size.x = clampf(wanted + 28.0, 160.0 * _unit, MAX_WIDTH * _unit)
	_title.clip_text = true
	_goal.clip_text = true
	reset_size()
	# Сменилась ширина — правый край остаётся на месте, строка растёт влево.
	if _side >= 0.0:
		offset_left = -_side - size.x
		offset_right = -_side
	elif _bottom >= 0.0:
		# Низ на месте, вверх строка растёт сама: «осталось» появляется позже остального.
		offset_bottom = -_bottom
		offset_top = -_bottom


func _apply_visibility() -> void:
	var wanted: bool = _has_goal and (_show == Show.ALL or _urgent == (_show == Show.URGENT))
	var shown: bool = wanted and not _in_dialogue and not is_covered(self)
	if visible != shown:
		visible = shown


## Поверх комнаты что-то открыто (телефон, меню паузы, чтение, затемнение).
static func is_covered(from: Node) -> bool:
	if not from.is_inside_tree():
		return false
	for node: Node in from.get_tree().get_nodes_in_group(COVER_GROUP):
		var item: CanvasItem = node as CanvasItem
		if item != null and item.is_visible_in_tree():
			return true
	return false


# --- Для тестов --------------------------------------------------------------------------

func title_text() -> String:
	return _title.text if visible else ""


func time_text() -> String:
	return _time.text if visible and _time.visible else ""


func goal_text() -> String:
	return _goal.text if visible else ""
