class_name SceneCard
extends PanelContainer
## Карточка сцены, как в визуальных новеллах: слева вверху значок времени суток, фаза и время,
## под ними — где герой и деньги, ниже во всю ширину полоски бодрости и голода. На экране всегда, кроме разговоров: прячет и
## возвращает её `RoomHud` вместе с остальным интерфейсом (разработчик, 22.12.2026).
##
## Правил здесь нет: фаза — `Clock.time_of_day()`, место — из данных локации.

const ICON_SIZE: float = 36.0
## Фаза суток → слово и значок (`assets/_source/icons/glyphs/time_*.svg`).
const PHASES: Dictionary = {
	"morning": {"word": "Утро", "icon": "time_morning"},
	"day": {"word": "День", "icon": "time_day"},
	"evening": {"word": "Вечер", "icon": "time_evening"},
	"night": {"word": "Ночь", "icon": "time_night"},
}
const TIME_FONT_SIZE: int = 16
const PLACE_FONT_SIZE: int = 20

var vitals: VitalsRow
var _rows: VBoxContainer
var _row: HBoxContainer
var _place_row: HBoxContainer
var _column: VBoxContainer
var _icon: TextureRect
var _time: Label
var _place: Label
var _phase: String = ""


func _init() -> void:
	name = "SceneCard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	_row = row
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows = VBoxContainer.new()
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rows)
	_rows.add_child(row)
	_icon = TextureRect.new()
	_icon.name = "Icon"
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_icon)
	var column := VBoxContainer.new()
	_column = column
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(column)
	_time = Label.new()
	_time.name = "Clock"
	_time.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_time)
	_place = Label.new()
	_place.name = "Title"
	_place.add_theme_font_override("font", GameTheme.font("heading"))
	_place.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_place_row = HBoxContainer.new()
	_place_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_place_row)
	_place_row.add_child(_place)
	vitals = VitalsRow.new()
	_place_row.add_child(vitals.money)
	_rows.add_child(vitals)
	_time.add_theme_color_override("font_color", DialogueSkin.color("text_dim"))
	_place.add_theme_color_override("font_color", DialogueSkin.color("text"))
	fit(1.0)


## Размеры под экран: `unit` — во сколько раз экран больше 1280×720.
func fit(unit: float) -> void:
	add_theme_stylebox_override("panel", DialogueSkin.hud_box(unit))
	_rows.add_theme_constant_override("separation", roundi(6 * unit))
	_place_row.add_theme_constant_override("separation", roundi(16 * unit))
	_row.add_theme_constant_override("separation", roundi(12 * unit))
	_column.add_theme_constant_override("separation", roundi(2 * unit))
	_icon.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE) * unit
	_time.add_theme_font_size_override("font_size", roundi(TIME_FONT_SIZE * unit))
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
	_time.text = "%s · %s" % [Loc.t(str(info["word"])), Clock.format_now()]
	if phase != _phase:
		_icon.texture = GameTheme.glyph(str(info["icon"]), GameTheme.DEFAULT_ID)
		_phase = phase


# --- Для тестов --------------------------------------------------------------------------

func time_text() -> String:
	return _time.text


func place_text() -> String:
	return _place.text


func phase() -> String:
	return _phase
