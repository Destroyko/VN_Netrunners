class_name BankApp
extends VBoxContainer
## Приложение «Банк» (docs/gameplay/economy.md, «Приложение банка»): баланс, счета к оплате со
## сроком и пеней, история операций. Правил здесь нет: «Оплатить» — это `Economy.pay`.

var _balance: Label
var _bills: VBoxContainer
var _history: ItemList


func _init() -> void:
	name = "BankApp"
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Всё в прокрутке: несколько счетов не раздвигают окно вниз.
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var column = VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)
	scroll.add_child(column)
	# Баланс — карточка вверху: подпись мелко, сумма крупно, как в банковских приложениях.
	var card := PanelContainer.new()
	card.theme_type_variation = "CardPanel"
	column.add_child(card)
	var card_rows := VBoxContainer.new()
	card_rows.add_theme_constant_override("separation", 0)
	card.add_child(card_rows)
	card_rows.add_child(_caption(Loc.t("Баланс"), "SmallLabel"))
	_balance = Label.new()
	_balance.name = "Balance"
	_balance.add_theme_font_size_override("font_size", 26)
	card_rows.add_child(_balance)
	column.add_child(_caption(Loc.t("Счета")))
	_bills = VBoxContainer.new()
	_bills.name = "Bills"
	column.add_child(_bills)
	column.add_child(_caption(Loc.t("История")))
	_history = ItemList.new()
	_history.name = "History"
	_history.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_history.auto_height = true
	column.add_child(_history)


func _ready() -> void:
	EventBus.money_changed.connect(func(_m: int, _d: int) -> void: refresh())
	for sig: Signal in [EventBus.bill_issued, EventBus.bill_overdue, EventBus.bill_paid]:
		sig.connect(func(_id: String) -> void: refresh())
	EventBus.day_started.connect(func(_day: int) -> void: refresh())
	EventBus.money_changed.connect(func(_m: int, _d: int) -> void: _tell_viewed())
	refresh()
	_tell_viewed()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_node_ready():
		_tell_viewed()


## Игрок смотрит на баланс: открыл банк, вернулся к нему или деньги пришли у него на глазах.
func _tell_viewed() -> void:
	# Банк, оставленный открытым на мониторе, пока герой ходит по комнате, никто не читает.
	if is_visible_in_tree() and not PcScreen.holds(self):
		EventBus.bank_viewed.emit()


func refresh() -> void:
	_balance.text = Money.text(GameState.money)
	for child: Node in _bills.get_children():
		_bills.remove_child(child)
		child.queue_free()
	var open: Array = Economy.unpaid()
	if open.is_empty():
		var none := Label.new()
		none.text = Loc.t("Неоплаченных счетов нет")
		none.theme_type_variation = "DimLabel"
		_bills.add_child(none)
	for b: Dictionary in open:
		_bills.add_child(_bill_row(b))
	_history.clear()
	var list: Array = Economy.history()
	# Пустой список — голая рамка на пол-экрана; пока операций нет, стоит один заголовок.
	_history.visible = not list.is_empty()
	for i: int in range(list.size() - 1, -1, -1):
		var h: Dictionary = list[i]
		_history.add_item("%s %02d:%02d   %s   %s" % [
			Clock.format_date(int(h["day"])), int(h["minute"]) / 60, int(h["minute"]) % 60,
			Money.delta(int(h["amount"])), str(h["label"])])


## Счёт — карточка: что и до какого числа, справа «Оплатить».
func _bill_row(b: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = "Bill_" + str(b["id"])
	card.theme_type_variation = "TaskCard"
	var row := HBoxContainer.new()
	card.add_child(row)
	var text := Label.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var line: String = Loc.t("%s: %s, до %s") % [str(b["title"]), Money.text(Economy.total_of(b)), Clock.format_date(int(b["due_day"]))]
	if Economy.is_overdue(b):
		line += Loc.t(", просрочено, пеня %s") % Money.text(int(b["penalty"]))
	text.text = line
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(text)
	var pay := Button.new()
	pay.name = "Pay"
	pay.text = Loc.t("Оплатить")
	pay.theme_type_variation = "AccentButton"
	pay.disabled = not GameState.can_afford(Economy.total_of(b))
	pay.pressed.connect(func() -> void: Economy.pay(str(b["id"])))
	pay.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pay)
	return card


## Подпись раздела («Счета», «История»): цвет акцента, как заголовки разделов в «Задачах».
func _caption(text: String, variation: String = "SectionLabel") -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = variation
	return label
