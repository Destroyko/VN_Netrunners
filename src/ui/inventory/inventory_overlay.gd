extends CanvasLayer
## Окно инвентаря (`I`) поверх сцены квартиры и стола (docs/gameplay/inventory.md): сетка мелких
## квадратных ячеек, закрытые бледные — их открывает прокачка. Что за вещь — подсказка под мышью,
## действия — меню по клику (`ItemMenu`). Справа может стоять второе окно — холодильник, стеллаж или гнездо USB (`UsbPanel`).
## Клик по системному блоку открывает не инвентарь, а меню (`SystemBlockMenu`).
##
## Правил здесь нет: всё делает `Inventory` (и `Room` для гнезда ПК). Есть там же, где телефон
## (`PhoneOverlay.in_game`): в меню и настройках инвентаря нет. Оформление — общее с окном диалога
## и интерфейсом комнаты (`DialogueSkin`).

## Чётное: прокачка открывает по две ячейки.
const HERO_COLUMNS: int = 6
const OTHER_COLUMNS: int = 5
## Сколько рядов видно без прокрутки (холодильник — все 6 сразу).
const VISIBLE_ROWS: int = 6
## Размеры на экране 1280×720; на большем растут вместе с интерфейсом.
const GAP: float = 5.0
const TITLE_SIZE: int = 16
const TEXT_SIZE: int = 13
const WINDOW_GAP: float = 12.0

## Окно инвентаря; виден — инвентарь открыт.
var panel: PanelContainer
## Гнездо USB справа.
var usb_panel: UsbPanel
## Меню системного блока.
var pc_menu: SystemBlockMenu
## Меню вещи.
var item_menu: ItemMenu
var _row: HBoxContainer
var _other_panel: PanelContainer
var _status: Label
## Открытый рядом контейнер ("" — только инвентарь героя).
var _other: String = ""
var _selected: String = ""
var _status_text: String = ""


func _ready() -> void:
	layer = 39
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	close()
	EventBus.inventory_changed.connect(func(_c: String) -> void: refresh())
	get_viewport().size_changed.connect(_on_resized)


## Открыть инвентарь; `other` — контейнер рядом. У системного блока (`Inventory.PC`) — его меню.
func open(other: String = "") -> void:
	if not PhoneOverlay.in_game():
		return
	close()
	if other == Inventory.PC:
		pc_menu.open_at(get_viewport().get_mouse_position(), _unit())
		return
	_other = other
	_show_window()


## Инвентарь и гнездо USB. Флешка выбрана сразу: в гнезде — её вынимают, в инвентаре — вставляют.
func open_usb() -> void:
	if not PhoneOverlay.in_game():
		return
	close()
	usb_panel.visible = true
	_selected = str(Room.inserted().get("uid", ""))
	for entry: Dictionary in Inventory.list(Inventory.HERO):
		if _selected.is_empty() and Inventory.accepts(Inventory.PC, str(entry["kind"])):
			_selected = str(entry["uid"])
	_show_window()


func _show_window() -> void:
	panel.visible = true
	_other_panel.visible = not _other.is_empty()
	refresh()


func close() -> void:
	panel.visible = false
	usb_panel.visible = false
	_other_panel.visible = false
	pc_menu.close()
	_other = ""
	_selected = ""
	item_menu.close()
	_status_text = ""


func toggle() -> void:
	if panel.visible:
		close()
	else:
		open()


func is_open() -> bool:
	return panel.visible


func other_container() -> String:
	return _other


## Открыто что-то от системного блока: меню или гнездо USB.
func is_case_open() -> bool:
	return pc_menu.visible or is_usb_open()


func is_usb_open() -> bool:
	return panel.visible and usb_panel.visible


func refresh() -> void:
	if not panel.visible:
		return
	if not _selected.is_empty() and Inventory.find(_selected).is_empty():
		_selected = ""
	var unit: float = _unit()
	_row.add_theme_constant_override("separation", roundi(WINDOW_GAP * unit))
	_fill_hero(unit)
	if _other_panel.visible:
		_fill_other(unit)
	if usb_panel.visible:
		usb_panel.refresh(_selected, unit)
	# Окно меньше прежнего само не сожмётся: без этого оно остаётся прошлого размера.
	_row.reset_size()


