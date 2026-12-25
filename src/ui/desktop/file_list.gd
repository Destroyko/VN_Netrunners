class_name FileList
extends ItemList
## Список файлов (выбор вложения, `HomeFilePicker`), из которого файл можно утащить мышью. Что тащится, решает
## окно (`drag_source(index) -> Variant`, null — тащить нечего). Что можно бросить в список
## и что с этим делать, тоже решает окно (`drop_accepts`, `drop_handler`).

var drag_source: Callable
var drop_accepts: Callable
var drop_handler: Callable


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return drop_accepts.is_valid() and bool(drop_accepts.call(data))


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if drop_handler.is_valid():
		drop_handler.call(data)


func _get_drag_data(at_position: Vector2) -> Variant:
	var index: int = get_item_at_position(at_position, true)
	if index < 0 or not drag_source.is_valid():
		return null
	var data: Variant = drag_source.call(index)
	if data == null:
		return null
	var preview := Label.new()
	preview.text = get_item_text(index)
	set_drag_preview(preview)
	return data
