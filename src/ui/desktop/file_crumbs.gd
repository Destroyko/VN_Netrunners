class_name FileCrumbs
extends PanelContainer
## Хлебные крошки проводника: путь по частям, щелчок по части открывает эту папку. Только навигация
## окна: каталог консоли не меняется, как и при двойном клике по папке.

signal chosen(path: String)

var _scroll: ScrollContainer
var _row: HBoxContainer


func _init() -> void:
	name = "Crumbs"
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 0)
	_scroll.add_child(_row)
	# Длинный путь не помещается — виден его конец: текущая папка важнее корня.
	_scroll.get_h_scroll_bar().changed.connect(func() -> void:
		_scroll.scroll_horizontal = int(_scroll.get_h_scroll_bar().max_value))


func _notification(what: int) -> void:
	# Рамка поля ввода текущей темы: путь выглядит строкой адреса.
	if what == NOTIFICATION_THEME_CHANGED:
		var field: StyleBox = get_theme_stylebox("normal", "LineEdit").duplicate() as StyleBox
		field.content_margin_top = 2
		field.content_margin_bottom = 2
		field.content_margin_left = 2
		if not has_theme_stylebox_override("panel"):
			add_theme_stylebox_override("panel", field)


func show_path(path: String) -> void:
	for child: Node in _row.get_children():
		_row.remove_child(child)
		child.queue_free()
	var steps: Array[String] = steps_of(path)
	for index: int in steps.size():
		var step: String = steps[index]
		var last: bool = index == steps.size() - 1
		var part := Button.new()
		part.text = FsPath.name_of(step)
		part.theme_type_variation = "FlatButton"
		part.focus_mode = Control.FOCUS_NONE
		part.tooltip_text = step
		part.add_theme_font_override("font", GameTheme.font("heading" if last else "mono"))
		part.pressed.connect(func() -> void: chosen.emit(step))
		_row.add_child(part)
		if index > 0 and not last:
			var mark := Label.new()
			mark.text = "›"
			mark.theme_type_variation = "DimLabel"
			_row.add_child(mark)


## Кнопка части пути по номеру (0 — корень).
func part_button(index: int) -> Button:
	return _row.find_children("*", "Button", false, false)[index] as Button


## Папки от корня до `path`: /home/mail → ["/", "/home", "/home/mail"].
static func steps_of(path: String) -> Array[String]:
	var result: Array[String] = [FsPath.ROOT]
	var current: String = FsPath.ROOT
	for part: String in FsPath.normalize(path).split("/", false):
		current = current.path_join(part)
		result.append(current)
	return result
