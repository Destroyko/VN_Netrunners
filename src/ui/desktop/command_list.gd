class_name CommandList
extends ScrollContainer
## Статья «Команды терминала» в справочнике (docs/gameplay/notebook.md): группы с подзаголовками, у каждой
## команды — как набирать, что делает и пример. К нужной строке список прокручивается и подсвечивает её.

signal link_pressed(id: String)

const GROUP_FONT: int = 18
## Сколько списка видно над подсвеченной строкой.
const CONTEXT: float = 40.0

var _theme_id: String = ""
var _column: VBoxContainer
var _lit: String = ""
## Высота строк с переносами известна только после раскладки: прокрутка ждёт эти кадры.
var _wait: int = 0


func _init() -> void:
	name = "Commands"
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_column = VBoxContainer.new()
	_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_column.add_theme_constant_override("separation", 2)
	add_child(_column)
	set_process(false)


func fill(theme_id: String) -> void:
	_theme_id = theme_id
	_lit = ""
	for child: Node in _column.get_children():
		_column.remove_child(child)
		child.queue_free()
	for group: Dictionary in Notes.command_groups():
		var heading := Label.new()
		heading.text = str(group["title"])
		heading.add_theme_font_size_override("font_size", GROUP_FONT)
		# Подзаголовок ближе к своей группе, чем к предыдущей.
		heading.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		heading.custom_minimum_size = Vector2(0, 26 if _column.get_child_count() == 0 else 44)
		_column.add_child(heading)
		for id: String in group["commands"] as Array:
			_column.add_child(_row(Notes.definition(id)))


## Подсветить команду и прокрутить к ней; "" — снять подсветку и вернуться к началу.
func show_command(id: String) -> void:
	_lit = id
	for row: Node in _column.get_children():
		if row is PanelContainer:
			(row as PanelContainer).add_theme_stylebox_override("panel", _box(row.name == "Row_" + id))
	_wait = 2
	set_process(true)


func _process(_delta: float) -> void:
	_wait -= 1
	if _wait > 0:
		return
	set_process(false)
	var row := _column.get_node_or_null("Row_" + _lit) as Control
	if row == null:
		scroll_vertical = 0
		return
	# В низком окне отступ сверху уступает место самой строке.
	var above: float = clampf(size.y - row.size.y, 0.0, CONTEXT)
	scroll_vertical = int(maxf(row.position.y - above, 0.0))


func _row(note: Dictionary) -> PanelContainer:
	var row := PanelContainer.new()
	row.name = "Row_" + str(note["id"])
	row.add_theme_stylebox_override("panel", _box(false))
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 2)
	row.add_child(lines)
	var syntax: Label = _label(str(note["syntax"]))
	syntax.add_theme_font_override("font", GameTheme.font("mono"))
	syntax.add_theme_color_override("font_color", GameTheme.color("accent", _theme_id))
	lines.add_child(syntax)
	# Полный текст начинается с того же, что подсказка, поэтому показываем что-то одно.
	var about: String = str(note["text"]) if not str(note["text"]).is_empty() else str(note["hint"])
	var body := RichTextLabel.new()
	body.bbcode_enabled = true
	body.fit_content = true
	body.add_theme_font_override("mono_font", GameTheme.font("mono"))
	body.text = DialogueText.to_bbcode(about, "#" + GameTheme.color("accent", _theme_id).to_html(false), true)
	body.meta_clicked.connect(func(meta: Variant) -> void:
		link_pressed.emit(str(meta).trim_prefix(DialogueText.TERM_PREFIX)))
	lines.add_child(body)
	if not str(note["example"]).is_empty():
		var example: Label = _label(Loc.t("Пример: %s") % str(note["example"]))
		example.name = "Example"
		example.theme_type_variation = "DimLabel"
		lines.add_child(example)
	return row


func _label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _box(lit: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = GameTheme.color("panel_raised", _theme_id) if lit else Color.TRANSPARENT
	box.border_color = GameTheme.color("accent", _theme_id) if lit else Color.TRANSPARENT
	box.border_width_left = 3
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	return box
