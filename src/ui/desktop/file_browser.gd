class_name FileBrowser
extends VBoxContainer
## Программа «Файлы»: одна и та же на своём ПК (`HomeFiles`) и на чужом, внутри удалённого сеанса
## (docs/tech/desktop-layout.md, «Файлы и рабочий стол»). Разница только в том, куда идут команды.
## Вверху — «Назад», «Вперёд», «Вверх», путь и поиск (`FileToolbar`), слева — дерево папок (`FolderTree`),
## справа — содержимое папки (`FileTable`). В узком окне дерево скрыто, его открывает кнопка слева вверху.
## Папка справа — двойной клик. Правая кнопка — меню: Открыть, Копировать,
## Вырезать, Вставить, Переименовать, Удалить. Файл можно утащить мышью на свой рабочий стол.
## Своего каталога у консоли он не меняет.
##
## Свой файл — на чужой ПК (12.12.2026): бросить значок своего файла в «Файлы» трансляции или
## «Копировать» у себя и «Вставить» здесь — это команда `put` в текущую папку узла.
##
## Действия мышью — это те же команды консоли (`run_command("rm ...")`): права, фаервол, трейс и
## анализ действий работают одинаково, консоль показывает, что произошло, а последняя строка
## ответа видна внизу окна (например, «недостаточно прав»).

## Файл открыт двойным кликом или «Открыть»: сеанс показывает его в окне просмотра.
signal file_opened(path: String)

const MENU_OPEN: int = 0
const MENU_COPY: int = 1
const MENU_CUT: int = 2
const MENU_PASTE: int = 3
const MENU_RENAME: int = 4
const MENU_DELETE: int = 5
## Уже этого (без масштаба окна) дерево само не показывается: списку не хватило бы места.
const TREE_FITS: float = 480.0
## Наименьшая ширина дерева в широком и в узком окне; шире его делают, потянув за границу.
const TREE_WIDTH: float = 168.0
const TREE_NARROW: float = 140.0
const PAD: float = 6.0

## Буфер обмена «Файлов»: {"remote_file": путь, "node": узел, "cut": вырезан ли}. Общий на всю
## сессию игры, как буфер в RDP: скопировал в трансляции — вставил у себя на столе.
static var clipboard: Dictionary = {}

var terminal: Terminal
var node_id: String = ""
var path: String = FsPath.ROOT
## Выполнить строку как команду консоли и вернуть итог. Не задано — окно только показывает.
var run_command: Callable
## Открыть файл — ещё и `cat` в консоли (трансляция: чтение чужого файла — та же команда).
## «Файлы» своего ПК открывают файл в «Блокноте» командой `edit` и `cat` не нужен.
var cat_on_open: bool = true
## Выполнить команду, на которую игрок уже согласился в окошке «Удаление файла».
var run_sure: Callable
## Скачать файл чужого ПК в свою папку: `func(data: Dictionary, folder: String) -> String`. Есть у своих «Файлов».
var fetch: Callable

var _toolbar: FileToolbar
var _split: HSplitContainer
var _folders: FolderTree
var _table: FileTable
var _status: Label
var _margins: Array[MarginContainer] = []
var _ui_scale: float = 1.0
## Скрыл ли игрок дерево в широком окне и открыл ли в узком: ответы разные, помним оба.
var _hidden_when_wide: bool = false
var _shown_when_narrow: bool = false
## Папки, где игрок был, — для «Назад» и «Вперёд»; `_step` — где он сейчас.
var _history: PackedStringArray = []
var _step: int = -1
var _menu: PopupMenu
var _menu_index: int = -1


