class_name NotesApp
extends VBoxContainer
## Приложение «Справочник» (docs/gameplay/notebook.md): сверху поиск, слева разделы со статьями или
## найденное, справа статья со ссылками. На узком окне — то список, то статья с кнопкой «Назад».
## Правил здесь нет: что игрок уже встретил, что нашлось и что прочитано, решает `Notes`.

const NARROW_WIDTH: float = 560.0
const LIST_WIDTH: float = 250.0
const ROW_HEIGHT: float = 36.0
const FOUND_ROW_HEIGHT: float = 54.0

## Открытая статья; "" — ничего не открыто.
var open_id: String = ""

var _theme_id: String = ""
var _bar: PanelContainer
var _search: LineEdit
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
var _syntax: Label
var _body: RichTextLabel


func _init() -> void:
	name = "NotesApp"
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 0)
	_bar = PanelContainer.new()
	add_child(_bar)
	_search = LineEdit.new()
	_search.name = "Search"
	_search.placeholder_text = Loc.t("Поиск по справочнику")
	_search.clear_button_enabled = true
	_search.custom_minimum_size = Vector2(0, 34)
	_search.text_changed.connect(func(_text: String) -> void:
		# На узком окне результаты под статьёй не видны: поиск возвращает к списку.
		if _is_narrow():
			open_id = ""
		refresh())
	_bar.add_child(_search)
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 0)
	add_child(split)
	_build_side(split)
	_build_sheet(split)
	resized.connect(_layout)


func _build_side(split: HBoxContainer) -> void:
	_side = PanelContainer.new()
	_side.theme_type_variation = "SidePanel"
	_side.custom_minimum_size = Vector2(LIST_WIDTH, 0)
	split.add_child(_side)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_side.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	_rows = VBoxContainer.new()
	_rows.name = "Rows"
	_rows.add_theme_constant_override("separation", 0)
	box.add_child(_rows)
	_empty = _label("Empty", "DimLabel")
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_empty)


func _build_sheet(split: HBoxContainer) -> void:
	_sheet = PanelContainer.new()
	_sheet.theme_type_variation = "ReaderPanel"
	_sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(_sheet)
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
	# Как набирать команду — своей строкой, шрифтом консоли.
	_syntax = _label("Syntax", "")
	_syntax.add_theme_font_override("font", GameTheme.font("mono"))
	_article.add_child(_syntax)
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
func open(id: String) -> void:
	if not Notes.open(id):
		return
	open_id = id
	var note: Dictionary = Notes.definition(id)
	_section.text = Notes.section_title(str(note["section"]))
	_title.text = str(note["title"])
	_hint.text = str(note["hint"])
	_syntax.text = str(note["syntax"])
	_syntax.visible = not _syntax.text.is_empty()
	_body.text = DialogueText.to_bbcode(str(note["text"]), "#" + GameTheme.color("accent", _theme_id).to_html(false), true)
	_body.scroll_to_line(0)
	refresh()


func close_note() -> void:
	open_id = ""
	refresh()


func refresh() -> void:
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var query: String = _search.text.strip_edges()
	if query.is_empty():
		for section: Dictionary in Notes.sections():
			_rows.add_child(_heading(str(section["title"])))
			for id: String in section["notes"] as Array:
				_rows.add_child(_row(id, false))
		_empty.text = Loc.t("Статей пока нет")
	else:
		for id: String in Notes.search(query):
			_rows.add_child(_row(id, true))
		_empty.text = Loc.t("Ничего не найдено")
	_empty.visible = _rows.get_child_count() == 0
	_placeholder.text = Loc.t("Выберите статью слева") if _rows.get_child_count() > 0 else ""
	_layout()


func _heading(text: String) -> Control:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 4)
	var label := Label.new()
	label.text = text
	label.theme_type_variation = "SectionLabel"
	margin.add_child(label)
	return margin


## Строка статьи: название и точка у непрочитанной (подпись «новое» у десятка статей пестрила); в найденном — ещё подсказка.
func _row(id: String, with_hint: bool) -> Button:
	var note: Dictionary = Notes.definition(id)
	var row := Button.new()
	row.name = "Note_" + id
	row.theme_type_variation = "RowButton"
	row.toggle_mode = true
	row.focus_mode = Control.FOCUS_NONE
	row.custom_minimum_size = Vector2(0, FOUND_ROW_HEIGHT if with_hint else ROW_HEIGHT)
	row.tooltip_text = str(note["hint"])
	row.set_pressed_no_signal(id == open_id)
	row.pressed.connect(open.bind(id))
	var text := VBoxContainer.new()
	text.set_anchors_preset(Control.PRESET_FULL_RECT)
	text.offset_left = 14
	text.offset_right = -10
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.add_theme_constant_override("separation", 0)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(text)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_child(line)
	var title: Label = _line(str(note["title"]), "")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(title)
	if not Notes.is_read(id):
		var fresh := Control.new()
		fresh.name = "Fresh"
		fresh.custom_minimum_size = Vector2(8, 8)
		fresh.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		# Круг рисуем сами: скругление StyleBox такого размера выходит гранёным.
		fresh.draw.connect(func() -> void:
			fresh.draw_circle(Vector2(4, 4), 3.5, GameTheme.color("accent", _theme_id), true, -1.0, true))
		fresh.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(fresh)
	if with_hint:
		text.add_child(_line(str(note["hint"]), "SmallLabel"))
	return row


## Подпись в одну строку: длинная обрезается многоточием.
func _line(text: String, variation: String) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = variation
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _label(label_name: String, variation: String) -> Label:
	var label := Label.new()
	label.name = label_name
	label.theme_type_variation = variation
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _is_narrow() -> bool:
	return size.x > 0.0 and size.x < NARROW_WIDTH


func _layout() -> void:
	var narrow: bool = _is_narrow()
	var reading: bool = not open_id.is_empty()
	_side.visible = not narrow or not reading
	_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL if narrow else Control.SIZE_FILL
	_sheet.visible = not narrow or reading
	_article.visible = reading
	_placeholder.visible = not reading
	_back.visible = narrow
