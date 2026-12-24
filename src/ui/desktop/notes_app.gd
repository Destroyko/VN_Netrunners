class_name NotesApp
extends HBoxContainer
## Приложение «Справочник» (docs/gameplay/notebook.md): слева поиск и под ним дерево разделов, которое
## сужается с каждой буквой, справа статья со ссылками. На узком окне — то список, то статья с кнопкой «Назад».
## Правил здесь нет: что игрок уже встретил, что нашлось и что прочитано, решает `Notes`.

const NARROW_WIDTH: float = 560.0
const LIST_WIDTH: float = 250.0
## Дерево: раздел крупнее, статья мельче и правее.
const SECTION_HEIGHT: float = 36.0
const SECTION_FONT: int = 18
const ARROW_INDENT: float = 28.0
const NOTE_HEIGHT: float = 28.0
const NOTE_FONT: int = 14
const NOTE_INDENT: float = 42.0

## Открытая статья; "" — ничего не открыто.
var open_id: String = ""
## Свёрнутые разделы: {id: true}; помнятся, пока открыто окно.
var _collapsed: Dictionary = {}

var _theme_id: String = ""
var _bar: PanelContainer
var _search: LineEdit
var _scroll: ScrollContainer
var _side: PanelContainer
var _rows: VBoxContainer
var _empty: Label
var _sheet: PanelContainer
var _placeholder: Label
var _article: VBoxContainer
var _back: Button
var _section: Label
var _title: Label
var _hint: Label
var _commands: CommandList
var _body: RichTextLabel


func _init() -> void:
	name = "NotesApp"
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 0)
	_build_side()
	_build_sheet()
	resized.connect(_layout)


func _build_side() -> void:
	_side = PanelContainer.new()
	_side.theme_type_variation = "SidePanel"
	_side.custom_minimum_size = Vector2(LIST_WIDTH, 0)
	add_child(_side)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	_side.add_child(column)
	_bar = PanelContainer.new()
	column.add_child(_bar)
	_search = LineEdit.new()
	_search.name = "Search"
	_search.placeholder_text = Loc.t("Поиск")
	_search.clear_button_enabled = true
	_search.custom_minimum_size = Vector2(0, 34)
	_search.text_changed.connect(_on_search)
	_bar.add_child(_search)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.add_child(box)
	_rows = VBoxContainer.new()
	_rows.name = "Rows"
	_rows.add_theme_constant_override("separation", 0)
	box.add_child(_rows)
	_empty = _label("Empty", "DimLabel")
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_empty)


func _build_sheet() -> void:
	_sheet = PanelContainer.new()
	_sheet.theme_type_variation = "ReaderPanel"
	_sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_sheet)
	_placeholder = _label("Placeholder", "DimLabel")
	_placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_placeholder.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_sheet.add_child(_placeholder)
	_article = VBoxContainer.new()
	_article.name = "Article"
	_article.add_theme_constant_override("separation", 6)
	_sheet.add_child(_article)
	_back = Button.new()
	_back.name = "Back"
	_back.text = Loc.t("← Назад")
	_back.theme_type_variation = "FlatButton"
	_back.focus_mode = Control.FOCUS_NONE
	_back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_back.pressed.connect(close_note)
	_article.add_child(_back)
	_section = _label("Section", "SmallLabel")
	_article.add_child(_section)
	_title = _label("Title", "HeaderLabel")
	_article.add_child(_title)
	_hint = _label("Hint", "DimLabel")
	_article.add_child(_hint)
	_article.add_child(HSeparator.new())
	_commands = CommandList.new()
	_commands.link_pressed.connect(open)
	_article.add_child(_commands)
	_body = RichTextLabel.new()
	_body.name = "Body"
	_body.bbcode_enabled = true
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_font_override("mono_font", GameTheme.font("mono"))
	_body.add_theme_constant_override("line_separation", 4)
	_body.meta_clicked.connect(func(meta: Variant) -> void:
		open(str(meta).trim_prefix(DialogueText.TERM_PREFIX)))
	_article.add_child(_body)


