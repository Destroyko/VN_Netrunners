class_name CreditsScreen
extends Control
## Титры (docs/tech/credits.md): слева на подложке меню бежит первый столбец, за ним по зонам гаснет ночной город;
## потом экран чёрный и второй столбец идёт по центру. Кто и когда открывает титры, экран не знает.

## Титры кончились или их пропустили (Esc).
signal finished

const DATA: String = "res://data/credits.json"
const ROLE_SIZE: float = 17.0
const NAME_SIZE: float = 24.0
const TITLE_SIZE: float = 44.0
const BLOCK_GAP: float = 46.0
const LINE_GAP: float = 6.0

var _data: Dictionary = {}
var _time: float = 0.0
var _done: bool = false
var _lead: float = 0.0
## Когда начинает чернеть экран и когда он чёрный полностью.
var _fade_at: float = 0.0
var _black_at: float = 0.0
var _city_started: bool = false
var _city: CityBackdrop
var _veil: TextureRect
var _black: ColorRect
var _beside: VBoxContainer
var _centered: VBoxContainer
var _music: AudioStreamPlayer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = DialogueSkin.theme()
	_data = DataLoader.load_json(DATA) as Dictionary
	var plan: Dictionary = _data["city"]
	_lead = float(plan["lead"])
	_fade_at = _lead + CityPower.length(_order(), float(plan["pause"])) + float(plan["after"])
	_black_at = _fade_at + float(plan["fade"])

	var back := ColorRect.new()
	back.color = Color.BLACK
	_add_full(back)
	# Выключатель «Анимация фона в меню» сюда не относится: здесь город — сама сцена.
	_city = CityBackdrop.create(CityBackdrop.FOLDER_NIGHT)
	_city.name = "City"
	add_child(_city)
	_veil = TextureRect.new()
	_veil.texture = MenuPanel.veil_texture(MenuPanel.VEIL_MENU)
	_veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_add_full(_veil)
	_beside = _column("Beside", _data["beside_city"] as Array, HORIZONTAL_ALIGNMENT_LEFT)
	_black = ColorRect.new()
	_black.name = "Black"
	_black.color = Color(Color.BLACK, 0.0)
	_add_full(_black)
	_centered = _column("Centered", _data["on_black"] as Array, HORIZONTAL_ALIGNMENT_CENTER)
	_music = AudioStreamPlayer.new()
	_music.name = "Music"
	add_child(_music)
	var track: String = str(_data.get("music", ""))
	if not track.is_empty() and ResourceLoader.exists(track):
		_music.stream = load(track) as AudioStream
		_music.play()
	resized.connect(_fit)
	_fit()


func _process(delta: float) -> void:
	if _done:
		return
	_time += minf(delta, 0.25)
	if not _city_started and _time >= _lead:
		_city_started = true
		_city.black_out(_order(), float((_data["city"] as Dictionary)["pause"]))
	_place()
	if _time >= length():
		_finish()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_finish()


## Секунда, на которой экран полностью чёрный: столбец слева к ней уже уехал.
func black_at() -> float:
	return _black_at


## Вся длина титров, секунды.
func length() -> float:
	return _black_at + (size.y + _height(_centered)) / speed()


## Точек в секунду. Скорость задаёт столбец у города: он должен уехать ровно к чёрному экрану. Второй бежит так же.
func speed() -> float:
	return (size.y + _height(_beside)) / _black_at


## Высота по содержимому: сам столбец остаётся растянутым с тех пор, как строки переносились по нулевой ширине.
func _height(column: VBoxContainer) -> float:
	return column.get_combined_minimum_size().y


func _order() -> Array:
	# Ночных слоёв нет — гасить нечего, титры идут на чёрном.
	return (_data["city"] as Dictionary)["order"] if CityBackdrop.has_set(CityBackdrop.FOLDER_NIGHT) else []


func _finish() -> void:
	if _done:
		return
	_done = true
	_music.stop()
	finished.emit()


func _place() -> void:
	_beside.position.y = size.y - speed() * _time
	_centered.position.y = size.y - speed() * maxf(0.0, _time - _black_at)
	_black.color.a = smoothstep(_fade_at, _black_at, _time)
	# За чёрным экраном город рисовать незачем.
	if _black.color.a >= 1.0 and _city.animated:
		_city.animated = false
		_city.hide()


func _add_full(node: Control) -> void:
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(node)
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _column(id: String, blocks: Array, align: HorizontalAlignment) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.name = id
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	for block: Dictionary in blocks:
		var box := VBoxContainer.new()
		column.add_child(box)
		if block.has("title"):
			_line(box, str(block["title"]), TITLE_SIZE, "text", align).add_theme_font_override("font", GameTheme.font("heading"))
		if block.has("role"):
			_line(box, str(block["role"]), ROLE_SIZE, "text_dim", align)
		for text: String in block.get("lines", []) as Array:
			_line(box, text, ROLE_SIZE if block.has("title") else NAME_SIZE, "text_dim" if block.has("title") else "text", align)
	return column


func _line(box: VBoxContainer, text: String, font_size: float, role: String, align: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = align
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", DialogueSkin.color(role))
	label.set_meta("font_size", font_size)
	box.add_child(label)
	return label


func _fit() -> void:
	var unit: float = RoomHud.unit_for(size)
	var width: float = roundf(MenuPanel.WIDTH * unit)
	var inset: float = roundf(MenuPanel.INSET * unit)
	_veil.anchor_right = 0.0
	_veil.offset_right = roundf(width * MenuPanel.VEIL_WIDTH)
	for column: VBoxContainer in [_beside, _centered] as Array[VBoxContainer]:
		column.add_theme_constant_override("separation", roundi(BLOCK_GAP * unit))
		for box: Node in column.get_children():
			(box as VBoxContainer).add_theme_constant_override("separation", roundi(LINE_GAP * unit))
			for label: Node in box.get_children():
				(label as Label).add_theme_font_size_override("font_size", roundi(float(label.get_meta("font_size")) * unit))
	_beside.position.x = inset
	_beside.size = Vector2(width - inset * 1.7, 0)
	_centered.size = Vector2(minf(size.x, width * 1.4), 0)
	_centered.position.x = roundf((size.x - _centered.size.x) * 0.5)
	_place()
