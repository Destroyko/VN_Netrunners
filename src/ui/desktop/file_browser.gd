class_name FileBrowser
extends VBoxContainer
## Программа «Файлы»: одна и та же на своём ПК (`HomeFiles`) и на чужом, внутри удалённого сеанса
## (docs/tech/desktop-layout.md, «Файлы и рабочий стол»). Разница только в том, куда идут команды.
## Папки — двойной клик, «..» — наверх. Правая кнопка — меню как в Windows: Открыть, Копировать,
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

var _crumbs: FileCrumbs
var _list: FileList
var _status: Label
## Значки строк по «папка ли это»; пусто — тема показывает список без значков.
var _row_icons: Dictionary = {}
var _menu: PopupMenu
var _menu_index: int = -1


func setup(shared_terminal: Terminal, node: String) -> void:
	terminal = shared_terminal
	node_id = node
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_crumbs = FileCrumbs.new()
	_crumbs.chosen.connect(func(target: String) -> void:
		path = target
		refresh())
	add_child(_crumbs)
	_list = FileList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.add_theme_font_override("font", PasswordPanel._mono())
	_list.allow_rmb_select = true
	_list.item_activated.connect(open_item)
	_list.item_clicked.connect(_on_item_clicked)
	_list.empty_clicked.connect(_on_empty_clicked)
	_list.drag_source = drag_data
	_list.drop_accepts = can_receive
	_list.drop_handler = receive
	add_child(_list)
	_status = Label.new()
	_status.theme_type_variation = "WarnLabel"
	_status.clip_text = true
	add_child(_status)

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
	# Тема окна известна только в дереве: у файлов и папок появляются значки.
	var theme_id: String = DesktopWindow.theme_of(self)
	if theme_id.is_empty() or not GameTheme.has_role("chrome", theme_id):
		return
	_row_icons = {true: GameTheme.glyph("files", theme_id), false: GameTheme.glyph("file", theme_id)}
	_list.fixed_icon_size = Vector2i(Vector2(18, 18) * DesktopWindow.host_of(self).ui_scale)
	refresh()


## Перечитать каталог: после команд в консоли файлы могли появиться или исчезнуть.
func refresh() -> void:
	_crumbs.show_path(path)
	_list.clear()
	if path != FsPath.ROOT:
		_list.add_item("..")
		_list.set_item_metadata(0, {"name": "..", "is_dir": true, "up": true})
	for entry: Dictionary in Filesystem.for_node(node_id).list(path, terminal.admin()):
		var name: String = str(entry["name"]) + ("/" if bool(entry["is_dir"]) else "")
		if bool(entry.get("locked", false)):
			name += Loc.t("  [закрыт]")
		var index: int = _list.add_item(name)
		_list.set_item_metadata(index, entry)
		if not _row_icons.is_empty():
			_list.set_item_icon(index, _row_icons[bool(entry["is_dir"])] as Texture2D)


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
	if bool(entry.get("up", false)):
		path = FsPath.parent(path) if path != FsPath.ROOT else FsPath.ROOT
	else:
		path = str(entry["path"])
	refresh()
	UiSound.window(true)


func select_file(file: String) -> void:
	for index: int in _list.item_count:
		if str(_entry(index).get("path", "")) == file:
			_list.select(index)
			_list.ensure_current_is_visible()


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


## Файл в строке `index` (не папка, не «..»): его данные или пустой словарь.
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
	return _crumbs


func item_names() -> PackedStringArray:
	var names: PackedStringArray = []
	for index: int in _list.item_count:
		names.append(_list.get_item_text(index))
	return names


func status_text() -> String:
	return _status.text


func _entry(index: int) -> Dictionary:
	if index < 0 or index >= _list.item_count:
		return {}
	return _list.get_item_metadata(index) as Dictionary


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
	if entry.is_empty() or bool(entry.get("up", false)):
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
	_menu.position = Vector2i(_list.get_screen_position() + at_position)
	_menu.popup()
