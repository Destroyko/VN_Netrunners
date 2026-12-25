class_name RoomHud
extends Control
## Экранный интерфейс комнаты (docs/gameplay/locations.md, «Интерфейс комнаты»): слева вверху карточка
## сцены с самочувствием, справа — деньги и значки, место и строка цели, внизу — строка сообщений. Сам не
## пропадает: прячется на время разговора и плавно возвращается, когда окно диалога ушло.
##
## Размеры растут вместе с экраном, как у окна диалога: доля экрана одна и та же на 720p, 1080p и 1440p.

const MARGIN: float = 12.0
const FADE_SECONDS: float = 0.3
const MAX_STEP: float = 1.0 / 30.0
const OUTPUT_FONT_SIZE: int = 16
## Строка сообщений — левая треть экрана: внизу по центру стоит плашка «назад».
const OUTPUT_WIDTH: float = 0.36
## Без экрана (тесты) — сразу; тест самого перехода включает анимацию.
static var animate: bool = DisplayServer.get_name() != "headless"

var card: SceneCard
var icons: HudIcons
var place: PlacePlate
var tracker: QuestTracker
var output: Label


func _init() -> void:
	name = "Hud"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	output = Label.new()
	output.name = "Output"
	output.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	output.anchor_right = OUTPUT_WIDTH
	# Своей плашки у строки нет: обводка держит её на светлом полу.
	output.add_theme_color_override("font_outline_color", DialogueSkin.color("panel"))
	output.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	output.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	output.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(output)
	card = SceneCard.new()
	add_child(card)
	tracker = QuestTracker.new()
	tracker.use_theme(DialogueSkin.THEME_ID)
	add_child(tracker)
	icons = HudIcons.new()
	icons.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	icons.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	place = PlacePlate.new()
	add_child(place)
	add_child(icons)


func _ready() -> void:
	_fit()
	get_viewport().size_changed.connect(_fit)
	# Новая игра начинается с разговора: интерфейс не должен мелькнуть перед ним.
	modulate.a = 0.0 if _should_hide() else 1.0
	visible = modulate.a > 0.0


func _process(delta: float) -> void:
	place.visible = not QuestTracker.is_covered(self)
	var target: float = 0.0 if _should_hide() else 1.0
	if modulate.a == target:
		return
	modulate.a = move_toward(modulate.a, target, minf(delta, MAX_STEP) / FADE_SECONDS) if animate else target
	visible = modulate.a > 0.0


## Идёт разговор или его окно ещё уходит: тогда же может начаться следующий — без мелькания между ними.
func _should_hide() -> bool:
	return DialogueManager.is_active() or DialogueOverlay.is_exiting()


## Во сколько раз экран больше 1280×720 — та же мера, что у окна диалога.
static func unit_for(view: Vector2) -> float:
	return maxf(1.0, minf(view.x / 1280.0, view.y / 720.0))


func _fit() -> void:
	var unit: float = unit_for(get_viewport_rect().size)
	var margin: float = roundf(MARGIN * unit)
	theme = DialogueSkin.hint_theme(unit)
	card.fit(unit)
	card.position = Vector2(margin, margin)
	icons.fit(unit)
	icons.offset_right = -margin
	icons.offset_left = -margin
	icons.offset_top = margin
	# У строки цели тема своя, подсказку от общей она не берёт.
	var tracker_theme: Theme = GameTheme.build(DialogueSkin.THEME_ID).duplicate() as Theme
	tracker_theme.merge_with(theme)
	tracker.theme = tracker_theme
	tracker.fit(unit)
	var gap: float = roundf(8.0 * unit)
	var place_end: float = place.fit(unit, margin + roundf(HudIcons.BUTTON_SIZE * unit) + gap, margin)
	tracker.place_top_right(place_end + gap, margin)
	output.add_theme_font_size_override("font_size", roundi(OUTPUT_FONT_SIZE * unit))
	output.add_theme_constant_override("outline_size", roundi(6 * unit))
	output.offset_top = -96.0 * unit
	output.offset_left = 16.0 * unit
	output.offset_right = 0.0
	output.offset_bottom = -margin
