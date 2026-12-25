extends Control
## Экран «Загрузить»: сохранения списком, новые сверху. Из главного меню и поверх паузы, как настройки
## (`in_game`, `closed`). Автосохранение — утро дня, их последних три (`SaveSystem`); ручное одно, ещё одно — при выходе в меню.

signal closed

## Открыт поверх паузы: города позади нет, «Назад» возвращает в паузу.
var in_game: bool = false

@onready var _rows: VBoxContainer = $Rows


func _ready() -> void:
	var back: Button = $Rows/Back
	var first: Button = null
	for save: Dictionary in SaveSystem.list():
		var button := Button.new()
		button.name = "Save_" + str(save["slot"])
		button.text = caption(save)
		button.pressed.connect(_on_save.bind(str(save["slot"]), button))
		_rows.add_child(button)
		_rows.move_child(button, $Rows/Spacer.get_index())
		if first == null:
			first = button
	back.pressed.connect(_on_back)
	MenuPanel.attach(self, _rows, not in_game)
	(first if first != null else back).grab_focus()


static func caption(save: Dictionary) -> String:
	var meta: Dictionary = save["meta"] as Dictionary
	var minute: int = int(meta.get("minute", 0))
	var when: String = Loc.t("День %d, %02d:%02d") % [int(meta.get("day", 1)), floori(minute / 60.0), minute % 60]
	if str(save["slot"]) == SaveSystem.SLOT_EXIT:
		return Loc.t("При выходе: %s") % when
	return when if SaveSystem.is_auto(str(save["slot"])) else Loc.t("Своё сохранение: %s") % when


func _on_save(slot: String, button: Button) -> void:
	var error: String = LoadGame.from_slot(get_tree(), slot)
	if not error.is_empty():
		button.text = error
		button.disabled = true


func _on_back() -> void:
	if in_game:
		closed.emit()
	else:
		get_tree().change_scene_to_file(Screens.MAIN_MENU)