func _unit() -> float:
	return RoomHud.unit_for(get_viewport().get_visible_rect().size)


func _on_resized() -> void:
	# Меню стоит у курсора прежнего экрана — проще открыть заново.
	pc_menu.close()
	item_menu.close()
	refresh()


# --- Окна ---------------------------------------------------------------------------------

func _fill_hero(unit: float) -> void:
	_clear(panel)
	panel.add_theme_stylebox_override("panel", DialogueSkin.window_box(unit))
	var column: VBoxContainer = _column(panel, unit)
	column.add_child(window_head(Loc.t("Инвентарь"), _count_text(Inventory.HERO), unit, close))
	column.add_child(_grid(Inventory.HERO, HERO_COLUMNS, unit))
	_status = Label.new()
	_status.name = "Status"
	_status.theme_type_variation = "WarnLabel"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_font_size_override("font_size", roundi(TEXT_SIZE * unit))
	column.add_child(_status)
	_say(_status_text)


func _fill_other(unit: float) -> void:
	_clear(_other_panel)
	_other_panel.add_theme_stylebox_override("panel", DialogueSkin.window_box(unit))
	var column: VBoxContainer = _column(_other_panel, unit)
	column.add_child(window_head(Loc.t(str(Inventory.TITLES.get(_other, _other))), _count_text(_other), unit, close))
	column.add_child(_grid(_other, OTHER_COLUMNS, unit))


func _clear(box: Control) -> void:
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _column(box: Control, unit: float) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", roundi(10 * unit))
	box.add_child(column)
	return column


func _count_text(container: String) -> String:
	return "%d / %d" % [Inventory.list(container).size(), Inventory.capacity(container)]


## Шапка окна: название, справа — заполненность и крестик.
static func window_head(title: String, count: String, unit: float, on_close: Callable) -> HBoxContainer:
	var head := HBoxContainer.new()
	head.name = "Head"
	head.add_theme_constant_override("separation", roundi(8 * unit))
	var label := Label.new()
	label.name = "Title"
	label.text = title
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_override("font", GameTheme.font("heading"))
	label.add_theme_font_size_override("font_size", roundi(TITLE_SIZE * unit))
	head.add_child(label)
	var filled := Label.new()
	filled.name = "Count"
	filled.text = count
	filled.theme_type_variation = "DimLabel"
	filled.add_theme_font_size_override("font_size", roundi(TEXT_SIZE * unit))
	head.add_child(filled)
	var cross := Button.new()
	cross.name = "Close"
	cross.text = "×"
	cross.theme_type_variation = "DialogueQuick"
	cross.tooltip_text = Loc.t("Закрыть (Esc)")
	cross.focus_mode = Control.FOCUS_NONE
	cross.custom_minimum_size = Vector2(24, 24) * unit
	cross.add_theme_font_size_override("font_size", roundi(20 * unit))
	cross.pressed.connect(on_close)
	head.add_child(cross)
	return head


# --- Сетка --------------------------------------------------------------------------------

func _grid(container: String, columns: int, unit: float) -> Control:
	var items: Array = Inventory.list(container)
	var open_cells: int = Inventory.capacity(container)
	# Сюжетная вещь может лечь и сверх лимита: её ячейка тоже видна.
	var cells: int = maxi(Inventory.max_capacity(container), items.size())
	var rows: int = ceili(float(cells) / columns)
	var gap: int = roundi(GAP * unit)
	var grid := GridContainer.new()
	grid.name = "Grid_" + container
	grid.columns = columns
	grid.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	grid.add_theme_constant_override("h_separation", gap)
	grid.add_theme_constant_override("v_separation", gap)
	# Бросить вещь на сетку, хоть между ячейками, — переложить сюда.
	grid.set_drag_forwarding(Callable(), _can_drop.bind(container), _drop.bind(container))
	for i: int in cells:
		var cell := ItemCell.new(unit)
		cell.name = "Slot_%d" % i
		if i < items.size():
			var entry: Dictionary = items[i] as Dictionary
			var uid: String = str(entry["uid"])
			cell.show_item(entry, uid == _selected)
			cell.pressed.connect(select.bind(uid))
			cell.set_drag_forwarding(_drag.bind(uid, cell), _can_drop.bind(container), _drop.bind(container))
			cell.gui_input.connect(_on_cell_input.bind(uid))
		else:
			if i >= open_cells:
				cell.show_locked()
			cell.set_drag_forwarding(Callable(), _can_drop.bind(container), _drop.bind(container))
		grid.add_child(cell)
	if rows <= VISIBLE_ROWS:
		return grid
	var scroll := ScrollContainer.new()
	var side: float = roundf(ItemCell.SIDE * unit)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(columns * side + (columns - 1) * gap + 12 * unit, VISIBLE_ROWS * (side + gap) - gap)
	scroll.add_child(grid)
	return scroll


