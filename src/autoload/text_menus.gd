extends Node
## Меню правой кнопки у полей ввода: «Вырезать», «Копировать», «Вставить»… на языке игры.
##
## Движок даёт это меню каждому полю сам, по-английски и со служебными пунктами (направление письма,
## управляющие символы). Автозагрузка, чтобы новые поля получали его без правок в их окнах.
## Правил игры здесь нет, это инфраструктура, как `WindowGuard`.

const CAPTIONS: Dictionary = {
	LineEdit.MENU_CUT: "Вырезать", LineEdit.MENU_COPY: "Копировать", LineEdit.MENU_PASTE: "Вставить",
	LineEdit.MENU_CLEAR: "Очистить", LineEdit.MENU_SELECT_ALL: "Выделить всё",
	LineEdit.MENU_UNDO: "Отменить", LineEdit.MENU_REDO: "Повторить",
}


func _ready() -> void:
	get_tree().node_added.connect(_attach)


func _attach(node: Node) -> void:
	if not (node is LineEdit or node is TextEdit):
		return
	var field: Control = node as Control
	var before_open: Callable = _on_input.bind(field)
	if not field.gui_input.is_connected(before_open):
		field.gui_input.connect(before_open)


## Сигнал приходит раньше, чем поле откроет меню: до первого вызова меню нет вообще.
func _on_input(event: InputEvent, field: Control) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if (click != null and click.pressed and click.button_index == MOUSE_BUTTON_RIGHT) or event.is_action_pressed("ui_menu"):
		tidy(field)


func tidy(field: Control) -> void:
	var menu: PopupMenu = (field as LineEdit).get_menu() if field is LineEdit else (field as TextEdit).get_menu()
	for index: int in range(menu.item_count - 1, -1, -1):
		var id: int = menu.get_item_id(index)
		if menu.is_item_separator(index):
			continue
		if CAPTIONS.has(id):
			menu.set_item_text(index, Loc.t(str(CAPTIONS[id])))
		else:
			menu.remove_item(index)
	while menu.item_count > 0 and menu.is_item_separator(menu.item_count - 1):
		menu.remove_item(menu.item_count - 1)
