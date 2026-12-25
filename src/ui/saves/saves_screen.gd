class_name SavesScreen
extends Control
## Окно сохранений (docs/tech/architecture.md, «Сохранения»; вид утвердил разработчик 25.12.2026): вкладки
## «Ручные» и «Авто», ячейки с картинкой. Одно на паузу и главное меню; из паузы открывается и на запись
## (`saving`). Пишет и читает `SaveSystem`, картинки делает `SavePictures`.

signal closed

const COLUMNS: int = 4
const AUTO_COLUMNS: int = 3
const CELL_WIDTH: float = 232.0
const GAP: float = 12.0
const BODY_HEIGHT: float = 548.0

## Открыт поверх паузы: города позади нет, «Назад» возвращает в паузу.
var in_game: bool = false
## Запись, а не загрузка: только ручные ячейки.
var saving: bool = false

var _auto: bool = false
var _unit: float = 1.0
var _center: CenterContainer
var _window: PanelContainer
var _notice: MenuNotice
## Слот → meta; повреждённых здесь нет.
var _saves: Dictionary = {}
## Слот → картинка с диска: смена вкладки и размера окна не читает её заново.
var _pictures: Dictionary = {}


func _ready() -> void:
	theme = DialogueSkin.theme()
	if not in_game:
		MenuPanel.add_city(self)
		var shade := ColorRect.new()
		shade.color = Color(0, 0, 0, 0.6)
		shade.set_anchors_preset(Control.PRESET_FULL_RECT)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(shade)
	_center = CenterContainer.new()
	_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_center)
	_read()
	# Загружают чаще всего последнее: открыта вкладка, где оно лежит.
	var latest: String = SaveSystem.latest()
	_auto = not saving and not latest.is_empty() and not SaveSystem.is_manual(latest)
	get_viewport().size_changed.connect(func() -> void: _build(_focused_slot()))
	_build(latest)


func _read() -> void:
	_saves.clear()
	for save: Dictionary in SaveSystem.list():
		_saves[str(save["slot"])] = save["meta"]


## Собрать окно заново; `slot` — какая ячейка выбрана.
func _build(slot: String = "") -> void:
	_unit = RoomHud.unit_for(get_viewport_rect().size)
	if _window != null:
		_center.remove_child(_window)
		_window.queue_free()
	_window = PanelContainer.new()
	_window.name = "Window"
	_window.add_theme_stylebox_override("panel", DialogueSkin.window_box(_unit))
	_center.add_child(_window)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", _px(12))
	_window.add_child(column)
	column.add_child(_header())
	var body: Control = _auto_cells() if _auto else _manual_cells()
	body.custom_minimum_size = Vector2(_width(), _px(BODY_HEIGHT))
	column.add_child(body)
	if _notice == null:
		_focus(slot)


func _header() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", _px(26))
	var title := Label.new()
	title.name = "Title"
	title.text = Loc.t("Сохранить") if saving else Loc.t("Загрузить")
	title.add_theme_font_override("font", GameTheme.font("heading"))
	title.add_theme_font_size_override("font_size", _px(26))
	title.add_theme_color_override("font_color", DialogueSkin.color("text"))
	row.add_child(title)
	row.add_child(_tab("Manual", Loc.t("Ручные"), false))
	row.add_child(_tab("Auto", Loc.t("Авто"), true))
	var air := Control.new()
	air.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(air)
	var back := Button.new()
	back.name = "Back"
	back.text = Loc.t("Назад")
	DialogueSkin.style_action(back, "", _unit)
	back.add_theme_font_size_override("font_size", _px(17))
	back.custom_minimum_size.x = _px(96)
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(leave)
	row.add_child(back)
	return row


