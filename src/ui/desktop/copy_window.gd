class_name CopyWindow
extends DesktopWindow
## Ход копирования, начатого мышью (docs/tech/desktop-layout.md, «Окно копирования»): файл, откуда, куда,
## полоска и «Отмена». Само копирование — программа консоли (`Terminal.spend_then`), окно только
## показывает её ход и просит прервать. Файл появляется в конце, поэтому после отмены половины не остаётся.
##
## Закончилось или прервали — окно уходит само. Оборвалась связь — остаётся с ошибкой до «Закрыть».

const WIDTH: float = 380.0
## Короче этого окно только мелькнуло бы.
const LEAST_SECONDS: float = 0.5

var _terminal: Terminal
var _node: String = ""
var _cancel: Callable
var _bar: ProgressBar
var _note: Label
var _button: Button
var _over: bool = false


## Стоит ли показывать: программа идёт и продлится заметное время.
static func is_worth(terminal: Terminal) -> bool:
	return terminal.has_job() and Clock.fast_seconds_left() >= LEAST_SECONDS


## `from` и `to` — готовые строки «компьютер, папка»; `cancel` прерывает программу.
func setup(terminal: Terminal, file: String, from: String, to: String, cancel: Callable) -> void:
	name = "CopyWindow"
	_terminal = terminal
	_node = terminal.session.target_id()
	_cancel = cancel
	title = Loc.t("Копирование")
	set_minimum(Vector2(WIDTH, 0))
	set_dialog()
	is_focused = true
	body.add_theme_constant_override("separation", 8)
	_add_line(file, "").name = "File"
	_add_line(Loc.t("Откуда: %s") % from, "DimLabel").name = "From"
	_add_line(Loc.t("Куда: %s") % to, "DimLabel").name = "To"
	_bar = ProgressBar.new()
	_bar.name = "Bar"
	_bar.max_value = 1.0
	_bar.step = 0.001
	body.add_child(_bar)
	_note = _add_line("", "WarnLabel")
	_note.name = "Note"
	_note.visible = false
	_button = Button.new()
	_button.name = "Cancel"
	_button.text = Loc.t("Отмена")
	_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	_button.pressed.connect(close)
	body.add_child(_button)
	# Крестик — та же «Отмена».
	closed.connect(func(_w: DesktopWindow) -> void: _stop())


func _add_line(text: String, variation: String) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = variation
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.tooltip_text = text
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	body.add_child(label)
	return label


## Встать посередине окна, из которого копируют, целиком на экране.
func place_over(source: Rect2, area: Vector2) -> void:
	size = smallest_size()
	position = WindowRules.inside(source.get_center() - size / 2.0, size, area)


func _process(_delta: float) -> void:
	if _over or _terminal == null:
		return
	if _terminal.has_job():
		_bar.value = Clock.fast_progress()
		return
	_over = true
	if _terminal.session.has_connection() and _terminal.session.target_id() == _node:
		close()
		return
	_note.text = Loc.t("Соединение прервано, файл не скопирован")
	_note.visible = true
	_bar.visible = false
	_button.text = Loc.t("Закрыть")
	place_over(Rect2(position, size), _area())


func _stop() -> void:
	if not _over:
		_over = true
		_cancel.call()
