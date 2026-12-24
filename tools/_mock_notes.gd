extends Node
## Макет окна справочника на утверждение вида (docs/gameplay/notebook.md). Тексты временные, правил игры здесь нет.
##   godot --path . res://tools/_mock_notes.tscn
## PNG в tools/out/notes_<шаг>.png.

const SECTIONS: Array[Dictionary] = [
	{"title": "Компьютер", "notes": ["Почта", "Терминал", "Файлы и папки"]},
	{"title": "Сеть", "notes": ["Удалённый компьютер", "IP-адрес"]},
	{"title": "Люди и компании", "notes": ["Протокол"]},
]
const HINTS: Dictionary = {
	"Терминал": "Окно, в котором компьютером управляют командами.",
	"Удалённый компьютер": "Чужой компьютер, к которому подключаются через терминал.",
	"Файлы и папки": "Где что лежит на компьютере и как это открыть.",
}
const FRESH: PackedStringArray = ["IP-адрес"]

var _theme_id: String


func _ready() -> void:
	get_tree().root.size = Vector2i(1920, 1080)
	DesktopWindow.animate = false
	GameStart.begin()
	GameState.set_var("pc.os", "normal")
	var desktop := (load(Screens.DESKTOP) as PackedScene).instantiate() as Desktop
	add_child(desktop)
	await get_tree().process_frame
	DialogueManager.clear()
	_theme_id = desktop.theme_id
	var icon: Button = desktop._make_icon({"id": "mail", "title": "Справочник", "color": Color.WHITE})
	icon.icon = GameTheme.desk_icon("book", _theme_id)
	desktop._icons.add_child(icon)
	Clock.set_time(3, 11 * 60 + 20)
	# Вступление новой игры гаснет не сразу.
	await get_tree().create_timer(3.0).timeout
	for step: String in ["article", "search"]:
		var window := DesktopWindow.new()
		window.app_id = "notes_" + step
		window.title = "Справочник"
		window.icon_id = "book"
		window.set_minimum(Vector2(320, 220))
		window.set_flush(true, false)
		window.body.add_child(_article_view() if step == "article" else _search_view())
		desktop.attach_window(window, Vector2(860, 540))
		window.position = (desktop._windows.size - window.size) / 2.0
		await get_tree().create_timer(0.5).timeout
		await RenderingServer.frame_post_draw
		get_tree().root.get_texture().get_image().save_png("res://tools/out/notes_%s.png" % step)
		window.close()
		await get_tree().process_frame
	get_tree().quit()


func _article_view() -> Control:
	var side: VBoxContainer = _column()
	for section: Dictionary in SECTIONS:
		side.add_child(_section(str(section["title"])))
		for title: String in section["notes"]:
			side.add_child(_row(title, "", title == "Удалённый компьютер"))
	return _split("", side)


func _search_view() -> Control:
	var side: VBoxContainer = _column()
	for title: String in ["Терминал", "Удалённый компьютер"]:
		side.add_child(_row(title, str(HINTS[title]), title == "Удалённый компьютер"))
	return _split("терминал", side)


func _split(query: String, list: VBoxContainer) -> Control:
	var rows := VBoxContainer.new()
	rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 0)
	var bar := PanelContainer.new()
	var bar_box := StyleBoxFlat.new()
	bar_box.bg_color = GameTheme.color("chrome", _theme_id)
	bar_box.border_color = GameTheme.color("border", _theme_id)
	bar_box.border_width_bottom = 1
	bar_box.set_content_margin_all(10)
	bar.add_theme_stylebox_override("panel", bar_box)
	rows.add_child(bar)
	var search := LineEdit.new()
	search.placeholder_text = "Поиск по справочнику"
	search.text = query
	search.clear_button_enabled = true
	search.custom_minimum_size = Vector2(0, 34)
	bar.add_child(search)

	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 0)
	rows.add_child(split)
	var side := PanelContainer.new()
	side.theme_type_variation = "SidePanel"
	side.custom_minimum_size = Vector2(250, 0)
	side.add_child(list)
	split.add_child(side)
	var sheet := PanelContainer.new()
	sheet.theme_type_variation = "ReaderPanel"
	sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(sheet)
	sheet.add_child(_article())
	return rows


func _article() -> Control:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 6)
	page.add_child(_label("Сеть", "SmallLabel"))
	page.add_child(_label("Удалённый компьютер", "HeaderLabel"))
	page.add_child(_label(str(HINTS["Удалённый компьютер"]), "DimLabel"))
	page.add_child(HSeparator.new())
	var body := RichTextLabel.new()
	body.bbcode_enabled = true
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_font_override("mono_font", GameTheme.font("mono"))
	body.add_theme_constant_override("line_separation", 4)
	var link: String = "[color=#%s][u]%%s[/u][/color]" % GameTheme.color("accent", _theme_id).to_html(false)
	body.text = ("Чтобы подключиться, откройте %s и введите команду с адресом:\n\n" % (link % "терминал")
		+ "    [code]connect 10.0.0.7[/code]\n\n"
		+ "Откроется окно с рабочим столом другого компьютера. Если он попросит пароль, введите его и нажмите Enter.\n\n"
		+ "Папки на нём устроены так же, как на вашем: %s.\n\n" % (link % "файлы и папки")
		+ "Чтобы отключиться, закройте это окно или введите [code]dc[/code].")
	page.add_child(body)
	return page


func _column() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	return box


func _section(title: String) -> Control:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 4)
	margin.add_child(_label(title, "SectionLabel"))
	return margin


func _row(title: String, hint: String, chosen: bool) -> Button:
	var row := Button.new()
	row.theme_type_variation = "RowButton"
	row.toggle_mode = true
	row.set_pressed_no_signal(chosen)
	row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.custom_minimum_size = Vector2(0, 54 if not hint.is_empty() else 36)
	var text := VBoxContainer.new()
	text.set_anchors_preset(Control.PRESET_FULL_RECT)
	text.offset_left = 14
	text.offset_right = -10
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.add_theme_constant_override("separation", 0)
	row.add_child(text)
	var line := HBoxContainer.new()
	text.add_child(line)
	var name_label: Label = _label(title, "")
	name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(name_label)
	if FRESH.has(title):
		line.add_child(_label("новое", "TodayLabel"))
	if not hint.is_empty():
		var small: Label = _label(hint, "SmallLabel")
		small.autowrap_mode = TextServer.AUTOWRAP_OFF
		small.clip_text = true
		small.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		text.add_child(small)
	return row


func _label(text: String, variation: String) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = variation
	if variation != "TodayLabel" and variation != "SectionLabel":
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label
