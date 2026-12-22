class_name VitalsRow
extends VBoxContainer
## Самочувствие в карточке сцены: бодрость и голод, каждая полоска своей строкой во всю ширину карточки
## (docs/gameplay/locations.md, «Интерфейс комнаты»). Точное число — во всплывающей подсказке.
## Деньги считает тоже он, но надпись `money` карточка ставит в верхнюю строку, справа от времени.
## Только читает `Needs` и `GameState` и слушает шину.
##
## Голод до ворот `gate.hunger` — заглушка: шкала стоит на месте. Убрать её — `hud.show_hunger` в balance.json.

## Ширину полоске даёт карточка, здесь только высота.
const BAR_HEIGHT: float = 10.0
const ICON_SIZE: float = 18.0
const MONEY_FONT_SIZE: int = 18

var money: Label
var _energy: ProgressBar
var _hunger: ProgressBar
var _icons: Array[TextureRect] = []


func _init() -> void:
	name = "Vitals"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_energy = _bar("Energy", "energy", DialogueSkin.color("ok"))
	_hunger = _bar("Hunger", "food", DialogueSkin.color("warn"))
	money = Label.new()
	money.name = "Money"
	money.add_theme_font_override("font", GameTheme.font("heading"))
	money.add_theme_color_override("font_color", DialogueSkin.color("text"))
	money.tooltip_text = Loc.t("Деньги на счету")
	money.mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	EventBus.time_advanced.connect(func(_m: int, _p: int) -> void: refresh())
	EventBus.needs_changed.connect(refresh)
	EventBus.money_changed.connect(func(_now: int, _delta: int) -> void: refresh())
	EventBus.flag_changed.connect(func(flag: String, _value: bool) -> void:
		if flag == Gates.HUNGER:
			refresh())
	refresh()


func refresh() -> void:
	_energy.max_value = Needs.energy_max()
	_energy.value = Needs.energy()
	_tip(_energy, Loc.t("Бодрость: %d / %d") % [int(Needs.energy()), int(Needs.energy_max())])
	(_hunger.get_parent() as Control).visible = hunger_shown()
	_hunger.max_value = Needs.satiety_max()
	_hunger.value = Needs.satiety()
	_tip(_hunger, Loc.t("Сытость: %d / %d") % [int(Needs.satiety()), int(Needs.satiety_max())])
	money.text = Money.text(GameState.money)


static func hunger_shown() -> bool:
	var hud: Dictionary = DataLoader.balance().get("hud", {}) as Dictionary
	return Gates.is_open(Gates.HUNGER) or bool(hud.get("show_hunger", false))


## Размеры под экран: `unit` — во сколько раз экран больше 1280×720.
func fit(unit: float) -> void:
	add_theme_constant_override("separation", roundi(3 * unit))
	for icon: TextureRect in _icons:
		icon.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE) * unit
		(icon.get_parent() as Control).add_theme_constant_override("separation", roundi(8 * unit))
	for bar: ProgressBar in [_energy, _hunger]:
		bar.custom_minimum_size = Vector2(0, roundf(BAR_HEIGHT * unit))
	money.add_theme_font_size_override("font_size", roundi(MONEY_FONT_SIZE * unit))


## Подсказка — на всей паре «значок и полоска»: сама полоска тонкая, мышью в неё не попасть.
func _tip(bar: ProgressBar, text: String) -> void:
	(bar.get_parent() as Control).tooltip_text = text


func _bar(node_name: String, glyph: String, color: Color) -> ProgressBar:
	var box := HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(box)
	var icon := TextureRect.new()
	icon.texture = GameTheme.glyph(glyph, GameTheme.DEFAULT_ID)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(icon)
	_icons.append(icon)
	var bar := ProgressBar.new()
	bar.name = node_name
	bar.show_percentage = false
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	bar.add_theme_stylebox_override("fill", fill)
	var back := StyleBoxFlat.new()
	back.bg_color = DialogueSkin.color("border")
	bar.add_theme_stylebox_override("background", back)
	box.add_child(bar)
	return bar


# --- Для тестов --------------------------------------------------------------------------

func energy_value() -> float:
	return _energy.value


func bar_width() -> float:
	return _energy.size.x


func hunger_visible() -> bool:
	return (_hunger.get_parent() as Control).visible


func money_text() -> String:
	return money.text
