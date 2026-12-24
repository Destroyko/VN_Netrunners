class_name TerminalView
extends VBoxContainer
## Окно терминала (docs/tech/desktop-layout.md, «Окно терминала»): один экран, как у настоящей
## консоли. Сверху заставка ОС, дальше вывод, строка ввода идёт сразу за последней строкой.
## Без боковых панелей и без контекстного меню у поля ввода. Только показывает: команды
## выполняет `Terminal`. Головоломка открывается отдельным окном: вид отдаёт запрос через
## `puzzle_requested` и принимает итог через `show_result`.

signal puzzle_requested(request: Dictionary)
## Подключились к ПК (или он спросил пароль): стол открывает трансляцию его рабочего стола.
signal remote_requested(request: Dictionary)
## `edit`: открыть «Блокнот» с текстом файла (стол показывает окно, сохранение — `Terminal.save_edit`).
signal edit_requested(request: Dictionary)
## `probe`: стол показывает рядом виджет «Защита узла».
signal probe_requested(request: Dictionary)
## Команда выполнена: карта сети и режим стола перечитывают состояние.
signal result_shown

## Размер шрифта консоли и полупериод мигания курсора.
const FONT_SIZE: int = 15
const BLINK_SECONDS: float = 0.53

## Ширина полоски программы в символах.
const PROGRESS_CELLS: int = 24
## Программа идёт: полоска вместо строки ввода.
var _busy: bool = false
## Под полоской — как прервать (разработчик: подсказка у любой шкалы прогресса).
const CANCEL_HINT: String = "прервать: ctrl+c"
var terminal: Terminal

var _scroll: ScrollContainer
var _output: RichTextLabel
## Строка ввода — такой же RichTextLabel, как вывод: тот же шрифт и та же высота строки, поэтому
## приглашение стоит ровно под выводом. Клавиши принимает невидимый `_entry`.
var _line: RichTextLabel
var _entry: LineEdit
## Текущее приглашение (простым текстом — для эха команды и журнала).
var _prompt_text: String = ""
var _trace: ProgressBar
var _history_pos: int = -1
var _paint: TerminalHighlight
var _has_lines: bool = false
var _cursor_on: bool = true
var _blink_left: float = BLINK_SECONDS
var _last_caret: int = -1
static var _font: Font


func setup(shared_terminal: Terminal) -> void:
	terminal = shared_terminal
	_build()
	terminal.ticked.connect(_on_ticked)
	# Программа доработала под полоской — её итог печатается как обычный ответ команды.
	terminal.job_finished.connect(show_result)
	# Фоновая расшифровка закончилась — итог строками в консоли, как сообщение утилиты.
	EventBus.decrypt_done.connect(_on_decrypt_done)
	print_lines(terminal.banner())
	_refresh()


func _build() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 0)
	_paint = TerminalHighlight.new(_host_theme())

	var trace_row := HBoxContainer.new()
	trace_row.name = "TraceRow"
	trace_row.visible = false
	add_child(trace_row)
	# Трейс — строка тревоги над экраном: подпись и полоса цвета предупреждения.
	var trace_back := StyleBoxFlat.new()
	trace_back.bg_color = _paint.colors["background"] as Color
	trace_row.add_theme_constant_override("separation", 8)
	var trace_label := Label.new()
	trace_label.text = Loc.t(" ТРЕЙС ")
	trace_label.add_theme_font_override("font", _mono_font())
	trace_label.add_theme_color_override("font_color", _paint.colors["warn"] as Color)
	trace_row.add_child(trace_label)
	_trace = ProgressBar.new()
	_trace.show_percentage = false
	_trace.max_value = 1.0
	_trace.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_trace.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_trace.custom_minimum_size = Vector2(0, 6)
	var fill := StyleBoxFlat.new()
	fill.bg_color = _paint.colors["warn"] as Color
	_trace.add_theme_stylebox_override("fill", fill)
	_trace.add_theme_stylebox_override("background", trace_back)
	trace_row.add_child(_trace)

	# Экран консоли: тёмный фон, вывод и строка ввода в одном прокручиваемом столбце.
	var screen := PanelContainer.new()
	screen.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = _paint.colors["background"] as Color
	style.set_content_margin_all(12)
	# Окно терминала без полей: нижние углы экрана повторяют скругление рамки окна.
	style.corner_radius_bottom_left = 3
	style.corner_radius_bottom_right = 3
	screen.add_theme_stylebox_override("panel", style)
	screen.gui_input.connect(_on_screen_input)
	add_child(screen)

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	screen.add_child(_scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 0)
	_scroll.add_child(column)

	_output = _console_label("Output")
	_output.selection_enabled = true
	_output.gui_input.connect(func(event: InputEvent) -> void:
		var click: InputEventMouseButton = event as InputEventMouseButton
		if click != null and click.pressed:
			_raise_window())
	column.add_child(_output)
	_line = _console_label("Line")
	_line.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_child(_line)

	# Клавиши принимает обычное поле ввода, но его не видно: на экране — строка `_line` со своим
	# курсором. Поле живёт внутри строки размером в точку, чтобы не сдвигать раскладку.
	_entry = LineEdit.new()
	_entry.name = "Entry"
	_entry.modulate.a = 0.0
	_entry.size = Vector2(1, 1)
	_entry.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_entry.add_theme_font_override("font", _mono_font())
	# Строка ввода — часть экрана, а не поле формы: без рамки, меню по правой кнопке и эмодзи.
	_entry.flat = true
	_entry.context_menu_enabled = false
	if "emoji_menu_enabled" in _entry:
		_entry.set("emoji_menu_enabled", false)
	_entry.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	_entry.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	# После Enter строка остаётся в редактировании (в Godot 4.4+ по умолчанию она его покидает) —
	# иначе после каждой команды приходилось бы снова щёлкать по полю.
	if "keep_editing_on_text_submit" in _entry:
		_entry.set("keep_editing_on_text_submit", true)
	_entry.text_submitted.connect(_on_submitted)
	_entry.gui_input.connect(_on_entry_input)
	_entry.text_changed.connect(func(_text: String) -> void: _wake_cursor())
	_entry.focus_entered.connect(_wake_cursor)
	_entry.focus_exited.connect(_redraw_line)
	_line.add_child(_entry)


