class_name MailCompose
extends VBoxContainer
## Новое письмо со своего ПК (docs/story/side-quests/first-job.md, заказ 4): кому — только из
## адресной книги (выпадающий список, чтобы не отправить не туда), тема, текст, вложения —
## файлы со своего ПК: на ПК их бросают в поле (`AttachZone`), в телефоне, где окон нет, выбирают
## кнопкой «Прикрепить файлы» (мини-проводник). Правил здесь нет: «Отправить» — это `Mailbox.send`.

signal closed
## Клик по полю вложений: открыть рядом «Файлы».
signal files_requested

var _to: OptionButton
var _subject: LineEdit
var _zone: AttachZone
var _attach_row: HBoxContainer
var _attached: ItemList
var _picker: HomeFilePicker
var _files: PackedStringArray = []
## uid письма, на которое отвечаем; "" — новое письмо.
var _answers: String = ""
var _body: TextEdit
var _status: Label


func _init() -> void:
	name = "MailCompose"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_to = OptionButton.new()
	_to.name = "To"
	# Длинный адрес обрезается: по самому длинному список раздвигал бы письмо за край окна.
	_to.fit_to_longest_item = false
	_to.clip_text = true
	_to.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(_row(Loc.t("Кому:"), _to))
	_subject = LineEdit.new()
	_subject.name = "Subject"
	_subject.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_row(Loc.t("Тема:"), _subject))
	_zone = AttachZone.new()
	_zone.visible = false
	_zone.files_requested.connect(func() -> void: files_requested.emit())
	_zone.file_added.connect(attach_file)
	_zone.file_removed.connect(func(path: String) -> void:
		_attached.remove_item(_files.find(path))
		_files.remove_at(_files.find(path))
		_zone.show_files(_files))
	add_child(_zone)
	_attach_row = HBoxContainer.new()
	var attach_row: HBoxContainer = _attach_row
	add_child(attach_row)
	var attach := Button.new()
	attach.name = "Attach"
	attach.text = Loc.t("Прикрепить файлы")
	attach.pressed.connect(func() -> void: _show_picker(not _picker.visible))
	attach_row.add_child(attach)
	var remove := Button.new()
	remove.name = "Detach"
	remove.text = Loc.t("Убрать")
	remove.pressed.connect(_detach_selected)
	attach_row.add_child(remove)
	_attached = ItemList.new()
	_attached.name = "Attached"
	_attached.custom_minimum_size = Vector2(0, 48)
	_attached.select_mode = ItemList.SELECT_MULTI
	_attached.tooltip_text = Loc.t("Перетащите сюда файлы")
	# Список сам ловит мышь, поэтому брошенное на него передаём письму явно.
	_attached.set_drag_forwarding(Callable(), _can_drop_data, _drop_data)
	add_child(_attached)
	_picker = HomeFilePicker.new()
	_picker.visible = false
	_picker.files_chosen.connect(func(paths: PackedStringArray) -> void:
		for path: String in paths:
			attach_file(path)
		_show_picker(false))
	add_child(_picker)
	_body = TextEdit.new()
	_body.name = "Body"
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_body)
	var buttons := HBoxContainer.new()
	add_child(buttons)
	var send := Button.new()
	send.name = "Send"
	send.text = Loc.t("Отправить")
	send.theme_type_variation = "AccentButton"
	send.pressed.connect(_on_send)
	buttons.add_child(send)
	var cancel := Button.new()
	cancel.name = "Cancel"
	cancel.text = Loc.t("Отмена")
	cancel.pressed.connect(func() -> void: closed.emit())
	buttons.add_child(cancel)
	_status = Label.new()
	_status.name = "Status"
	_status.clip_text = true
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(_status)


## Заполнить списки заново: адреса и файлы могли появиться с прошлого раза.
func reset() -> void:
	_to.clear()
	for address: String in Mailbox.contacts():
		_to.add_item(address)
	_files.clear()
	_answers = ""
	_attached.clear()
	_zone.show_files(_files)
	_show_picker(false)
	_subject.text = ""
	_body.text = ""
	_status.text = "" if _to.item_count > 0 else Loc.t("Адресов пока нет")


## Письмо пишут на ПК: файлы бросают из окна «Файлы», свой список в письме не нужен.
func use_files_window() -> void:
	_zone.visible = true
	_attach_row.visible = false
	_attached.visible = false


## Проводник встаёт на место текста письма: вместе им в небольшом окне тесно.
func _show_picker(on: bool) -> void:
	_picker.visible = on
	_body.visible = not on


## Ответ на письмо: адресат и тема уже заполнены. Отправитель письма снова в адресной книге,
## даже если его оттуда убрали, — отвечаешь же на его письмо.
func prefill(to: String, subject: String, answers: String = "") -> void:
	Mailbox.learn_contact(to)
	reset()
	_answers = answers
	pick(to)
	_subject.text = subject


## Выбрать адресата по значению — для тестов и для «переслать» в будущем.
func pick(address: String) -> void:
	for i: int in _to.item_count:
		if _to.get_item_text(i) == address:
			_to.select(i)


## Прикрепить файл своего ПК (одинаковый дважды не прикрепляется).
func attach_file(path: String) -> void:
	if _files.has(path):
		return
	_files.append(path)
	_zone.show_files(_files)
	_attached.add_item(FsPath.name_of(path))
	_attached.set_item_tooltip(_attached.item_count - 1, path)


func attached() -> PackedStringArray:
	return _files


func picker() -> HomeFilePicker:
	return _picker


func _detach_selected() -> void:
	var picked: PackedInt32Array = _attached.get_selected_items()
	for i: int in range(picked.size() - 1, -1, -1):
		_files.remove_at(picked[i])
		_attached.remove_item(picked[i])


## Бросили мимо поля, но в письмо, — тоже вложение.
func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	if _zone.visible:
		return _zone._can_drop_data(_at, data)
	return data is Dictionary and (data as Dictionary).has(HomeFilePicker.DRAG_KEY)


func _drop_data(_at: Vector2, data: Variant) -> void:
	if _zone.visible:
		_zone._drop_data(_at, data)
		return
	for path: String in (data as Dictionary)[HomeFilePicker.DRAG_KEY] as PackedStringArray:
		attach_file(path)


func _on_send() -> void:
	if _to.selected < 0:
		_status.text = Loc.t("Выберите адресата")
		return
	if Mailbox.send(_to.get_item_text(_to.selected), _subject.text, _body.text, _files, _answers):
		_status.text = Loc.t("Отправлено")
		closed.emit()
	else:
		_status.text = Loc.t("Не отправлено")


func _row(caption: String, field: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = caption
	label.custom_minimum_size = Vector2(80, 0)
	row.add_child(label)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(field)
	return row
