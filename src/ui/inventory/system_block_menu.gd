class_name SystemBlockMenu
extends Control
## Меню системного блока у курсора: питание, USB, детали (docs/gameplay/inventory.md). Клик мимо меню
## и Esc закрывают его. Питание — `PcSwitch`, гнездо USB открывает `InventoryOverlay`.

signal usb_requested

const WIDTH: float = 200.0
const ROW_HEIGHT: float = 38.0
const GLYPH: float = 22.0
const TEXT_SIZE: int = 15
const NOTE_SIZE: int = 12
const STUB_ALPHA: float = 0.4

var _box: PanelContainer
var _rows: VBoxContainer


func _init() -> void:
	name = "SystemBlockMenu"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_box = PanelContainer.new()
	_box.name = "Box"
	add_child(_box)


## Открыть у точки `at`; у края экрана меню сдвигается, чтобы поместиться целиком.
func open_at(at: Vector2, unit: float) -> void:
	for child: Node in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	_box.add_theme_stylebox_override("panel", DialogueSkin.floating_box(roundf(7 * unit)))
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", roundi(3 * unit))
	_box.add_child(_rows)
	var on: bool = PcSwitch.is_running()
	_row("Power", "power", Loc.t("Выключить") if on else Loc.t("Включить"), "", unit).pressed.connect(func() -> void:
		close()
		if on:
			PcSwitch.turn_off()
		else:
			PcSwitch.turn_on())
	var plugged: Dictionary = Room.inserted()
	_row("Usb", "usb", "USB", Loc.t("пусто") if plugged.is_empty() else Inventory.label_of(plugged), unit).pressed.connect(func() -> void:
		close()
		usb_requested.emit())
	# Замена деталей — вместе с железом в магазине (docs/gameplay/inventory.md, «Детали ПК»).
	var parts: Button = _row("Parts", "chip", Loc.t("Детали"), "", unit)
	parts.disabled = true
	parts.modulate.a = STUB_ALPHA
	parts.tooltip_text = Loc.t("Пока недоступно")
	visible = true
	_box.reset_size()
	_box.position = at.clamp(Vector2.ZERO, (get_viewport_rect().size - _box.get_combined_minimum_size()).max(Vector2.ZERO)).round()


func close() -> void:
	visible = false


func row(row_name: String) -> Button:
	return _rows.get_node(row_name) as Button


func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.pressed:
		accept_event()
		close()


func _row(row_name: String, icon: String, text: String, note: String, unit: float) -> Button:
	var button := Button.new()
	button.name = row_name
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = (Vector2(WIDTH, ROW_HEIGHT) * unit).round()
	DialogueSkin.style_menu_row(button)
	var line := HBoxContainer.new()
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 10 * unit
	line.offset_right = -10 * unit
	line.add_theme_constant_override("separation", roundi(11 * unit))
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(line)
	var glyph := TextureRect.new()
	glyph.texture = GameTheme.glyph(icon, GameTheme.DEFAULT_ID)
	glyph.custom_minimum_size = Vector2(GLYPH, GLYPH) * unit
	glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(glyph)
	var title := Label.new()
	title.name = "Title"
	title.text = text
	title.add_theme_font_size_override("font_size", roundi(TEXT_SIZE * unit))
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(title)
	var side := Label.new()
	side.name = "Note"
	side.text = note
	side.theme_type_variation = "DimLabel"
	side.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	side.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	side.add_theme_font_size_override("font_size", roundi(NOTE_SIZE * unit))
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(side)
	_rows.add_child(button)
	return button
