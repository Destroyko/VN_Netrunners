class_name ShopApp
extends VBoxContainer
## Приложение «Магазин» — доставка еды (docs/gameplay/needs.md): каталог с «Заказать» и заказы в
## пути. Привезённое — в инвентаре героя (`I`), там его и едят; места нет — «инвентарь заполнен».
## Правил здесь нет: всё делает `Shop`.

var _column: VBoxContainer
var _items: VBoxContainer
var _orders: VBoxContainer
var _status: Label


func _init() -> void:
	name = "ShopApp"
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Всё в прокрутке: каталог и заказы не раздвигают окно вниз.
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_column = VBoxContainer.new()
	_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(_column)
	_column.add_child(_caption(Loc.t("Доставка")))
	_items = _box("Items")
	_column.add_child(_caption(Loc.t("В пути")))
	_orders = _box("Orders")
	_status = _text("")
	_status.name = "Status"
	_column.add_child(_status)


func _ready() -> void:
	EventBus.money_changed.connect(func(_m: int, _d: int) -> void: refresh())
	# «Через N мин» у заказов в пути тает вместе с часами.
	EventBus.time_advanced.connect(func(_m: int, _p: int) -> void: refresh())
	for sig: Signal in [EventBus.order_placed, EventBus.order_delivered]:
		sig.connect(func(_id: String) -> void: refresh())
	EventBus.inventory_changed.connect(func(_c: String) -> void: refresh())
	refresh()


func refresh() -> void:
	_clear(_items)
	var catalog: Dictionary = Shop.catalog()
	for id: String in catalog.keys():
		var def: Dictionary = catalog[id]
		var price: int = int(def.get("price", 0))
		var error: String = Shop.order_error(id)
		var row: HBoxContainer = _row("Item_" + id, "%s: %s" % [Shop.title_of(id), Money.text(price)], Loc.t("Заказать"),
			not error.is_empty(), func() -> void: Shop.order(id))
		row.get_node("Action").tooltip_text = error
		_items.add_child(row)
	_clear(_orders)
	for o: Dictionary in Shop.orders():
		var left: int = maxi(int(o["arrive_at"]) - Clock.total_minutes(), 0)
		_orders.add_child(_text(Loc.t("%s: через %d мин") % [Shop.title_of(str(o["item"])), left]))
	if Shop.orders().is_empty():
		_orders.add_child(_text(Loc.t("Ничего")))
	var room: int = Inventory.free_slots(Inventory.HERO) - Shop.orders().size()
	_status.text = Loc.t("Инвентарь заполнен") if room <= 0 else Loc.t("Свободно в инвентаре: %d") % room


func _row(row_name: String, caption: String, action: String, disabled: bool, on_press: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = row_name
	var label := _text(caption)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# На телефоне длинное название переносится, иначе кнопка уходит за край экрана.
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(label)
	var button := Button.new()
	button.name = "Action"
	button.text = action
	button.disabled = disabled
	button.pressed.connect(on_press)
	row.add_child(button)
	return row


func _box(box_name: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = box_name
	_column.add_child(box)
	return box


func _clear(box: Container) -> void:
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _text(text: String) -> Label:
	var label := Label.new()
	label.text = text
	return label


func _caption(text: String) -> Label:
	var label := _text(text)
	label.theme_type_variation = "SectionLabel"
	return label