func _tab(node_name: String, words: String, auto: bool) -> Button:
	var chosen: bool = _auto == auto
	var tab := Button.new()
	tab.name = node_name
	tab.text = words
	# Автосохранение пишет игра, игроку туда не записать.
	tab.disabled = saving and auto
	tab.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tab.add_theme_font_size_override("font_size", _px(20))
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var box := StyleBoxFlat.new()
		box.draw_center = false
		box.border_width_bottom = _px(2)
		var line: Color = DialogueSkin.color("accent")
		box.border_color = line if chosen else Color(line, 0.5 if state == "focus" else 0.0)
		box.content_margin_left = _px(6)
		box.content_margin_right = _px(6)
		box.content_margin_bottom = _px(4)
		tab.add_theme_stylebox_override(state, box)
	tab.add_theme_color_override("font_color", DialogueSkin.color("accent" if chosen else "text"))
	for role: String in ["font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		tab.add_theme_color_override(role, DialogueSkin.color("accent"))
	tab.add_theme_color_override("font_disabled_color", DialogueSkin.color("text_dim").lerp(DialogueSkin.color("panel"), 0.4))
	tab.pressed.connect(show_tab.bind(auto))
	return tab


func show_tab(auto: bool) -> void:
	if auto == _auto or (saving and auto):
		return
	_auto = auto
	_build()


func _manual_cells() -> Control:
	var grid: GridContainer = _grid(COLUMNS)
	for index: int in SaveSystem.MANUAL_SLOTS:
		grid.add_child(_cell(SaveSystem.manual_slot(index), _px(CELL_WIDTH)))
	return grid


func _auto_cells() -> Control:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", _px(12))
	var width: int = floori((_width() - _px(GAP) * (AUTO_COLUMNS - 1)) / float(AUTO_COLUMNS))
	var grid: GridContainer = _grid(AUTO_COLUMNS)
	# `list` отдаёт новые сверху, словарь порядок хранит.
	var days: Array = _saves.keys().filter(func(slot: String) -> bool: return SaveSystem.is_auto(slot))
	for index: int in SaveSystem.DAYS_KEPT:
		grid.add_child(_cell(str(days[index]) if index < days.size() else "none_%d" % index, width))
	column.add_child(grid)
	var heading := Label.new()
	heading.text = Loc.t("При выходе из игры")
	heading.add_theme_font_size_override("font_size", _px(17))
	heading.add_theme_color_override("font_color", DialogueSkin.color("text_dim"))
	heading.custom_minimum_size.y = _px(30)
	heading.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	column.add_child(heading)
	var last: SaveCell = _cell(SaveSystem.SLOT_EXIT, width)
	last.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(last)
	return column


func _grid(columns: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", _px(GAP))
	grid.add_theme_constant_override("v_separation", _px(GAP))
	return grid


func _cell(slot: String, width: int) -> SaveCell:
	var cell: SaveCell
	if _saves.has(slot):
		var meta: Dictionary = _saves[slot] as Dictionary
		cell = SaveCell.new(slot, width, _unit)
		cell.fill(_texture(slot, meta, SaveCell.picture_size(width)), when_text(meta), place_text(meta), _unit)
	else:
		# Файл есть, а не читается: записать поверх можно, загрузить нечего.
		cell = SaveCell.new(slot, width, _unit, Loc.t("Повреждено") if SaveSystem.exists(slot) else Loc.t("Пусто"))
		cell.disabled = not saving
	cell.pressed.connect(_on_cell.bind(slot))
	return cell


static func when_text(meta: Dictionary) -> String:
	var minute: int = int(meta.get("minute", 0))
	return Loc.t("День %d, %02d:%02d") % [int(meta.get("day", 1)), floori(minute / 60.0), minute % 60]


static func place_text(meta: Dictionary) -> String:
	return DialogueText.with_names(str(Locations.def_of(str(meta.get("location", ""))).get("title", "")))


## Уменьшаем заранее до пикселей экрана: сжатая на лету картинка рябит.
func _texture(slot: String, meta: Dictionary, size_px: Vector2i) -> Texture2D:
	if not _pictures.has(slot):
		_pictures[slot] = SavePictures.read(slot, meta)
	var image: Image = (_pictures[slot] as Image).duplicate() as Image
	var pixels: Vector2 = Vector2(size_px) * get_window().content_scale_factor
	image.resize(maxi(1, roundi(pixels.x)), maxi(1, roundi(pixels.y)), Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(image)


# --- Действия ----------------------------------------------------------------------------

func _on_cell(slot: String) -> void:
	if _notice != null:
		return
	if not saving:
		var error: String = LoadGame.from_slot(get_tree(), slot)
		if not error.is_empty():
			_show_notice(MenuNotice.tell(self, error), slot)
	elif SaveSystem.exists(slot):
		var question: String = Loc.t("Перезаписать сохранение?")
		if _saves.has(slot):
			var meta: Dictionary = _saves[slot] as Dictionary
			question += "\n%s, %s" % [when_text(meta), place_text(meta)]
		_show_notice(MenuNotice.ask(self, question, Loc.t("Перезаписать"), Loc.t("Отмена"), _write.bind(slot)), slot)
	else:
		_write(slot)


## Удачу показывает значок справа внизу (`SaveMark`) и сама ячейка.
func _write(slot: String) -> void:
	var error: String = SaveSystem.save(slot)
	_pictures.erase(slot)
	_read()
	_build(slot)
	if error.is_empty():
		_focus(slot)
	else:
		_show_notice(MenuNotice.tell(self, SaveSystem.result_text(error)), slot)


func _show_notice(notice: MenuNotice, slot: String) -> void:
	_notice = notice
	# Окошко того же тона, что окно под ним: без затемнения они сливаются. Гаснет вместе с ним.
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notice.add_child(dim)
	notice.move_child(dim, 0)
	notice.closed.connect(func() -> void:
		# Прежнее окошко могло смениться новым, пока гасло.
		if _notice == notice:
			_notice = null
			_focus(slot))


## Esc: открыт вопрос — закрыть его. false — закрывать нечего.
func close_question() -> bool:
	if _notice == null:
		return false
	_notice.close()
	return true


func leave() -> void:
	if in_game:
		closed.emit()
	else:
		get_tree().change_scene_to_file(Screens.MAIN_MENU)


## В паузе Esc разбирает она сама (`PauseMenu.back`).
func _unhandled_input(event: InputEvent) -> void:
	if in_game or not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if not close_question():
		leave()


func _focus(slot: String) -> void:
	var cells: Array = _window.find_children("Save_*", "SaveCell", true, false).filter(func(c: SaveCell) -> bool: return not c.disabled)
	for cell: SaveCell in cells:
		if cell.slot == slot:
			cell.grab_focus()
			return
	(cells[0] as Control if not cells.is_empty() else _window.find_child("Back", true, false) as Control).grab_focus()


func _focused_slot() -> String:
	var cell: SaveCell = get_viewport().gui_get_focus_owner() as SaveCell
	return cell.slot if cell != null else ""


func cell(slot: String) -> SaveCell:
	return _window.find_child("Save_" + slot, true, false) as SaveCell


func question_text() -> String:
	return _notice.text() if _notice != null else ""


func _width() -> int:
	return _px(CELL_WIDTH) * COLUMNS + _px(GAP) * (COLUMNS - 1)


func _px(value: float) -> int:
	return roundi(value * _unit)
