class_name MessagesApp
extends VBoxContainer
## Приложение «Сообщения» (docs/gameplay/messages.md) — в телефоне и на ПК, данные одни.
## Список чатов (непрочитанные — с числом) → переписка и кнопки ответа. Правил здесь нет:
## всё делает `Messenger`.
##
## В телефоне — одна колонка: список чатов или переписка. На ПК (`set_wide`) — как WhatsApp или
## Telegram на компьютере: слева чаты с последним сообщением, справа открытый чат.

const CHATS_WIDTH: float = 200.0
const PREVIEW_CHARS: int = 28

## Доля ширины переписки под одну реплику и поля пузыря.
const BUBBLE_SHARE: float = 0.78
const BUBBLE_PAD: float = 24.0

## Переписка пузырями: окно ПК в теме с боковыми панелями (`chrome`).
var _bubbles: bool = false
var _side_panel: PanelContainer
var _main_panel: PanelContainer
var _chats: VBoxContainer
var _body: HBoxContainer
var _back: Button
var _placeholder: Label
## Два столбца (ПК) или одна колонка (телефон).
var _wide: bool = false
var _thread_view: VBoxContainer
var _thread_title: Label
var _thread_lines: VBoxContainer
var _thread_scroll: ScrollContainer
var _replies: VBoxContainer
## Открытый чат ("" — список чатов).
var _contact: String = ""


func _init() -> void:
	name = "MessagesApp"
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body = HBoxContainer.new()
	_body.name = "Body"
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 10)
	add_child(_body)
	_chats = VBoxContainer.new()
	_chats.name = "Chats"
	_chats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_side_panel = PanelContainer.new()
	_side_panel.theme_type_variation = "SidePanel"
	_side_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_side_panel.add_child(_chats)
	_body.add_child(_side_panel)
	_main_panel = PanelContainer.new()
	_main_panel.theme_type_variation = "ReaderPanel"
	_main_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(_main_panel)
	_thread_view = VBoxContainer.new()
	_thread_view.name = "Thread"
	_thread_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_thread_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_main_panel.add_child(_thread_view)
	_placeholder = Label.new()
	_placeholder.name = "Placeholder"
	_placeholder.text = Loc.t("Выберите чат")
	_placeholder.theme_type_variation = "DimLabel"
	_placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_placeholder.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_placeholder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_placeholder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_placeholder.visible = false
	_main_panel.add_child(_placeholder)
	var head := HBoxContainer.new()
	_thread_view.add_child(head)
	_back = Button.new()
	_back.name = "Back"
	_back.text = Loc.t("‹ Чаты")
	_back.flat = true
	_back.pressed.connect(show_chats)
	head.add_child(_back)
	_thread_title = Label.new()
	_thread_title.name = "Title"
	_thread_title.add_theme_font_override("font", GameTheme.font("heading"))
	head.add_child(_thread_title)
	_thread_scroll = ScrollContainer.new()
	_thread_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_thread_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_thread_view.add_child(_thread_scroll)
	_thread_lines = VBoxContainer.new()
	_thread_lines.name = "Lines"
	_thread_lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_thread_lines.add_theme_constant_override("separation", 6)
	_thread_scroll.add_child(_thread_lines)
	_replies = VBoxContainer.new()
	_replies.name = "Replies"
	_thread_view.add_child(_replies)


func _ready() -> void:
	# Свёрнутое окно ПК вернули на экран: пришедшее за это время теперь видно.
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree() and not _contact.is_empty():
			_refresh())
	var theme_id: String = DesktopWindow.theme_of(self)
	_bubbles = not theme_id.is_empty() and GameTheme.has_role("chrome", theme_id)
	if _bubbles:
		_body.add_theme_constant_override("separation", 0)
		_chats.add_theme_constant_override("separation", 0)
		_thread_scroll.resized.connect(_fit_bubbles)
	EventBus.message_received.connect(func(_uid: String, _id: String) -> void: _refresh())
	EventBus.message_typing.connect(func(_contact: String) -> void: _refresh())
	_refresh()


## Вид для ПК: два столбца, чаты всегда видны слева.
func set_wide(on: bool) -> void:
	_wide = on
	_side_panel.size_flags_horizontal = Control.SIZE_FILL if on else Control.SIZE_EXPAND_FILL
	_chats.custom_minimum_size = Vector2(CHATS_WIDTH if on else 0.0, 0)
	_back.visible = not on
	if is_inside_tree():
		_refresh()


func is_wide() -> bool:
	return _wide


func current_chat() -> String:
	return _contact


## Список чатов: имя собеседника и число непрочитанных.
func show_chats() -> void:
	_contact = ""
	_refresh()


func open_chat(contact: String) -> void:
	_contact = contact
	Messenger.mark_read(contact)
	_refresh()


func _refresh() -> void:
	if _wide:
		# Два столбца: чаты всегда, справа — открытый чат или подсказка.
		_side_panel.visible = true
		_main_panel.visible = true
		_thread_view.visible = not _contact.is_empty()
		_placeholder.visible = _contact.is_empty()
		if not _contact.is_empty():
			_mark_seen()
			_fill_thread()
		_fill_chats()
		return
	_placeholder.visible = false
	_side_panel.visible = _contact.is_empty()
	_main_panel.visible = not _contact.is_empty()
	_thread_view.visible = not _contact.is_empty()
	if _contact.is_empty():
		_fill_chats()
	else:
		_mark_seen()
		_fill_thread()


## Прочитано то, что на экране: у убранного телефона чат остаётся открытым, но игрок его не видит.
## Отошёл от ПК — чат виден на мониторе издали, но не прочитан.
func _mark_seen() -> void:
	if is_visible_in_tree() and not PcScreen.holds(self):
		Messenger.mark_read(_contact)