## Текст консоли: моноширинный шрифт, без полей и межстрочного зазора, высота по содержимому.
func _console_label(label_name: String) -> RichTextLabel:
	var label := RichTextLabel.new()
	label.name = label_name
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_override("normal_font", _mono_font())
	label.add_theme_font_size_override("normal_font_size", FONT_SIZE)
	label.add_theme_color_override("default_color", _paint.colors["text"] as Color)
	label.add_theme_constant_override("line_separation", 0)
	label.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	label.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	label.add_theme_color_override("selection_color", Color(_paint.colors["path"] as Color, 0.35))
	return label


static func _mono_font() -> Font:
	# Свой моноширинный шрифт игры (IBM Plex Mono), а не системный: одинаково на любой машине.
	if _font == null:
		_font = GameTheme.font("mono")
	return _font


## Тема окна, в котором терминал (своё окно — тема ПК героя).
func _host_theme() -> String:
	var node: Node = get_parent()
	while node != null:
		if node is DesktopWindow:
			return (node as DesktopWindow).theme_id
		node = node.get_parent()
	return GameTheme.pc_theme_id()


# --- Курсор ---------------------------------------------------------------------

## Курсор мигает, пока строка в фокусе; набрал или сдвинул — снова горит (как в настоящей консоли).
## Пока идут минуты программы (Clock.fast_forward), вместо строки ввода — полоска, ввод закрыт.
func _process(delta: float) -> void:
	if _entry == null:
		return
	_tick_noise(delta)
	if Clock.is_fast_forwarding():
		_busy = true
		_entry.editable = false
		_line.text = progress_text(Clock.fast_progress()) + "
" + _paint.dim(Loc.t(CANCEL_HINT))
		return
	if _busy:
		_busy = false
		_entry.editable = true
		_redraw_line()
	if _entry.caret_column != _last_caret:
		_last_caret = _entry.caret_column
		_wake_cursor()
		return
	if not _entry.has_focus():
		return
	_blink_left -= delta
	if _blink_left <= 0.0:
		_blink_left = BLINK_SECONDS
		_cursor_on = not _cursor_on
		_redraw_line()


## Пока открыта головоломка, взломщик «работает» и в консоли: строки по паре случайных символов
## (вычитка 26.11.2026) — видно, что процесс идёт. Случайность — свой поток `Rng`, только вид.
const NOISE_SECONDS: float = 0.45
const NOISE_CHARS: String = "0123456789ABCDEF#$%&*+=<>/\\|"
var _noise_left: float = 0.0


func _tick_noise(delta: float) -> void:
	if terminal == null or terminal.current_puzzle() == null or not is_visible_in_tree():
		return
	_noise_left -= delta
	if _noise_left > 0.0:
		return
	_noise_left = NOISE_SECONDS
	var rng: RandomNumberGenerator = Rng.stream("terminal_noise")
	var line: String = ""
	for i: int in 2:
		line += NOISE_CHARS[rng.randi_range(0, NOISE_CHARS.length() - 1)]
	_print_bbcode(_paint.output(line, "dim"))


