class_name SceneCard
extends PanelContainer
## Карточка сцены, как в визуальных новеллах, сверху вниз: значок и слово фазы суток, крупное время с датой
## и деньги; место — своей строкой; полоски бодрости и голода. На экране всегда, кроме разговоров: прячет и
## возвращает её `RoomHud` вместе с остальным интерфейсом (разработчик, 22.12.2026).
##
## Правил здесь нет: фаза — `Clock.time_of_day()`, место — из данных локации.

## Ширина постоянная: карточка не прыгает от времени, суммы и названия места.
const WIDTH: float = 310.0
const PHASE_WIDTH: float = 58.0
const ICON_SIZE: float = 42.0
## Фаза суток → слово и значок (`assets/_source/icons/glyphs/time_*.svg`).
const PHASES: Dictionary = {
	"morning": {"word": "Утро", "icon": "time_morning"},
	"day": {"word": "День", "icon": "time_day"},
	"evening": {"word": "Вечер", "icon": "time_evening"},
	"night": {"word": "Ночь", "icon": "time_night"},
}
const PHASE_FONT_SIZE: int = 15
const TIME_FONT_SIZE: int = 34
const DATE_FONT_SIZE: int = 16
const PLACE_FONT_SIZE: int = 22

var vitals: VitalsRow
var _rows: VBoxContainer
var _head: HBoxContainer
var _phase_box: VBoxContainer
var _clock_box: VBoxContainer
var _icon: TextureRect
var _phase_word: Label
var _time: Label
var _date: Label
var _line: ColorRect
var _place: Label
var _phase: String = ""


func _init() -> void:
	name = "SceneCard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows = VBoxContainer.new()
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rows)
	_head = HBoxContainer.new()
	_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.add_child(_head)
	_phase_box = _column()
	_icon = TextureRect.new()
	_icon.name = "Icon"
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_phase_box.add_child(_icon)
	_phase_word = _label("Phase", "text", _phase_box)
	_phase_word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clock_box = _column()
	_clock_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_time = _label("Clock", "text", _clock_box)
	_time.add_theme_font_override("font", GameTheme.font("heading"))
	_date = _label("Date", "text_dim", _clock_box)
	vitals = VitalsRow.new()
	vitals.money.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_head.add_child(vitals.money)
	_line = ColorRect.new()
	_line.color = DialogueSkin.color("border")
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.add_child(_line)
	_place = _label("Title", "text", _rows)
	_place.add_theme_font_override("font", GameTheme.font("heading"))
	# Название длиннее строки переносится, карточка растёт вниз.
	_place.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rows.add_child(vitals)
	# Сам контейнер только растёт: после длинного названия карточку надо сжать обратно.
	minimum_size_changed.connect(func() -> void: reset_size.call_deferred())
	fit(1.0)


func _column() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_head.add_child(box)
	return box


func _label(node_name: String, tone: String, parent: Control) -> Label:
	var label := Label.new()
	label.name = node_name
	label.add_theme_color_override("font_color", DialogueSkin.color(tone))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


## Размеры под экран: `unit` — во сколько раз экран больше 1280×720.
func fit(unit: float) -> void:
	add_theme_stylebox_override("panel", DialogueSkin.hud_box(unit))
	custom_minimum_size.x = roundf(WIDTH * unit)
	_rows.add_theme_constant_override("separation", roundi(6 * unit))
	_head.add_theme_constant_override("separation", roundi(14 * unit))
	_phase_box.add_theme_constant_override("separation", 0)
	_phase_box.custom_minimum_size.x = roundf(PHASE_WIDTH * unit)
	_clock_box.add_theme_constant_override("separation", roundi(-4 * unit))
	_icon.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE) * unit
	_line.custom_minimum_size.y = maxf(1.0, roundf(unit))
	_phase_word.add_theme_font_size_override("font_size", roundi(PHASE_FONT_SIZE * unit))
	_time.add_theme_font_size_override("font_size", roundi(TIME_FONT_SIZE * unit))
	_date.add_theme_font_size_override("font_size", roundi(DATE_FONT_SIZE * unit))
	_place.add_theme_constant_override("line_spacing", roundi(-5 * unit))
	_place.add_theme_font_size_override("font_size", roundi(PLACE_FONT_SIZE * unit))
	vitals.fit(unit)
	reset_size()


## Пришли в место: обновить текст.
func show_place(place: String) -> void:
	_place.text = place
	refresh_time()


## Обновить фазу и время.
func refresh_time() -> void:
	var phase: String = Clock.time_of_day()
	var info: Dictionary = PHASES.get(phase, PHASES["day"]) as Dictionary
	_phase_word.text = Loc.t(str(info["word"]))
	_time.text = "%02d:%02d" % [Clock.hour(), Clock.minute_of_hour()]
	_date.text = Clock.format_date()
	if phase != _phase:
		_icon.texture = GameTheme.glyph(str(info["icon"]), GameTheme.DEFAULT_ID)
		_phase = phase


# --- Для тестов --------------------------------------------------------------------------

func time_text() -> String:
	return "%s · %s %s" % [_phase_word.text, _date.text, _time.text]


func place_text() -> String:
	return _place.text


func phase() -> String:
	return _phase