func _drag(_at: Vector2, uid: String, cell: ItemCell) -> Variant:
	panel.set_drag_preview(cell.drag_picture())
	return {"inventory_uid": uid}


func _can_drop(_at: Vector2, data: Variant, container: String) -> bool:
	if not (data is Dictionary) or not (data as Dictionary).has("inventory_uid"):
		return false
	var found: Dictionary = Inventory.find(str((data as Dictionary)["inventory_uid"]))
	return not found.is_empty() and str(found["container"]) != container \
		and Inventory.accepts(container, str((found["entry"] as Dictionary)["kind"]))


func _drop(_at: Vector2, data: Variant, container: String) -> void:
	move_to(str((data as Dictionary)["inventory_uid"]), container)


## Правая кнопка по флешке при открытом гнезде USB — сразу вставить.
func _on_cell_input(event: InputEvent, uid: String) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_RIGHT \
			and is_usb_open() and usb_panel.can_insert({"inventory_uid": uid}):
		usb_panel.insert(uid)


## Переложить и сказать, если не вышло («Холодильник: заполнен»).
func move_to(uid: String, container: String) -> void:
	_say(Inventory.move(uid, container))


## Клик по вещи: ячейка светится, под ней — меню действий.
func select(uid: String) -> void:
	# Место — до refresh: он собирает ячейки заново.
	var at: Vector2 = _menu_point(uid)
	_selected = uid
	_status_text = ""
	refresh()
	var found: Dictionary = Inventory.find(uid)
	if not found.is_empty():
		item_menu.open_at(at, _unit(), _actions_for(found))


func _menu_point(uid: String) -> Vector2:
	var found: Dictionary = Inventory.find(uid)
	var cell: ItemCell = null
	if not found.is_empty():
		var here: String = str(found["container"])
		if here == Inventory.PC:
			cell = usb_panel.cell()
		elif here == Inventory.HERO or here == _other:
			cell = slot(here, Inventory.list(here).find(found["entry"]))
	if cell == null:
		return get_viewport().get_mouse_position()
	var rect: Rect2 = cell.get_global_rect()
	return Vector2(rect.position.x, rect.end.y + roundf(GAP * _unit()))


## Меню закрылось — вещь больше не выбрана. Ячейки не пересобираем: клик, закрывший меню, может идти
## как раз по одной из них.
func _on_item_menu_closed() -> void:
	_selected = ""
	for cell: Node in _row.find_children("Slot_*", "ItemCell", true, false):
		(cell as ItemCell).set_pressed_no_signal(false)
		(cell as ItemCell).set_fits(false)


func _say(text: String) -> void:
	_status_text = text
	if _status != null and is_instance_valid(_status):
		_status.text = text
		_status.visible = not text.is_empty()


# --- Действия с вещью ---------------------------------------------------------------------