## Полоска программы, как у настоящих консольных утилит: `[#########.........]  45%`.
static func progress_text(progress: float) -> String:
	var filled: int = clampi(int(round(progress * PROGRESS_CELLS)), 0, PROGRESS_CELLS)
	return "[lb]%s%s[rb] %3d%%" % ["#".repeat(filled), ".".repeat(PROGRESS_CELLS - filled), int(round(progress * 100.0))]


## Ctrl+C во время полоски — прервать программу (решено 25.11.2026). Перехват до поля ввода:
## оно закрыто, а Ctrl+C в нём было бы «копировать».
func _input(event: InputEvent) -> void:
	if not _busy or not is_visible_in_tree():
		return
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo and key.ctrl_pressed and key.keycode == KEY_C:
		get_viewport().set_input_as_handled()
		interrupt()


## Прервать программу: потраченное время остаётся, итога нет.
func interrupt() -> void:
	if not terminal.has_job():
		return
	show_result(terminal.cancel_job())


## Идёт ли программа (ввод закрыт, на месте строки ввода — полоска).
func is_busy() -> bool:
	return _busy


func _wake_cursor() -> void:
	_cursor_on = true
	_blink_left = BLINK_SECONDS
	_redraw_line()


## Строка ввода: приглашение, набранное с подсветкой и блочный курсор на месте каретки. Пароль не
## печатается вовсе — видно только курсор. Без фокуса курсор — пустая рамка.
func _redraw_line() -> void:
	if _line == null:
		return
	var typed: String = "" if _entry.secret else _entry.text
	var caret: int = clampi(_entry.caret_column, 0, typed.length())
	var before: String = typed.substr(0, caret)
	var under: String = typed.substr(caret, 1)
	var after: String = typed.substr(caret + 1)
	var cursor: String = ""
	var bg: String = (_paint.colors["background"] as Color).to_html(false)
	var fg: String = (_paint.colors["cursor"] as Color).to_html(false)
	var glyph: String = TerminalHighlight.escape(under if not under.is_empty() else " ")
	if _entry.has_focus() and _cursor_on:
		cursor = "[bgcolor=#%s][color=#%s]%s[/color][/bgcolor]" % [fg, bg, glyph]
	elif _entry.has_focus():
		cursor = _paint.command(under) if not under.is_empty() else " "
	else:
		cursor = "[u]%s[/u]" % glyph
	# Подсветка команды считается по всей строке, а курсор вставляется между её частями.
	var head: String = _paint.command(before) if not before.is_empty() else ""
	var tail: String = TerminalHighlight.escape(after)
	_line.text = _paint.prompt(_prompt_text) + head + cursor + tail


func focus_entry() -> void:
	_entry.grab_focus()


## Клик в любом месте экрана ставит курсор в строку ввода, как в настоящей консоли.
func _on_screen_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.pressed:
		_raise_window()
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		_entry.grab_focus()


## Экран консоли забирает клик себе (курсор, выделение текста), и до окна он не доходит: окно
## консоли становилось активным только по шапке (баг разработчика 25.11.2026). Поднимаем его сами.
func _raise_window() -> void:
	var node: Node = get_parent()
	while node != null:
		if node is DesktopWindow:
			(node as DesktopWindow).focus_requested.emit(node)
			return
		node = node.get_parent()


# --- Ввод ----------------------------------------------------------------------

## Выполнить строку как введённую с клавиатуры. Итог возвращается — его показывает и проводник.
func submit(line: String) -> TermResult:
	# Программа идёт: команда не печатается в консоль, отказ видит окно, откуда она пришла.
	if terminal.has_job():
		return terminal.execute(line)
	_history_pos = -1
	# Пароль не печатается и не пишется в журнал — как в настоящей консоли.
	var secret: bool = terminal.password_pending()
	var shown: String = "" if secret else line
	_print_bbcode(_paint.prompt(_prompt_text) + _paint.command(shown))
	SessionLog.write("term", _prompt_text + ("***" if secret else shown))
	var result: TermResult = terminal.execute(line)
	show_result(result)
	return result


## Имя и пароль из окна входа — те же две строки, что игрок набрал бы здесь.
func submit_login(user: String, password: String) -> void:
	if terminal.login_asks_name():
		terminal.restart_login()
		_refresh()
		submit(user)
	submit(password)


func _on_submitted(text: String) -> void:
	if Clock.is_fast_forwarding():
		return
	_entry.clear()
	submit(text)
	_entry.grab_focus()


