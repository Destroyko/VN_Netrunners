class_name HomeFiles
extends VBoxContainer
## Окно «Файлы» своего ПК (docs/tech/desktop-layout.md, «Файлы и рабочий стол»).
## Тот же `FileBrowser`, что в удалённом сеансе, но команды идут на свой ПК (`execute_local`),
## даже если открыт сеанс с чужим узлом. Права, логи и вопросы «y/n» — как в консоли.
##
## Рабочий стол — папка `/home/desktop`, скачанное — `/home/downloads` («Загрузки»).

## Что-то на своём ПК поменялось (удалил, переименовал, переместил): стол перерисует значки.
signal changed
## Открыли текстовый файл: стол показывает «Блокнот» (тот же, что у `edit`).
signal edit_requested(request: Dictionary)
## Дважды щёлкнули по ярлыку: стол открывает приложение.
signal app_requested(app_id: String)

var browser: FileBrowser
var _terminal: Terminal


func setup(terminal: Terminal, start_path: String = Terminal.HOME_DIR) -> void:
	name = "HomeFiles"
	_terminal = terminal
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	browser = FileBrowser.new()
	browser.path = start_path
	browser.run_command = run_local
	browser.run_sure = run_sure
	browser.cat_on_open = false
	browser.file_opened.connect(_open_file)
	browser.setup(terminal, Network.HOME_ID)
	add_child(browser)


## Показать папку (например, клик по файлу на рабочем столе открывает стол).
func open_path(path: String) -> void:
	browser.open_folder(path)


## Файл своего ПК открывается в «Блокноте» той же командой `edit`, что и в консоли.
func _open_file(path: String) -> void:
	var app: String = str(_terminal.home_fs().file_data(path).get("app", ""))
	if not app.is_empty():
		app_requested.emit(app)
		return
	var result: TermResult = _terminal.execute_local("edit \"%s\"" % path)
	if str(result.request.get("type", "")) == "edit":
		edit_requested.emit(result.request)


func refresh() -> void:
	browser.refresh()


## Команда на своём ПК. Вопрос «y/n» (системный файл, замена) — окном подтверждения окна,
## отдельно от вопроса консоли (ISS-004).
func run_local(line: String) -> String:
	var result: TermResult = _terminal.execute_local(line)
	if not _terminal.local_question().is_empty():
		DesktopDialog.ask_command(self, line, _terminal.local_question(), func(yes: bool) -> void: _finish(_terminal.answer_local(yes)))
		return ""
	changed.emit()
	return _last_line(result)


## Удаление уже подтвердили в окне: вопрос команды о системном файле второй раз не задаём (ISS-007).
func run_sure(line: String) -> String:
	var result: TermResult = _terminal.execute_local(line)
	if not _terminal.local_question().is_empty():
		result = _terminal.answer_local(true)
	changed.emit()
	return _last_line(result)


func _finish(result: TermResult) -> void:
	browser.set_status(_last_line(result))
	browser.refresh()
	changed.emit()


static func _last_line(result: TermResult) -> String:
	return result.lines[result.lines.size() - 1] if not result.lines.is_empty() else ""