func setup(shared_terminal: Terminal, node: String) -> void:
	terminal = shared_terminal
	node_id = node
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_toolbar = FileToolbar.new()
	_toolbar.tree_toggled.connect(toggle_tree)
	_toolbar.back_pressed.connect(go.bind(-1))
	_toolbar.forward_pressed.connect(go.bind(1))
	_toolbar.up_pressed.connect(func() -> void: open_folder(FsPath.parent(path)))
	_toolbar.path_chosen.connect(open_folder)
	_toolbar.search_changed.connect(func(_text: String) -> void: refresh())
	add_child(_padded(_toolbar))
	_split = HSplitContainer.new()
	_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_split.dragger_visibility = SplitContainer.DRAGGER_HIDDEN_COLLAPSED
	add_child(_split)
	_folders = FolderTree.new()
	_folders.chosen.connect(open_folder)
	_split.add_child(_folders)
	_table = FileTable.new()
	# Отложенно: пока `Tree` обрабатывает щелчок, строки в нём менять нельзя.
	_table.item_activated.connect(func() -> void: open_item(_table.selected_index()), CONNECT_DEFERRED)
	_table.item_mouse_selected.connect(func(at: Vector2, button: int) -> void:
		_on_item_clicked(_table.selected_index(), at, button), CONNECT_DEFERRED)
	_table.empty_clicked.connect(_on_empty_clicked, CONNECT_DEFERRED)
	_table.drag_source = drag_data
	_table.drop_accepts = can_receive
	_table.drop_handler = receive
	_split.add_child(_table)
	_status = Label.new()
	_status.theme_type_variation = "WarnLabel"
	_status.clip_text = true
	var bar := PanelContainer.new()
	bar.theme_type_variation = "FileStatus"
	bar.add_child(_padded(_status))
	add_child(bar)
	_apply_scale()
	resized.connect(_update_tree)

	_menu = PopupMenu.new()
	_menu.add_item(Loc.t("Открыть"), MENU_OPEN)
	_menu.add_separator()
	_menu.add_item(Loc.t("Копировать"), MENU_COPY)
	_menu.add_item(Loc.t("Вырезать"), MENU_CUT)
	_menu.add_item(Loc.t("Вставить"), MENU_PASTE)
	_menu.add_separator()
	_menu.add_item(Loc.t("Переименовать"), MENU_RENAME)
	_menu.add_item(Loc.t("Удалить"), MENU_DELETE)
	_menu.id_pressed.connect(func(id: int) -> void: act(_menu_index, id))
	add_child(_menu)

	refresh()


func _ready() -> void:
	# Тема и масштаб окна известны только в дереве: у файлов и папок появляются значки.
	var window: DesktopWindow = DesktopWindow.host_of(self)
	if window == null:
		return
	_ui_scale = window.ui_scale
	_apply_scale()
	_toolbar.set_look(GameTheme.glyph("menu", window.theme_id), _ui_scale)
	var icons: Dictionary = {}
	if GameTheme.has_role("chrome", window.theme_id):
		icons = {true: GameTheme.glyph("files", window.theme_id), false: GameTheme.glyph("file", window.theme_id)}
	_folders.set_look(icons.get(true) as Texture2D, _ui_scale)
	_table.set_look(icons, _ui_scale)
	refresh()
	_update_tree()


func _padded(content: Control) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.add_child(content)
	_margins.append(margin)
	return margin


func _apply_scale() -> void:
	add_theme_constant_override("separation", 0)
	for margin: MarginContainer in _margins:
		for side: String in ["left", "right", "top", "bottom"]:
			margin.add_theme_constant_override("margin_" + side, roundi(PAD * _ui_scale))
	_split.add_theme_constant_override("minimum_grab_thickness", 8)


## Показать или скрыть дерево кнопкой.
func toggle_tree() -> void:
	if _is_wide():
		_hidden_when_wide = not _hidden_when_wide
	else:
		_shown_when_narrow = not _shown_when_narrow
	_update_tree()


func is_tree_shown() -> bool:
	return _folders.visible


func _is_wide() -> bool:
	return size.x >= TREE_FITS * _ui_scale


func _update_tree() -> void:
	_folders.visible = not _hidden_when_wide if _is_wide() else _shown_when_narrow
	_folders.custom_minimum_size.x = roundf((TREE_WIDTH if _is_wide() else TREE_NARROW) * _ui_scale)


## Открыть папку: клик в дереве, часть пути, «Вверх», двойной клик. Поиск при этом заканчивается.
func open_folder(target: String) -> void:
	path = target
	_toolbar.clear_search()
	refresh()
	EventBus.folder_opened.emit(node_id, path)


## «Назад» (-1) и «Вперёд» (1) по папкам, где игрок уже был.
func go(delta: int) -> void:
	if _step + delta < 0 or _step + delta >= _history.size():
		return
	_step += delta
	open_folder(_history[_step])


## Искать по имени в текущей папке и вложенных; пустая строка — снова содержимое папки.
func search(text: String) -> void:
	_toolbar.search.text = text
	refresh()


## Новая папка обрывает путь «Вперёд», как в браузере.
func _remember_place() -> void:
	if _step >= 0 and _history[_step] == path:
		return
	_history = _history.slice(0, _step + 1)
	_history.append(path)
	_step = _history.size() - 1