func _on_entry_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed:
		return
	# Идёт вход: дополнение напечатало бы пароль на экран, а история подставила бы команду.
	if terminal.login_pending() and [KEY_TAB, KEY_UP, KEY_DOWN].has(key.keycode):
		_entry.accept_event()
		return
	match key.keycode:
		KEY_TAB:
			_complete()
			_entry.accept_event()
		KEY_UP:
			_step_history(-1)
			_entry.accept_event()
		KEY_DOWN:
			_step_history(1)
			_entry.accept_event()


func _complete() -> void:
	var report: Dictionary = terminal.complete(_entry.text)
	var options: PackedStringArray = report["options"] as PackedStringArray
	if options.size() > 1:
		_print_bbcode(_paint.prompt(_prompt_text) + _paint.command(_entry.text))
		_print("  ".join(options))
	_entry.text = str(report["line"])
	_entry.caret_column = _entry.text.length()


func _step_history(direction: int) -> void:
	var history: PackedStringArray = terminal.history()
	if history.is_empty():
		return
	if _history_pos == -1:
		_history_pos = history.size()
	_history_pos = clampi(_history_pos + direction, 0, history.size())
	_entry.text = "" if _history_pos == history.size() else history[_history_pos]
	_entry.caret_column = _entry.text.length()


# --- Вывод ---------------------------------------------------------------------

## Показать ответ терминала на команду.
func show_result(result: TermResult) -> void:
	if result.clear_screen:
		_output.clear()
		_has_lines = false
	# Вопрос («заменить? (y/n)») уже среди строк ответа: второй раз не печатаем.
	for i: int in result.lines.size():
		_print_bbcode(_paint.output(result.lines[i], result.role_at(i)))
	var request: Dictionary = result.request
	match str(request.get("type", "")):
		"puzzle":
			puzzle_requested.emit(request)
		"remote":
			remote_requested.emit(request)
		"edit":
			edit_requested.emit(request)
		"probe":
			probe_requested.emit(request)
	_refresh()
	result_shown.emit()


## Время прошло само: печатаем, что случилось с сеансом (если что-то), и двигаем полоску трейса.
func _on_ticked(result: TermResult) -> void:
	for line: String in result.lines:
		_print(line)
	_refresh()
	result_shown.emit()


## Строка ответа: цвет по смыслу (ошибка, успех, предупреждение).
func _print(text: String) -> void:
	_print_bbcode(_paint.output(text))


## Перевод строки ставится перед новой строкой, а не после: под выводом нет пустой строки, и
## приглашение стоит сразу под последней строкой (баг F9 24.11.2026: приглашение «съезжало»).
func _print_bbcode(bbcode: String) -> void:
	# Пустая последняя строка в высоту текста не идёт: строка ввода стояла бы вплотную и прыгала
	# вниз, как только придёт следующая. Пробел занимает строку сразу — ничего не сдвигается.
	_output.append_text(("\n" if _has_lines else "") + (bbcode if not bbcode.is_empty() else " "))
	_has_lines = true
	_scroll_to_end.call_deferred()


## Строка ввода всегда видна: после вывода прокручиваем к концу, когда раскладка пересчитана.
func _scroll_to_end() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if is_instance_valid(_scroll):
		_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)


func _on_decrypt_done(path: String, result_path: String) -> void:
	# С ключом итог уже в ответе команды; печатаем только фоновую (консоль тогда не занята ею).
	if terminal.has_job() or not is_inside_tree():
		return
	print_lines(Terminal.decrypted_lines(path, result_path))


## Напечатать строки от себя (заставка, ошибки загрузки).
func print_lines(lines: PackedStringArray) -> void:
	for line: String in lines:
		_print(line)


func output_text() -> String:
	return _output.get_parsed_text()


## Приглашение и индикатор трейса после каждой команды.
func _refresh() -> void:
	_prompt_text = terminal.prompt()
	_entry.secret = terminal.password_pending()
	_redraw_line()
	_refresh_trace()


func _refresh_trace() -> void:
	var row: Control = find_child("TraceRow", false, false) as Control
	var session: HackSession = terminal.session
	var tracing: bool = session != null and session.is_tracing()
	row.visible = tracing
	if tracing and session.trace_total() > 0:
		_trace.value = float(session.trace_left()) / float(session.trace_total())


func trace_visible() -> bool:
	return (find_child("TraceRow", false, false) as Control).visible


func trace_fraction() -> float:
	return _trace.value


func entry_text() -> String:
	return _entry.text


func entry() -> LineEdit:
	return _entry


## Строка ввода так, как её видит игрок (приглашение и набранное), без тегов.
func line_text() -> String:
	return _line.get_parsed_text()
