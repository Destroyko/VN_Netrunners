class_name UsbPanel
extends PanelContainer
## Гнездо USB системного блока: одна ячейка справа от инвентаря (docs/gameplay/inventory.md). Флешку
## вставляют кнопкой в инвентаре, перетаскиванием или правой кнопкой; обратно — так же.
##
## Правил здесь нет: вставить и вынуть — `Room`. Окно живёт внутри `InventoryOverlay`: закрыл одно —
## закрылись оба.

## Закрыть окно (оно закрывает и инвентарь).
signal close_requested
## Вещь в гнезде выбрали: описание и действия показывает инвентарь.
signal picked(uid: String)
## Почему не вышло — строка статуса инвентаря.
signal said(text: String)

var _cell: ItemCell
var _dragging_fit: bool = false
var _selected: String = ""


func _init() -> void:
	name = "UsbPanel"


## Собрать заново: `selected` — что выбрано в инвентаре, `unit` — во сколько раз экран больше 1280×720.
func refresh(selected: String, unit: float) -> void:
	_selected = selected
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	add_theme_stylebox_override("panel", DialogueSkin.window_box(unit))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", roundi(10 * unit))
	add_child(column)
	column.add_child(InventoryOverlay.window_head("USB", "", unit, func() -> void: close_requested.emit()))
	_cell = ItemCell.new(unit)
	_cell.name = "Slot_usb"
	_cell.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(_cell)
	var caption := Label.new()
	caption.name = "Caption"
	caption.theme_type_variation = "DimLabel"
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	caption.custom_minimum_size.x = roundf(120 * unit)
	caption.add_theme_font_size_override("font_size", roundi(InventoryOverlay.TEXT_SIZE * unit))
	column.add_child(caption)
	var plugged: Dictionary = Room.inserted()
	if plugged.is_empty():
		_cell.show_empty("usb")
		caption.text = Loc.t("Пусто")
	else:
		var uid: String = str(plugged["uid"])
		_cell.show_item(plugged, uid == selected)
		_cell.pressed.connect(func() -> void: picked.emit(uid))
		caption.text = Inventory.label_of(plugged)
	_cell.set_drag_forwarding(_drag, func(_at: Vector2, data: Variant) -> bool: return can_insert(data),
		func(_at: Vector2, data: Variant) -> void: insert(str((data as Dictionary)["inventory_uid"])))
	_cell.gui_input.connect(_on_cell_input)
	_light()


func cell() -> ItemCell:
	return _cell


## Пока тащат подходящую вещь — гнездо светится: видно, куда бросить.
func _notification(what: int) -> void:
	if _cell == null or not is_instance_valid(_cell):
		return
	if what == NOTIFICATION_DRAG_BEGIN:
		_dragging_fit = can_insert(get_viewport().gui_get_drag_data())
		_light()
	elif what == NOTIFICATION_DRAG_END:
		_dragging_fit = false
		_light()


func _light() -> void:
	_cell.set_fits(_dragging_fit or can_insert({"inventory_uid": _selected}))


func can_insert(data: Variant) -> bool:
	if not (data is Dictionary) or not (data as Dictionary).has("inventory_uid"):
		return false
	var found: Dictionary = Inventory.find(str((data as Dictionary)["inventory_uid"]))
	return not found.is_empty() and str(found["container"]) != Inventory.PC \
		and Inventory.accepts(Inventory.PC, str((found["entry"] as Dictionary)["kind"])) \
		and Room.inserted().is_empty()


func insert(uid: String) -> void:
	var report: Dictionary = Room.insert(uid, Filesystem.for_node(Network.HOME_ID))
	said.emit("" if bool(report["ok"]) else "\n".join(report["lines"] as PackedStringArray))


func eject() -> void:
	said.emit(Room.eject())


func _drag(_at: Vector2) -> Variant:
	var plugged: Dictionary = Room.inserted()
	if plugged.is_empty():
		return null
	set_drag_preview(_cell.drag_picture())
	return {"inventory_uid": str(plugged["uid"])}


func _on_cell_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_RIGHT and not Room.inserted().is_empty():
		eject()
