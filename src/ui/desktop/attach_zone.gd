class_name AttachZone
extends PanelContainer
## Вложения нового письма на ПК (docs/tech/desktop-layout.md, «Вложения в письме»): поле, куда бросают файл
## из «Файлов» или со стола, и строки прикреплённого. Клик по полю просит открыть «Файлы», правая кнопка —
## «Вставить» файл, скопированный в «Файлах». Прикрепляются только файлы своего ПК.

signal files_requested
signal file_added(path: String)
signal file_removed(path: String)

const ROW_HEIGHT: float = 30.0
const ROWS_SHOWN: int = 3

## Файл держат над полем — оно подсвечено.
var is_hot: bool = false
var _hint: Label
var _rows: VBoxContainer
var _scroll: ScrollContainer


func _init() -> void:
	name = "AttachZone"
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	custom_minimum_size.y = 56.0
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(column)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 0)
	_scroll.add_child(_rows)
	_hint = Label.new()
	_hint.name = "Hint"
	_hint.theme_type_variation = "DimLabel"
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_hint)
	show_files([])


func _ready() -> void:
	set_process(false)
	_paint()


func show_files(paths: PackedStringArray) -> void:
	for row: Node in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	for path: String in paths:
		_rows.add_child(_row(path))
	_scroll.visible = not paths.is_empty()
	_fit_rows.call_deferred()
	_say(Loc.t("Перетащите файл сюда"))


## Видно до трёх строк, дальше прокрутка. Высота строки зависит от шрифта темы, поэтому меряем готовые.
func _fit_rows() -> void:
	var count: int = _rows.get_child_count()
	if count > 0:
		_scroll.custom_minimum_size.y = ceilf(_rows.get_combined_minimum_size().y / count * mini(count, ROWS_SHOWN))


func _row(path: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = ROW_HEIGHT
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var title := Label.new()
	title.name = "FileName"
	title.text = FsPath.name_of(path)
	title.tooltip_text = path
	title.mouse_filter = Control.MOUSE_FILTER_PASS
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	var kb := Label.new()
	kb.theme_type_variation = "DimLabel"
	kb.text = Loc.t("%d КБ") % ceili(float(Filesystem.for_node(Network.HOME_ID).file_data(path).get("size_kb", 1)))
	row.add_child(kb)
	var remove := Button.new()
	remove.name = "Remove"
	remove.theme_type_variation = "FlatButton"
	remove.text = "×"
	remove.add_theme_font_size_override("font_size", GameTheme.scaled_font(1.4))
	remove.tooltip_text = Loc.t("Убрать")
	remove.pressed.connect(func() -> void: file_removed.emit(path))
	row.add_child(remove)
	return row


# --- Перетащить и вставить ------------------------------------------------------------

func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	if not (data is Dictionary and (data as Dictionary).has("remote_file")):
		return false
	var own: bool = _is_own_file(data as Dictionary)
	_set_hot(own)
	_say(Loc.t("Перетащите файл сюда") if own else Loc.t("Сначала скопируйте файл на свой ПК"))
	return own


func _drop_data(_at: Vector2, data: Variant) -> void:
	_set_hot(false)
	take(data as Dictionary)


## Файл брошен или вставлен. Чужой не берём и говорим почему.
func take(data: Dictionary) -> void:
	if _is_own_file(data):
		file_added.emit(str(data["remote_file"]))
	elif data.has("remote_file") and str(data.get("node", "")) != Network.HOME_ID:
		_say(Loc.t("Сначала скопируйте файл на свой ПК"))


func _is_own_file(data: Dictionary) -> bool:
	return str(data.get("node", "")) == Network.HOME_ID \
		and Filesystem.for_node(Network.HOME_ID).has_file(str(data.get("remote_file", "")))


func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null:
		return
	if click.button_index == MOUSE_BUTTON_LEFT and not click.pressed and Rect2(Vector2.ZERO, size).has_point(click.position):
		files_requested.emit()
	elif click.button_index == MOUSE_BUTTON_RIGHT and click.pressed:
		_popup_menu(click.position)


func _popup_menu(at: Vector2) -> void:
	var menu := PopupMenu.new()
	menu.add_item(Loc.t("Вставить"), 0)
	menu.set_item_disabled(0, FileBrowser.clipboard.is_empty())
	menu.id_pressed.connect(func(_id: int) -> void: take(FileBrowser.clipboard))
	menu.popup_hide.connect(menu.queue_free)
	add_child(menu)
	menu.position = Vector2i(get_screen_position() + at)
	menu.popup()


# --- Вид ------------------------------------------------------------------------------

## Подсветка живёт, пока файл держат над полем.
func _process(_delta: float) -> void:
	var under: Control = get_viewport().gui_get_hovered_control()
	if not get_viewport().gui_is_dragging() or under == null or not (under == self or is_ancestor_of(under)):
		_set_hot(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and _hint != null:
		_say(Loc.t("Перетащите файл сюда"))


func _set_hot(on: bool) -> void:
	set_process(on)
	if is_hot != on:
		is_hot = on
		_paint()


func _say(text: String) -> void:
	_hint.text = text


func _paint() -> void:
	var box := StyleBoxFlat.new()
	var button: StyleBoxFlat = get_theme_stylebox("normal", "AccentButton") as StyleBoxFlat
	var accent: Color = button.bg_color if button != null else get_theme_color("font_color", "HeaderLabel")
	var dim: Color = get_theme_color("font_color", "DimLabel")
	box.bg_color = Color(accent, 0.12 if is_hot else 0.0)
	box.border_color = accent if is_hot else Color(dim, 0.45)
	box.set_border_width_all(2 if is_hot else 1)
	box.set_content_margin_all(8)
	add_theme_stylebox_override("panel", box)
