class_name FolderTree
extends Tree
## Левая часть «Файлов»: дерево папок узла. Стрелка сворачивает ветку, щелчок открывает папку справа.
## Какие ветки раскрыты, помнит окно, пока открыто. Папка без прав видна блёклой и не открывается.

signal chosen(path: String)

var ui_scale: float = 1.0

var _icon: Texture2D
## Папки сверху вниз: путь и закрыта ли. По ним видно, надо ли строить дерево заново.
var _folders: Array[Dictionary] = []
var _items: Dictionary = {}
var _expanded: Dictionary = {FsPath.ROOT: true}
var _current: String = ""
## Дерево меняет само окно, а не игрок: сигналы движка в это время не слушаем.
var _filling: bool = false


func _init() -> void:
	name = "FolderTree"
	theme_type_variation = "FolderTree"
	set_column_clip_content(0, true)
	item_selected.connect(_on_selected)
	item_collapsed.connect(_on_collapsed)


func set_look(icon: Texture2D, scale_factor: float) -> void:
	_icon = icon
	ui_scale = scale_factor
	_folders = []


## Папки `files` с открытой `current`. Ветку к ней раскрываем, только когда перешли в другую папку:
## иначе свёрнутое игроком раскрывалось бы после каждой команды.
func show_folders(files: Filesystem, is_admin: bool, current: String) -> void:
	var folders: Array[Dictionary] = [{"path": FsPath.ROOT, "locked": false}]
	_collect(files, FsPath.ROOT, is_admin, folders)
	var moved: bool = current != _current
	_current = current
	if moved:
		for step: String in FileCrumbs.steps_of(FsPath.parent(current)):
			_expanded[step] = true
	_filling = true
	if folders != _folders:
		_folders = folders
		_build()
	for path: String in _items:
		(_items[path] as TreeItem).collapsed = not _expanded.has(path)
	if _items.has(current):
		var item: TreeItem = _items[current] as TreeItem
		if not item.is_selected(0):
			item.select(0)
		if moved:
			scroll_to_item(item)
	else:
		deselect_all()
	_filling = false


func has_folder(path: String) -> bool:
	return _items.has(path)


func is_folded(path: String) -> bool:
	return (_items[path] as TreeItem).collapsed


func item_of(path: String) -> TreeItem:
	return _items.get(path) as TreeItem


func _collect(files: Filesystem, path: String, is_admin: bool, into: Array[Dictionary]) -> void:
	for row: Dictionary in files.list(path, is_admin):
		if not bool(row["is_dir"]):
			continue
		into.append({"path": str(row["path"]), "locked": bool(row["locked"])})
		if not bool(row["locked"]):
			_collect(files, str(row["path"]), is_admin, into)


func _build() -> void:
	clear()
	_items.clear()
	for folder: Dictionary in _folders:
		var path: String = str(folder["path"])
		var is_root: bool = path == FsPath.ROOT
		var item: TreeItem = create_item(null if is_root else _items[FsPath.parent(path)] as TreeItem)
		item.set_text(0, Loc.t("Компьютер") if is_root else FsPath.name_of(path))
		item.set_tooltip_text(0, path)
		item.set_metadata(0, path)
		if _icon != null:
			item.set_icon(0, _icon)
			item.set_icon_max_width(0, roundi(16 * ui_scale))
		if bool(folder["locked"]):
			item.set_selectable(0, false)
			item.set_custom_color(0, get_theme_color("font_color", "DimLabel"))
			item.set_icon_modulate(0, Color(1, 1, 1, 0.5))
			item.set_tooltip_text(0, Loc.t("Нет доступа"))
		_items[path] = item


## Переход — после обработки щелчка: внутри неё `Tree` не даёт себя перестроить.
func _on_selected() -> void:
	if not _filling:
		_emit_chosen.call_deferred(str(get_selected().get_metadata(0)))


func _emit_chosen(path: String) -> void:
	chosen.emit(path)


func _on_collapsed(item: TreeItem) -> void:
	if _filling:
		return
	var path: String = str(item.get_metadata(0))
	if item.collapsed:
		_expanded.erase(path)
	else:
		_expanded[path] = true