func _actions_for(found: Dictionary) -> Array[Dictionary]:
	var entry: Dictionary = found["entry"] as Dictionary
	var here: String = str(found["container"])
	var uid: String = str(entry["uid"])
	var kind: String = str(entry["kind"])
	var actions: Array[Dictionary] = []
	if here == Inventory.PC:
		actions.append({"id": "Eject", "text": Loc.t("Вынуть"), "run": _then_close(usb_panel.eject)})
	elif is_usb_open() and usb_panel.can_insert({"inventory_uid": uid}):
		actions.append({"id": "Insert", "text": Loc.t("Вставить"), "run": _then_close(usb_panel.insert.bind(uid))})
	if Inventory.is_consumable(kind):
		actions.append({"id": "Eat", "text": Loc.t("Выпить") if Inventory.is_drink(kind) else Loc.t("Съесть"), "run": _then_close(Inventory.eat.bind(uid))})
	# Переложить — в другой открытый контейнер (из инвентаря туда, оттуда — в инвентарь).
	var target: String = _other if here == Inventory.HERO else Inventory.HERO
	if here != Inventory.PC and not target.is_empty() and Inventory.accepts(target, kind):
		actions.append({"id": "Move", "text": "→ " + Loc.t(str(Inventory.TITLES.get(target, target))), "run": _then_close(move_to.bind(uid, target))})
	if not Inventory.is_food(kind):
		actions.append({"id": "Rename", "text": Loc.t("Переименовать"), "run": func() -> void:
			item_menu.ask_name(Inventory.label_of(entry), Inventory.name_of(kind), func(text: String) -> void:
				item_menu.close()
				Inventory.rename(uid, text))})
	actions.append({"id": "Discard", "text": Loc.t("Выбросить"),
		"off": Loc.t("Квестовый предмет: пока задача не закончена, не выбросить.") if Inventory.is_locked(entry) else "",
		"run": func() -> void:
			item_menu.ask(Loc.t("Выбросить насовсем?"), _then_close(func() -> void: _say(Inventory.discard(uid))))})
	return actions


## Сначала закрыть меню: действие пересобирает ячейки.
func _then_close(run: Callable) -> Callable:
	return func() -> void:
		item_menu.close()
		run.call()


# --- Ввод ---------------------------------------------------------------------------------

func _process(_delta: float) -> void:
	# Интерфейс на время разговора прячется; кончился — окно снова на месте, как было.
	visible = not DialogueManager.is_active()
	# Меню игры открылось или сцена ушла — окно закрывается.
	if (panel.visible or pc_menu.visible) and not PhoneOverlay.in_game():
		close()


func _input(event: InputEvent) -> void:
	if visible and (panel.visible or pc_menu.visible) and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		# Esc при меню вещи закрывает только его.
		if item_menu.visible:
			item_menu.close()
		else:
			close()


func _unhandled_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode != KEY_I:
		return
	var focus: Control = get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit or DialogueManager.is_active() or not PhoneOverlay.in_game():
		return
	get_viewport().set_input_as_handled()
	toggle()


func _build() -> void:
	# Окна стоят рядом по середине экрана, верхними краями вровень; мимо окон клики идут в сцену.
	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.theme = DialogueSkin.theme()
	add_child(center)
	_row = HBoxContainer.new()
	_row.name = "Windows"
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_row)
	panel = PanelContainer.new()
	panel.name = "Inventory"
	_other_panel = PanelContainer.new()
	_other_panel.name = "Other"
	usb_panel = UsbPanel.new()
	usb_panel.close_requested.connect(close)
	usb_panel.picked.connect(select)
	usb_panel.said.connect(_say)
	for window: PanelContainer in [panel, _other_panel, usb_panel]:
		window.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		_row.add_child(window)
	pc_menu = SystemBlockMenu.new()
	pc_menu.theme = DialogueSkin.theme()
	pc_menu.usb_requested.connect(open_usb)
	add_child(pc_menu)
	item_menu = ItemMenu.new()
	item_menu.theme = DialogueSkin.theme()
	item_menu.closed.connect(_on_item_menu_closed)
	add_child(item_menu)


# --- Для тестов --------------------------------------------------------------------------

func slot(container: String, index: int) -> ItemCell:
	return _row.find_child("Grid_" + container, true, false).get_node_or_null("Slot_%d" % index) as ItemCell


## Действие в меню вещи; null — такого нет или меню закрыто.
func detail(action_name: String) -> Button:
	return item_menu.row(action_name) if item_menu.visible else null


func rename_field() -> LineEdit:
	return item_menu.name_field()


func status_text() -> String:
	return _status_text
