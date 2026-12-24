class_name CreditsScreen
extends Control
## Титры (docs/tech/credits.md). Открываются поверх финальной сцены вместе с музыкой: сцена темнеет, появляется ночной
## город, слева на подложке меню бежит первый столбец, город по зонам гаснет; потом экран чёрный и второй столбец идёт
## по центру до тишины. Всё время — секунды трека. Кто и когда открывает титры, экран не знает.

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
var _timing: Dictionary = {}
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
	_timing = _data["timing"]
	# Пока сцена под титрами видна, она же и принимает клики.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	_black = ColorRect.new()
	_black.name = "Black"
	_black.color = Color(Color.BLACK, 0.0)
	_add_full(_black)
	_beside = _column("Beside", _data["beside_city"] as Array, HORIZONTAL_ALIGNMENT_LEFT)
	_centered = _column("Centered", _data["on_black"] as Array, HORIZONTAL_ALIGNMENT_CENTER)
	_music = AudioStreamPlayer.new()
	_music.name = "Music"
	_music.bus = AppSettings.BUS_MUSIC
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
	# Долгий кадр или задержка звука — догоняем трек: погасание должно попадать в музыку.
	if _music.playing and absf(_music.get_playback_position() - _time) > 0.1:
		_time = _music.get_playback_position()
	if not _city_started and _time >= _mark("reveal").x:
		_city_started = true
		if _has_city():
			CityOutage.turn(true)
		_city.black_out(_data["order"] as Array if _has_city() else [], float(_timing["pause"]), float(_timing["first_dark"]) - _time)
	_place()
	if _time >= length():
		_finish()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _time >= _mark("dim").y:
		get_viewport().set_input_as_handled()
		_finish()


## Секунда, на которой экран полностью чёрный: столбец слева к ней уже уехал.
func black_at() -> float:
	return _mark("black").y


## Вся длина титров, секунды.
func length() -> float:
	return _mark("end").y


## Промежуток из `timing`: начало и конец.
func _mark(id: String) -> Vector2:
	var pair: Array = _timing[id]
	return Vector2(float(pair[0]), float(pair[1]))


## Доля промежутка, пройденная к этой секунде, с мягким началом и концом.
func _passed(id: String) -> float:
	return smoothstep(_mark(id).x, _mark(id).y, _time)


## Высота по содержимому: сам столбец остаётся растянутым с тех пор, как строки переносились по нулевой ширине.
func _height(column: VBoxContainer) -> float:
	return column.get_combined_minimum_size().y


func _has_city() -> bool:
	# Ночных слоёв нет — гасить нечего, титры идут на чёрном.
	return CityBackdrop.has_set(CityBackdrop.FOLDER_NIGHT)


func _finish() -> void:
	if _done:
		return
	_done = true
	_music.stop()
	finished.emit()


func _place() -> void:
	modulate.a = _passed("dim")
	# Прозрачность у каждого слоя своя: город просвечивал бы сквозь темнеющую сцену.
	_city.visible = _time >= _mark("dim").y and _time < black_at()
	_veil.visible = _city.visible
	mouse_filter = Control.MOUSE_FILTER_STOP if _time >= _mark("dim").y else Control.MOUSE_FILTER_IGNORE
	# Столбец слева выходит снизу вместе с городом и уезжает ровно к чёрному экрану.
	_beside.position.y = remap(maxf(_time, _mark("reveal").x), _mark("reveal").x, black_at(), size.y, -_height(_beside))
	# Второй выходит снизу на чёрном и останавливается последним блоком посередине.
	var last: Control = _centered.get_child(-1) as Control
	var stop: float = (size.y - last.size.y) * 0.5 - last.position.y
	_centered.position.y = remap(clampf(_time, black_at(), float(_timing["stop"])), black_at(), float(_timing["stop"]), size.y, stop)
	_centered.modulate.a = 1.0 - _passed("end")
	_black.color.a = 1.0 - _passed("reveal") + _passed("black")
	# За чёрным экраном город рисовать незачем.
	if _time >= black_at() and _city.animated:
		_city.animated = false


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
