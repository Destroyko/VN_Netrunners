class_name ItemMenu
extends CursorMenu
## Меню вещи в инвентаре: действия строками, вопрос «выбросить?» и поле нового имени — на той же плашке
## (docs/gameplay/inventory.md). Какие действия есть, решает `InventoryOverlay`.

signal closed

var _at: Vector2
var _unit: float = 1.0


func _init() -> void:
	super()
	name = "ItemMenu"
	# Клик мимо меню закрывает его и идёт дальше: по другой вещи — сразу её меню.
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## `actions` — строки: {id, text, icon, run, off} (`off` — почему нельзя, "" — можно).
func open_at(at: Vector2, unit: float, actions: Array[Dictionary]) -> void:
	_at = at
	_unit = unit
	_begin(unit)
	for action: Dictionary in actions:
		var button: Button = _row(str(action["id"]), str(action.get("icon", "")), str(action["text"]), "", unit)
		var off: String = str(action.get("off", ""))
		if off.is_empty():
			button.pressed.connect(action["run"] as Callable)
		else:
			button.disabled = true
			button.modulate.a = SystemBlockMenu.STUB_ALPHA
			button.tooltip_text = off
	_place(at)


## Переспросить: «Да» или закрыть меню.
func ask(question: String, on_yes: Callable) -> void:
	_begin(_unit)
	var label := Label.new()
	label.name = "Ask"
	label.text = question
	label.theme_type_variation = "DangerLabel"
	label.add_theme_font_size_override("font_size", roundi(InventoryOverlay.TEXT_SIZE * _unit))
	_rows.add_child(label)
	_buttons([["Yes", Loc.t("Да"), "danger", on_yes], ["No", Loc.t("Нет"), "", close]])
	_place(_at)


func ask_name(text: String, placeholder: String, on_done: Callable) -> void:
	_begin(_unit)
	var edit := LineEdit.new()
	edit.name = "NewName"
	edit.text = text
	edit.placeholder_text = placeholder
	edit.custom_minimum_size.x = roundf(WIDTH * _unit)
	edit.add_theme_font_size_override("font_size", roundi(InventoryOverlay.TEXT_SIZE * _unit))
	edit.text_submitted.connect(on_done)
	_rows.add_child(edit)
	# Кнопка для мыши; Enter в поле делает то же.
	_buttons([["RenameOk", Loc.t("Сохранить"), "accent", func() -> void: on_done.call(edit.text)],
		["RenameCancel", Loc.t("Отмена"), "", close]])
	_place(_at)
	# С проверкой: к следующему кадру меню могло закрыться.
	(func() -> void:
		if is_instance_valid(edit) and edit.is_visible_in_tree():
			edit.grab_focus()
			edit.select_all()).call_deferred()


func name_field() -> LineEdit:
	return _rows.find_child("NewName", true, false) as LineEdit


func close() -> void:
	if not visible:
		return
	super()
	closed.emit()


func _input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.pressed and is_visible_in_tree() \
			and not _box.get_global_rect().has_point((make_input_local(event) as InputEventMouseButton).position):
		close()


func _buttons(entries: Array) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", roundi(6 * _unit))
	_rows.add_child(line)
	for entry: Array in entries:
		var button := Button.new()
		button.name = str(entry[0])
		button.text = str(entry[1])
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_size_override("font_size", roundi(InventoryOverlay.TEXT_SIZE * _unit))
		DialogueSkin.style_action(button, str(entry[2]), _unit)
		button.pressed.connect(entry[3] as Callable)
		line.add_child(button)
