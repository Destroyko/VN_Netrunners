class_name DialogueBlackScreen
extends ColorRect
## Чёрный экран диалога (узлы `fade`, docs/tech/dialogue-format.md, «Чёрный экран»): строки по центру,
## группами. Строки группы плавно появляются одна под другой, потом гаснут все вместе. Место под всю
## группу занято сразу, поэтому первая строка не прыгает, когда появляется вторая.

const FADE_SECONDS: float = 0.6
const LINE_SECONDS: float = 0.7
const LEAVE_SECONDS: float = 0.5
const TEXT_COLOR: Color = Color(0.85, 0.85, 0.85)

var font_size: int = 26
var _column: VBoxContainer
var _lines: PackedStringArray = []
var _index: int = -1
var _tween: Tween
## Экран темнеет или гаснет прежняя группа: клик ничего не листает.
var _busy: bool = false
var _appearing: bool = false


func _init() -> void:
	name = "BlackScreen"
	color = Color.BLACK
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_column = VBoxContainer.new()
	_column.name = "Lines"
	_column.anchor_left = 0.12
	_column.anchor_right = 0.88
	_column.anchor_bottom = 1.0
	_column.alignment = BoxContainer.ALIGNMENT_CENTER
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_column)


## Показать строку `index` группы `lines`. `cut` — экран чёрный сразу, без плавного гашения.
func show_line(lines: PackedStringArray, index: int, cut: bool) -> void:
	if visible and lines == _lines and index == _index:
		return
	var same_group: bool = visible and lines == _lines and not _busy
	_kill()
	_lines = lines
	_index = index
	if same_group:
		for i: int in index:
			_label(i).modulate.a = 1.0
		_appear()
		return
	if not visible:
		visible = true
		_clear_labels()
		modulate.a = 1.0 if cut else 0.0
		if cut:
			_start_group()
			return
	_busy = true
	_tween = create_tween()
	if modulate.a < 1.0:
		_tween.tween_property(self, "modulate:a", 1.0, FADE_SECONDS)
	else:
		_tween.tween_property(_column, "modulate:a", 0.0, LEAVE_SECONDS)
	_tween.tween_callback(_start_group)


## Клик: строка ещё проявляется — показать её целиком. true — клик израсходован, листать рано.
func skip() -> bool:
	if _busy:
		return true
	if not _appearing:
		return false
	_kill()
	_label(_index).modulate.a = 1.0
	return true


func is_settled() -> bool:
	return not _busy and not _appearing


func text() -> String:
	return _lines[_index] if visible and _index >= 0 else ""


## Погасить только текст — перед проявлением кадра (этим управляет окно диалога).
func leave_text(tween: Tween) -> void:
	_kill()
	tween.tween_property(_column, "modulate:a", 0.0, LEAVE_SECONDS)
	tween.parallel().tween_property(self, "modulate:a", 1.0, LEAVE_SECONDS)


## Просто чёрный экран без текста, пока прозрачный.
func open_empty() -> void:
	_kill()
	_clear()
	modulate.a = 0.0
	visible = true


func close() -> void:
	_kill()
	_clear()
	visible = false
	modulate.a = 1.0


func _start_group() -> void:
	_busy = false
	_clear_labels()
	_column.modulate.a = 1.0
	_column.add_theme_constant_override("separation", int(font_size * 0.9))
	for i: int in _lines.size():
		var label := Label.new()
		# Неразрывный дефис: «почему-то» не рвётся на две строки.
		label.text = _lines[i].replace("-", "\u2011")
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", font_size)
		label.add_theme_color_override("font_color", TEXT_COLOR)
		label.modulate.a = 1.0 if i < _index else 0.0
		_column.add_child(label)
	_appear()


func _appear() -> void:
	_appearing = true
	_tween = create_tween()
	_tween.tween_property(_label(_index), "modulate:a", 1.0, LINE_SECONDS)
	_tween.tween_callback(func() -> void: _appearing = false)


func _label(i: int) -> Label:
	return _column.get_child(i) as Label


func _kill() -> void:
	if _tween != null:
		_tween.kill()
		_tween = null
	_busy = false
	_appearing = false


func _clear() -> void:
	_clear_labels()
	_lines = []
	_index = -1


func _clear_labels() -> void:
	for child: Node in _column.get_children():
		_column.remove_child(child)
		child.queue_free()
