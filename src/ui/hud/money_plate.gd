class_name MoneyPlate
extends PanelContainer
## Деньги на счету — своя плашка под значками справа вверху (docs/gameplay/locations.md, «Интерфейс
## комнаты»). Под открытым телефоном её прячет `RoomHud`: там сумма видна в строке самого телефона.
## Только читает `GameState` и слушает шину.

const FONT_SIZE: int = 18

var _label: Label
var _side: float = 0.0


func _init() -> void:
	name = "MoneyPlate"
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = Loc.t("Деньги на счету")
	_label = Label.new()
	_label.name = "Money"
	_label.add_theme_font_override("font", GameTheme.font("heading"))
	_label.add_theme_color_override("font_color", DialogueSkin.color("text"))
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN


func _ready() -> void:
	EventBus.money_changed.connect(func(_now: int, _delta: int) -> void: refresh())
	refresh()


func refresh() -> void:
	_label.text = Money.text(GameState.money)
	_keep_right()


## `top` и `side` — отступы от верха и правого края; возвращает, где кончается плашка.
func fit(unit: float, top: float, side: float) -> float:
	var box: StyleBoxFlat = DialogueSkin.hud_box(unit)
	box.content_margin_left = 12 * unit
	box.content_margin_right = 12 * unit
	box.content_margin_top = 3 * unit
	box.content_margin_bottom = 3 * unit
	add_theme_stylebox_override("panel", box)
	_label.add_theme_font_size_override("font_size", roundi(FONT_SIZE * unit))
	_side = side
	offset_top = top
	_keep_right()
	return top + get_combined_minimum_size().y


## Сменилась сумма — плашка растёт влево, правый край вровень со значками.
func _keep_right() -> void:
	reset_size()
	offset_left = -_side - size.x
	offset_right = -_side


# --- Для тестов --------------------------------------------------------------------------

func money_text() -> String:
	return _label.text