func _ready() -> void:
	var hosted: String = DesktopWindow.theme_of(self)
	_theme_id = hosted if not hosted.is_empty() else GameTheme.current_id
	var box := StyleBoxFlat.new()
	box.bg_color = GameTheme.color_or("chrome", "panel", _theme_id)
	box.border_color = GameTheme.color("border", _theme_id)
	box.border_width_bottom = 1
	box.set_content_margin_all(10)
	_bar.add_theme_stylebox_override("panel", box)
	_search.add_theme_color_override("clear_button_color", GameTheme.color("text_dim", _theme_id))
	_search.add_theme_color_override("clear_button_color_pressed", GameTheme.color("accent", _theme_id))
	# Методом, а не лямбдой: закрытое окно само отписывается от шины.
	EventBus.note_added.connect(_on_note_added)
	refresh()


func _on_note_added(_id: String) -> void:
	refresh()


## Открыть статью: она прочитана, статьи по её ссылкам появились в списке.
## Команда открывает общую статью на своей строке.
func open(id: String) -> void:
	if not Notes.open(id):
		return
	open_id = Notes.article_of(id)
	var note: Dictionary = Notes.definition(open_id)
	# Пришли по ссылке — раздел статьи раскрыт, видно, где она лежит.
	_collapsed.erase(str(note["section"]))
	_section.text = Notes.section_title(str(note["section"]))
	_title.text = str(note["title"])
	_hint.text = str(note["hint"])
	var is_list: bool = open_id == Notes.COMMANDS
	_commands.visible = is_list
	_body.visible = not is_list
	if is_list:
		_commands.fill(_theme_id)
		_commands.show_command(id if id != open_id else "")
	_body.text = DialogueText.to_bbcode(str(note["text"]), "#" + GameTheme.color("accent", _theme_id).to_html(false), true)
	_body.scroll_to_line(0)
	refresh()
	# Места строк известны только после раскладки, поэтому прокрутка — кадром позже.
	if is_inside_tree() and not get_tree().process_frame.is_connected(_reveal_open):
		get_tree().process_frame.connect(_reveal_open, CONNECT_ONE_SHOT)


func _on_search(query: String) -> void:
	refresh()
	# Статья о командах уже открыта — строка находится прямо по ходу набора.
	if open_id == Notes.COMMANDS and not query.strip_edges().is_empty():
		_commands.show_command(Notes.find_command(query))


## Строка дерева нажата: из найденного статья о командах открывается сразу на нужной команде.
func _open_row(id: String) -> void:
	var command: String = Notes.find_command(_search.text) if id == Notes.COMMANDS else ""
	open(command if not command.is_empty() else id)


## Статью могли открыть ссылкой или памяткой: дерево прокручивается к ней.
func _reveal_open() -> void:
	var row := _rows.get_node_or_null("Note_" + open_id) as Control
	if row != null:
		_scroll.ensure_control_visible(row)


func close_note() -> void:
	open_id = ""
	refresh()


func refresh() -> void:
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var query: String = _search.text.strip_edges()
	for section: Dictionary in Notes.sections(query):
		# При поиске раскрыто всё, что осталось: совпадение не должно прятаться в свёрнутом разделе.
		var expanded: bool = not query.is_empty() or not _collapsed.has(str(section["id"]))
		_rows.add_child(_heading(section, expanded))
		if expanded:
			for id: String in section["notes"] as Array:
				_rows.add_child(_row(id))
	_empty.text = Loc.t("Статей пока нет") if query.is_empty() else Loc.t("Ничего не найдено")
	_empty.visible = _rows.get_child_count() == 0
	_placeholder.text = Loc.t("Выберите статью слева") if _rows.get_child_count() > 0 else ""
	_layout()


