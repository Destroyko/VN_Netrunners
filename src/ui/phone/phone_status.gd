class_name PhoneStatus
extends HBoxContainer
## Строка состояния телефона: время, деньги, непрочитанное. Бодрость и голод — в интерфейсе комнаты
## (`VitalsRow`, 22.12.2026). Только читает `Clock`, `GameState`, `Mailbox`, `Messenger` и слушает шину.

var _time: Label
var _money: Label
var _unread: Label


func _init() -> void:
	name = "Status"
	add_theme_constant_override("separation", 8)
	_time = _label("Time")
	_money = _label("Money")
	_money.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_money.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_unread = _label("Unread")
	_unread.add_theme_color_override("font_color", Color("#ffcf5a"))


func _ready() -> void:
	EventBus.time_advanced.connect(func(_m: int, _p: int) -> void: refresh())
	EventBus.money_changed.connect(func(_money_now: int, _delta: int) -> void: refresh())
	for sig: Signal in [EventBus.mail_received, EventBus.message_received]:
		sig.connect(func(_uid: String, _id: String) -> void: refresh())
	EventBus.mail_read.connect(func(_uid: String, _id: String) -> void: refresh())
	EventBus.messages_read.connect(func(_contact: String) -> void: refresh())
	refresh()


func refresh() -> void:
	_time.text = "%02d:%02d" % [Clock.hour(), Clock.minute_of_hour()]
	_money.text = Money.text(GameState.money)
	var unread: int = unread_total()
	_unread.text = "● %d" % unread if unread > 0 else ""


## Только то, что можно прочесть в телефоне: число на значке, за которым ничего нет, выглядит ошибкой.
static func unread_total() -> int:
	return Messenger.unread_count() + (Mailbox.unread_count() if PhoneOverlay.HAS_MAIL else 0)


func _label(node_name: String) -> Label:
	var label := Label.new()
	label.name = node_name
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(label)
	return label


# --- Для тестов --------------------------------------------------------------------------

func money_text() -> String:
	return _money.text


func unread_text() -> String:
	return _unread.text
