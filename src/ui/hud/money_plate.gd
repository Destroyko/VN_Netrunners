class_name MoneyPlate
extends PanelContainer
## Деньги на счету — плашка в начале ряда значков, одной с ними высоты (docs/gameplay/locations.md,
## «Интерфейс комнаты»). Только читает `GameState` и слушает шину.

const FONT_SIZE: int = 18

var _label: Label


func _init() -> void:
	name = "MoneyPlate"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_label = Label.new()
	_label.name = "Money"
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_font_override("font", GameTheme.font("heading"))
	_label.add_theme_color_override("font_color", DialogueSkin.color("text"))
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)


func _ready() -> void:
	EventBus.money_changed.connect(func(_now: int, _delta: int) -> void: refresh())
	refresh()


func refresh() -> void:
	_label.text = Money.text(GameState.money)


## `height` — высота значка, `unit` — во сколько раз экран больше 1280×720.
func fit(unit: float, height: float) -> void:
	add_theme_stylebox_override("panel", DialogueSkin.plate_box(unit))
	custom_minimum_size.y = height
	_label.add_theme_font_size_override("font_size", roundi(FONT_SIZE * unit))


# --- Для тестов --------------------------------------------------------------------------

func money_text() -> String:
	return _label.text