## Раздел — верхний уровень дерева: крупнее статей, со стрелкой; клик сворачивает и разворачивает. У
## свёрнутого точка говорит, что внутри есть непрочитанное.
func _heading(section: Dictionary, expanded: bool) -> Button:
	var row: Button = _tree_row("Section_" + str(section["id"]), str(section["title"]), SECTION_HEIGHT, ARROW_INDENT, SECTION_FONT)
	var arrow := Control.new()
	arrow.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	arrow.offset_left = 10
	arrow.offset_right = 22
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.draw.connect(func() -> void:
		var c := Vector2(6, arrow.size.y / 2.0)
		var points: PackedVector2Array = [c + Vector2(-4, -2), c + Vector2(0, 2), c + Vector2(4, -2)] if expanded \
			else [c + Vector2(-2, -4), c + Vector2(2, 0), c + Vector2(-2, 4)]
		arrow.draw_polyline(points, GameTheme.color("text_dim", _theme_id), 1.5, true))
	row.add_child(arrow)
	var unread: bool = (section["notes"] as Array).any(func(id: String) -> bool: return not Notes.is_read(id))
	if unread and not expanded:
		row.get_node("Line").add_child(_dot())
	row.pressed.connect(func() -> void:
		var id: String = str(section["id"])
		if _collapsed.has(id):
			_collapsed.erase(id)
		else:
			_collapsed[id] = true
		refresh())
	return row


## Статья — внутри раздела: мельче и с отступом; у непрочитанной точка (подпись «новое» у десятка статей
## пестрила).
func _row(id: String) -> Button:
	var note: Dictionary = Notes.definition(id)
	var row: Button = _tree_row("Note_" + id, str(note["title"]), NOTE_HEIGHT, NOTE_INDENT, NOTE_FONT)
	row.toggle_mode = true
	row.tooltip_text = str(note["hint"])
	row.set_pressed_no_signal(id == open_id)
	row.pressed.connect(_open_row.bind(id))
	if not Notes.is_read(id):
		row.get_node("Line").add_child(_dot())
	return row


## Строка дерева: без линий между строками, уровень видно по отступу и размеру.
func _tree_row(row_name: String, text: String, height: float, indent: float, font_size: int) -> Button:
	var row := Button.new()
	row.name = row_name
	row.theme_type_variation = "RowButton"
	row.focus_mode = Control.FOCUS_NONE
	row.custom_minimum_size = Vector2(0, height)
	row.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(GameTheme.color("panel_raised", _theme_id), 0.55)
	row.add_theme_stylebox_override("hover", hover)
	var line := HBoxContainer.new()
	line.name = "Line"
	line.set_anchors_preset(Control.PRESET_FULL_RECT)
	line.offset_left = indent
	line.offset_right = -12
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(line)
	# Длинное название обрезается многоточием.
	var title := Label.new()
	title.text = text
	title.add_theme_font_size_override("font_size", font_size)
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(title)
	return row


## Круг рисуем сами: скругление StyleBox такого размера выходит гранёным.
func _dot() -> Control:
	var dot := Control.new()
	dot.name = "Fresh"
	dot.custom_minimum_size = Vector2(8, 8)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.draw.connect(func() -> void:
		dot.draw_circle(Vector2(4, 4), 3.5, GameTheme.color("accent", _theme_id), true, -1.0, true))
	return dot


func _label(label_name: String, variation: String) -> Label:
	var label := Label.new()
	label.name = label_name
	label.theme_type_variation = variation
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _layout() -> void:
	var narrow: bool = size.x > 0.0 and size.x < NARROW_WIDTH
	var reading: bool = not open_id.is_empty()
	_side.visible = not narrow or not reading
	_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL if narrow else Control.SIZE_FILL
	_sheet.visible = not narrow or reading
	_article.visible = reading
	_placeholder.visible = not reading
	_back.visible = narrow