func _fill_chats() -> void:
	_clear(_chats)
	# С перепиской и те, кому герой может написать первым.
	var contacts: PackedStringArray = Messenger.chat_list()
	if contacts.is_empty():
		var empty := Label.new()
		empty.name = "Empty"
		empty.text = Loc.t("Пусто")
		if _bubbles:
			empty.theme_type_variation = "DimLabel"
			empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			empty.custom_minimum_size = Vector2(0, 48)
			empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_chats.add_child(empty)
		return
	for contact: String in contacts:
		var button := Button.new()
		button.name = "Chat_" + contact
		button.theme_type_variation = "RowButton" if _bubbles else "ListRow"
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var unread: int = Messenger.unread_count(contact)
		button.text = name_of(contact) + ("  (%d)" % unread if unread > 0 else "")
		if _wide:
			# На ПК под именем — начало последнего сообщения, как в мессенджерах; открытый чат выделен.
			button.text += "\n" + last_preview(contact)
			button.toggle_mode = true
			button.button_pressed = contact == _contact
			button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.pressed.connect(open_chat.bind(contact))
		_chats.add_child(button)


func _fill_thread() -> void:
	_thread_title.text = name_of(_contact)
	_clear(_thread_lines)
	for entry: Dictionary in Messenger.thread(_contact):
		var mine: bool = str(entry.get("kind", "")) == Messenger.OUT
		var line := Label.new()
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if mine else HORIZONTAL_ALIGNMENT_LEFT
		line.text = "%s\n%02d:%02d" % [Messenger.text_of(entry), int(entry.get("minute", 0)) / 60, int(entry.get("minute", 0)) % 60]
		if mine:
			line.theme_type_variation = "MineLabel"
		if _bubbles:
			line.theme_type_variation = "MyBubbleLabel" if mine else "BubbleLabel"
			line.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			line.size_flags_horizontal = Control.SIZE_SHRINK_END if mine else Control.SIZE_SHRINK_BEGIN
		_thread_lines.add_child(line)
	_fit_bubbles()
	if Messenger.is_typing(_contact):
		var typing := Label.new()
		typing.name = "Typing"
		typing.text = Loc.t("печатает…")
		typing.theme_type_variation = "DimLabel"
		_thread_lines.add_child(typing)
	_clear(_replies)
	var uid: String = Messenger.awaiting_reply(_contact)
	if uid.is_empty():
		# Ответить не на что — герой может написать первым (темы `chat_topics`).
		var topics: Array = Messenger.write_topics(_contact)
		for i: int in topics.size():
			var topic: Dictionary = topics[i] as Dictionary
			var write := Button.new()
			write.name = "Write_%d" % i
			write.text = DialogueText.with_names(str(topic.get("text", "")))
			write.pressed.connect(func() -> void:
				Messenger.write(_contact, str(topic.get("id", "")))
				_refresh())
			write.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_replies.add_child(write)
	if not uid.is_empty():
		var replies: Array = Messenger.available_replies(uid)
		for i: int in replies.size():
			var reply: Dictionary = replies[i] as Dictionary
			var button := Button.new()
			button.name = "Reply_%d" % i
			button.text = DialogueText.with_names(str(reply.get("text", "")))
			button.pressed.connect(func() -> void:
				Messenger.reply(uid, str(reply.get("id", "")))
				_refresh())
			# Длинный ответ переносится, а не раздвигает чат за край.
			button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_replies.add_child(button)
	# Новые сообщения — внизу: прокрутить к концу, когда список пересоберётся.
	_scroll_to_end.call_deferred()


## Пузырь — по ширине текста, но не шире доли окна: у подписи с переносом своей ширины нет.
func _fit_bubbles() -> void:
	if not _bubbles:
		return
	var limit: float = maxf(_thread_scroll.size.x * BUBBLE_SHARE, 120.0)
	for child: Node in _thread_lines.get_children():
		var line: Label = child as Label
		if line.name == "Typing":
			continue
		var wanted: float = line.get_theme_font("font").get_multiline_string_size(line.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			line.get_theme_font_size("font_size")).x + BUBBLE_PAD
		line.custom_minimum_size.x = minf(wanted, limit)


func _scroll_to_end() -> void:
	if is_inside_tree():
		_thread_scroll.scroll_vertical = int(_thread_scroll.get_v_scroll_bar().max_value)


## Начало последнего сообщения в чате — для списка чатов и уведомлений.
static func last_preview(contact: String) -> String:
	var items: Array = Messenger.thread(contact)
	if items.is_empty():
		return ""
	var entry: Dictionary = items[items.size() - 1] as Dictionary
	var text: String = Messenger.text_of(entry)
	if str(entry.get("kind", "")) == Messenger.OUT:
		text = Loc.t("Вы: ") + text
	return text if text.length() <= PREVIEW_CHARS else text.left(PREVIEW_CHARS - 1) + "…"


static func name_of(contact: String) -> String:
	return CharacterNames.display(contact)


func _clear(box: Node) -> void:
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()


# --- Для тестов --------------------------------------------------------------------------

func thread_text() -> String:
	var lines: PackedStringArray = []
	for child: Node in _thread_lines.get_children():
		lines.append((child as Label).text)
	return "\n".join(lines)


func reply_button(index: int) -> Button:
	return _replies.get_node_or_null("Reply_%d" % index) as Button


func write_button(index: int) -> Button:
	return _replies.get_node_or_null("Write_%d" % index) as Button


func is_showing_typing() -> bool:
	return _thread_lines.get_node_or_null("Typing") != null


func chat_button(contact: String) -> Button:
	return _chats.get_node_or_null("Chat_" + contact) as Button