## Перечитать каталог: после команд в консоли файлы могли появиться или исчезнуть.
func refresh() -> void:
	_remember_place()
	_toolbar.show_place(path, _step > 0, _step < _history.size() - 1)
	var files: Filesystem = Filesystem.for_node(node_id)
	_folders.show_folders(files, terminal.admin(), path)
	var query: String = _toolbar.query()
	if query.is_empty():
		_table.show_rows(files.list(path, terminal.admin()), false)
	else:
		_table.show_rows(files.search(path, query, terminal.admin()), true)


## Открыть строку `index`: папку — войти в неё, файл — показать (и `cat` в консоли).
func open_item(index: int) -> void:
	var entry: Dictionary = _entry(index)
	if entry.is_empty() or bool(entry.get("locked", false)):
		return
	if not bool(entry.get("is_dir", false)):
		if cat_on_open:
			_run("cat " + _quoted(str(entry["path"])))
			# Ответ `cat` — сам текст файла: он виден в «Блокноте», внизу нужен только отказ.
			if not _status.text.begins_with(Loc.t("недостаточно")):
				_status.text = ""
		file_opened.emit(str(entry["path"]))
		return
	open_folder(str(entry["path"]))
	UiSound.window(true)


func select_file(file: String) -> void:
	_table.select_path(file)


## Пункт меню для строки `index` (-1 — пустое место списка).
func act(index: int, action: int) -> void:
	var entry: Dictionary = file_at(index)
	match action:
		MENU_OPEN:
			open_item(index)
		MENU_COPY, MENU_CUT:
			if not entry.is_empty():
				clipboard = {"remote_file": str(entry["path"]), "node": node_id, "cut": action == MENU_CUT}
				_status.text = (Loc.t("вырезано: ") if action == MENU_CUT else Loc.t("скопировано: ")) + FsPath.name_of(str(entry["path"]))
		MENU_PASTE:
			paste()
		MENU_RENAME:
			if not entry.is_empty():
				# Файл — по пути: пока вводят имя, список могла перечитать команда из консоли.
				var file: String = str(entry["path"])
				DesktopDialog.prompt(self, Loc.t("Переименование"), FsPath.name_of(file), Loc.t("Переименовать"),
					func(value: String) -> void: rename_file(file, value))
		MENU_DELETE:
			if not entry.is_empty():
				delete_file(str(entry["path"]))


## Удалить спрашиваем всегда: «Вы действительно хотите удалить файл …?», о системном — «…системный файл …?».
func delete_file(file: String) -> void:
	if not run_sure.is_valid():
		return
	var kind: String = Loc.t("системный файл") if Filesystem.for_node(node_id).is_system(file) else Loc.t("файл")
	var question: String = Loc.t("Вы действительно хотите удалить %s %s?") % [kind, FsPath.name_of(file)]
	DesktopDialog.ask_command(self, "rm", question, func(yes: bool) -> void:
		if yes:
			_show_answer(str(run_sure.call("rm " + _quoted(file)))))


## Вставить в текущую папку. Файл этого узла: вырезанный перемещается (`mv`), скопированный —
## копируется здесь же (`cp`, на чужом узле — с правами администратора). Свой файл в трансляции
## чужого ПК — кладётся туда (`put`, вырезанный — тоже копией), файл чужого ПК у себя — скачивается (`get`).
func paste() -> void:
	if can_receive(clipboard):
		receive(clipboard)
		return
	if clipboard.is_empty() or str(clipboard.get("node", "")) != node_id:
		return
	var verb: String = "mv" if bool(clipboard.get("cut", false)) else "cp"
	_run("%s %s %s" % [verb, _quoted(str(clipboard["remote_file"])), _quoted(path.trim_suffix("/") + "/")])
	if not _status.text.begins_with(Loc.t("недостаточно")):
		clipboard = {}


func rename(index: int, new_name: String) -> void:
	var entry: Dictionary = file_at(index)
	if not entry.is_empty():
		rename_file(str(entry["path"]), new_name)


func rename_file(file: String, new_name: String) -> void:
	var name: String = new_name.strip_edges()
	if name.is_empty() or name.contains("/") or name == FsPath.name_of(file):
		return
	_run("mv %s %s" % [_quoted(file), _quoted(FsPath.parent(file).trim_suffix("/") + "/" + name)])


