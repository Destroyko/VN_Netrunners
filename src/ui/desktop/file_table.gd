class_name FileTable
extends Tree
## Правая часть «Файлов»: содержимое папки таблицей — значок и имя, тип, размер. При поиске вместо
## типа — папка, где лежит найденное. Строки — записи `Filesystem.list`, счёт с нуля сверху вниз.
## Узкой таблице хватает места только на имена.
##
## Что тащится мышью и что можно бросить, решает окно (`drag_source`, `drop_accepts`, `drop_handler`).

const NAME: int = 0
const KIND: int = 1
const SIZE: int = 2
## Уже этого (без масштаба окна) остаётся один столбец — имя.
const NARROW: float = 330.0
const KIND_WIDTH: float = 128.0
const SIZE_WIDTH: float = 82.0

var drag_source: Callable
var drop_accepts: Callable
var drop_handler: Callable
## Масштаб окна: на чужом ПК всё мельче.
var ui_scale: float = 1.0

var _rows: Array[Dictionary] = []
var _searching: bool = false
var _empty: Label
## Значки по «папка ли это»; пусто — тема показывает список без значков.
var _icons: Dictionary = {}


func _init() -> void:
	name = "FileTable"
	theme_type_variation = "FileTable"
	hide_root = true
	hide_folding = true
	select_mode = Tree.SELECT_ROW
	allow_rmb_select = true
	column_titles_visible = true
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_empty = Label.new()
	_empty.name = "Empty"
	_empty.theme_type_variation = "DimLabel"
	_empty.set_anchors_preset(Control.PRESET_FULL_RECT)
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_empty)
	resized.connect(_on_resized)


func set_look(icons: Dictionary, scale_factor: float) -> void:
	_icons = icons
	ui_scale = scale_factor
	_fill()


## Показать строки. Ничего не поменялось — не трогаем: остаются выделение и прокрутка.
func show_rows(rows: Array[Dictionary], searching: bool) -> void:
	if rows == _rows and searching == _searching and get_root() != null:
		return
	var selected: String = str(entry(selected_index()).get("path", ""))
	_rows = rows
	_searching = searching
	_fill()
	select_path(selected)


func entry(index: int) -> Dictionary:
	return _rows[index] if index >= 0 and index < _rows.size() else {}


func row_count() -> int:
	return _rows.size()


## Номер выделенной строки, -1 — ничего не выделено.
func selected_index() -> int:
	return index_of(get_selected())


func index_of(item: TreeItem) -> int:
	return item.get_index() if item != null and item != get_root() else -1


func select_path(path: String) -> void:
	for index: int in _rows.size():
		if str(_rows[index]["path"]) == path:
			var item: TreeItem = get_root().get_child(index)
			item.select(NAME)
			scroll_to_item(item)


## Подпись пустой таблицы: «Папка пуста» или «Ничего не найдено».
func empty_text() -> String:
	return _empty.text if _empty.visible else ""


static func kind_of(row: Dictionary) -> String:
	if bool(row.get("locked", false)):
		return Loc.t("Нет доступа")
	if bool(row["is_dir"]):
		return Loc.t("Папка")
	var extension: String = str(row["name"]).get_extension()
	if extension == "lnk":
		return Loc.t("Ярлык")
	if bool(row.get("system", false)):
		return Loc.t("Системный файл")
	return Loc.t("Файл") if extension.is_empty() else Loc.t("Файл %s") % extension.to_upper()


func _fill() -> void:
	clear()
	columns = 1 if _is_narrow() else 3
	_set_title(NAME, Loc.t("Имя"))
	set_column_expand(NAME, true)
	if columns > 1:
		_set_title(KIND, Loc.t("Папка") if _searching else Loc.t("Тип"))
		_set_title(SIZE, Loc.t("Размер"))
		for column: int in [KIND, SIZE]:
			set_column_expand(column, false)
			set_column_custom_minimum_width(column, roundi((KIND_WIDTH if column == KIND else SIZE_WIDTH) * ui_scale))
			set_column_clip_content(column, true)
	set_column_clip_content(NAME, true)
	var root: TreeItem = create_item()
	for row: Dictionary in _rows:
		_add(root, row)
	_empty.text = Loc.t("Ничего не найдено") if _searching else Loc.t("Папка пуста")
	_empty.visible = _rows.is_empty()


func _set_title(column: int, text: String) -> void:
	set_column_title(column, text)
	set_column_title_alignment(column, HORIZONTAL_ALIGNMENT_LEFT)


func _add(root: TreeItem, row: Dictionary) -> void:
	var item: TreeItem = create_item(root)
	var is_dir: bool = bool(row["is_dir"])
	item.set_text(NAME, str(row["name"]))
	item.set_tooltip_text(NAME, str(row["path"]))
	if not _icons.is_empty():
		item.set_icon(NAME, _icons[is_dir] as Texture2D)
		item.set_icon_max_width(NAME, roundi(18 * ui_scale))
	var dim: Color = get_theme_color("font_color", "DimLabel")
	if columns > 1:
		item.set_text(KIND, FsPath.parent(str(row["path"])) if _searching else kind_of(row))
		item.set_custom_color(KIND, dim)
		item.set_tooltip_text(KIND, item.get_text(KIND))
		item.set_text(SIZE, "" if is_dir or bool(row.get("locked", false)) else Loc.t("%d КБ") % int(row.get("size_kb", 0)))
		item.set_custom_color(SIZE, dim)
	if bool(row.get("locked", false)):
		item.set_custom_color(NAME, dim)
		item.set_icon_modulate(NAME, Color(1, 1, 1, 0.5))
		item.set_tooltip_text(NAME, kind_of(row))


func _is_narrow() -> bool:
	return size.x < NARROW * ui_scale


func _on_resized() -> void:
	if (columns == 1) != _is_narrow():
		var selected: String = str(entry(selected_index()).get("path", ""))
		_fill()
		select_path(selected)


# --- Мышь ---------------------------------------------------------------------------

func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return drop_accepts.is_valid() and bool(drop_accepts.call(data))


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if drop_handler.is_valid():
		drop_handler.call(data)


func _get_drag_data(at_position: Vector2) -> Variant:
	var index: int = index_of(get_item_at_position(at_position))
	if index < 0 or not drag_source.is_valid():
		return null
	var data: Variant = drag_source.call(index)
	if data == null:
		return null
	var preview := Label.new()
	preview.text = str(entry(index)["name"])
	set_drag_preview(preview)
	return data
