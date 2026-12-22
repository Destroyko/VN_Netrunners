class_name DialogueFreezeFrame
extends TextureRect
## Стоп-кадр под затемнением (docs/tech/dialogue-format.md, «Чёрный экран»). Последствия узла — время,
## флаги, переезд — применяются сразу, и сцена за окном меняется в тот же миг. Пока экран темнеет, поверх
## неё лежит последний нарисованный кадр: новое видно, только когда темнота прошла полностью.


func _init() -> void:
	name = "FreezeFrame"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## Последний нарисованный кадр: в нём ещё нет перемен, сделанных после него.
func hold() -> void:
	if visible:
		return
	texture = _last_frame()
	visible = texture != null


func release() -> void:
	visible = false
	texture = null


func _last_frame() -> Texture2D:
	# Без экрана (тесты) кадра нет — заглушка, чтобы порядок показа проверялся и там.
	if DisplayServer.get_name() == "headless":
		return PlaceholderTexture2D.new()
	var image: Image = get_viewport().get_texture().get_image()
	return ImageTexture.create_from_image(image) if image != null and not image.is_empty() else null