## Файл в строке `index` (не папка): его данные или пустой словарь.
func file_at(index: int) -> Dictionary:
	var entry: Dictionary = _entry(index)
	return {} if entry.is_empty() or bool(entry.get("is_dir", false)) else entry


## Что тащит мышь из строки `index`: файл узла (папки не тащатся).
func drag_data(index: int) -> Variant:
	var entry: Dictionary = file_at(index)
	if entry.is_empty() or not run_command.is_valid():
		return null
	return {"remote_file": str(entry["path"]), "node": node_id}


func crumbs() -> FileCrumbs:
	return _toolbar.crumbs


func folders() -> FolderTree:
	return _folders


func table() -> FileTable:
	return _table


## Имена строк справа сверху вниз; у папок — со слешем на конце.
func item_names() -> PackedStringArray:
	var names: PackedStringArray = []
	for index: int in _table.row_count():
		var entry: Dictionary = _entry(index)
		names.append(str(entry["name"]) + ("/" if bool(entry["is_dir"]) else ""))
	return names


func status_text() -> String:
	return _status.text


func _entry(index: int) -> Dictionary:
	return _table.entry(index)


func _run(line: String) -> void:
	if not run_command.is_valid():
		return
	_show_answer(str(run_command.call(line)))


func _show_answer(answer: String) -> void:
	_status.text = answer
	if answer.begins_with(Loc.t("недостаточно")):
		GameSound.play("error")
	refresh()


func set_status(text: String) -> void:
	_status.text = text


func _quoted(value: String) -> String:
	return "\"%s\"" % value


func _on_item_clicked(index: int, at_position: Vector2, button: int) -> void:
	if button != MOUSE_BUTTON_RIGHT or not run_command.is_valid():
		return
	var entry: Dictionary = _entry(index)
	if entry.is_empty():
		return
	var is_file: bool = not bool(entry.get("is_dir", false))
	_menu.set_item_disabled(_menu.get_item_index(MENU_COPY), not is_file)
	_menu.set_item_disabled(_menu.get_item_index(MENU_CUT), not is_file)
	_menu.set_item_disabled(_menu.get_item_index(MENU_RENAME), not is_file)
	_menu.set_item_disabled(_menu.get_item_index(MENU_DELETE), not is_file)
	_menu.set_item_disabled(_menu.get_item_index(MENU_PASTE), not _can_paste())
	_popup_menu(index, at_position)


func _on_empty_clicked(at_position: Vector2, button: int) -> void:
	if button != MOUSE_BUTTON_RIGHT or not run_command.is_valid():
		return
	for id: int in [MENU_OPEN, MENU_COPY, MENU_CUT, MENU_RENAME, MENU_DELETE]:
		_menu.set_item_disabled(_menu.get_item_index(id), true)
	_menu.set_item_disabled(_menu.get_item_index(MENU_PASTE), not _can_paste())
	_popup_menu(-1, at_position)


func _can_paste() -> bool:
	if can_receive(clipboard):
		return true
	return not clipboard.is_empty() and str(clipboard.get("node", "")) == node_id


## Можно ли бросить сюда: свой файл на чужой ПК или файл чужого ПК, пока подключены к нему, к себе.
func can_receive(data: Variant) -> bool:
	return data is Dictionary and (_is_home_file_here(data as Dictionary) or _is_remote_file_here(data as Dictionary))


## Файл с другого ПК брошен или вставлен — скопировать в текущую папку: `put` или `get`.
func receive(data: Variant) -> void:
	if not can_receive(data):
		return
	if _is_remote_file_here(data as Dictionary):
		_show_answer(str(fetch.call(data, path)))
		return
	_run("put %s %s" % [_quoted(str((data as Dictionary)["remote_file"])), _quoted(path.trim_suffix("/") + "/")])


## Файл своего ПК, а окно — чужого узла (трансляция).
func _is_home_file_here(data: Dictionary) -> bool:
	return not data.is_empty() and str(data.get("node", "")) == Network.HOME_ID and node_id != Network.HOME_ID \
		and data.has("remote_file") and run_command.is_valid()


func _is_remote_file_here(data: Dictionary) -> bool:
	return node_id == Network.HOME_ID and fetch.is_valid() and data.has("remote_file") \
		and str(data.get("node", "")) != Network.HOME_ID and terminal.session.target_id() == str(data.get("node", ""))


func _popup_menu(index: int, at_position: Vector2) -> void:
	_menu_index = index
	_menu.position = Vector2i(_table.get_screen_position() + at_position)
	_menu.popup()
