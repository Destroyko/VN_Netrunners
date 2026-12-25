class_name FileToolbar
extends HBoxContainer
## Верхняя строка «Файлов»: дерево папок (показать или скрыть), «Назад», «Вперёд», «Вверх», путь и поиск.
## Сама ничего не открывает: что нажали, решает окно.

signal tree_toggled
signal back_pressed
signal forward_pressed
signal up_pressed
signal path_chosen(path: String)
signal search_changed(text: String)

const SEARCH_WIDTH: float = 84.0

var crumbs: FileCrumbs
var search: LineEdit

var _tree: Button
var _back: Button
var _forward: Button
var _up: Button


func _init() -> void:
	name = "Toolbar"
	_tree = _button("Folders", "", Loc.t("Дерево папок"), tree_toggled)
	_tree.expand_icon = true
	_back = _button("Back", "←", Loc.t("Назад"), back_pressed)
	_forward = _button("Forward", "→", Loc.t("Вперёд"), forward_pressed)
	_up = _button("Up", "↑", Loc.t("Вверх"), up_pressed)
	crumbs = FileCrumbs.new()
	crumbs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	crumbs.size_flags_stretch_ratio = 2.2
	crumbs.chosen.connect(func(path: String) -> void: path_chosen.emit(path))
	add_child(crumbs)
	search = LineEdit.new()
	search.name = "Search"
	search.placeholder_text = Loc.t("Поиск")
	search.tooltip_text = Loc.t("Поиск по имени в этой папке и во вложенных")
	search.clear_button_enabled = true
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search.text_changed.connect(func(text: String) -> void: search_changed.emit(text))
	add_child(search)
	set_look(GameTheme.glyph("menu"), 1.0)


func set_look(tree_icon: Texture2D, scale_factor: float) -> void:
	_tree.icon = tree_icon
	for button: Button in [_tree, _back, _forward, _up]:
		button.custom_minimum_size = (Vector2(28, 28) * scale_factor).round()
	search.custom_minimum_size.x = roundf(SEARCH_WIDTH * scale_factor)
	add_theme_constant_override("separation", roundi(4 * scale_factor))


func show_place(path: String, can_back: bool, can_forward: bool) -> void:
	crumbs.show_path(path)
	_back.disabled = not can_back
	_forward.disabled = not can_forward
	_up.disabled = path == FsPath.ROOT


func query() -> String:
	return search.text.strip_edges()


## Перешли в другую папку — поиск закончен.
func clear_search() -> void:
	search.text = ""


func _button(node_name: String, text: String, hint: String, pressed_signal: Signal) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.tooltip_text = hint
	button.theme_type_variation = "FlatButton"
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func() -> void: pressed_signal.emit())
	add_child(button)
	return button
