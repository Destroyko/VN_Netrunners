extends CanvasLayer
## Подсказки слева: «Получено: …», «Потеряно: …» — когда вещь герою дал или забрал сюжет, и
## «Энергия +5» — когда вещь изменила показатель героя (docs/gameplay/inventory.md, «Подсказки о вещах»),
## и короткие подсказки сюжета вроде «Новая локация» (эффект `notice`). Видны и в разговоре: вещи чаще всего отдают в нём.
## Несколько вещей показываются по очереди, новая строка снизу сдвигает прежние вверх.
##
## Правил здесь нет: что считать получением, решает `Inventory` (`give` / `take`); покупки и перекладывание
## этих событий не шлют.

## Выше окна диалога (50).
const LAYER: int = 55
## Вместе с появлением и уходом — 2,8 с (разработчик, 22.12.2026: 2,5–3).
const SECONDS: float = 2.3
## Пауза между строками: каждую успевают заметить.
const STEP_SECONDS: float = 0.7
const SLIDE_SECONDS: float = 0.25
const MAX_SHOWN: int = 5
const MARGIN: float = 12.0
## Низ стопки — доля высоты экрана: выше имени в окне диалога, ниже карточки сцены.
const BOTTOM: float = 0.62
## До столбика вариантов ответа в диалоге, для экрана 1280×720.
const MAX_WIDTH: float = 296.0
const FONT_SIZE: int = 16
const GLYPH_SIZE: float = 18.0
const GAP: float = 6.0
## Показатели: название и значок. Новый показатель — строка здесь и сигнал `stat_changed`.
const STATS: Dictionary = {
	"energy": {"title": "Энергия", "icon": "energy"},
	"satiety": {"title": "Сытость", "icon": "food"},
}
## Подсказки сюжета: текст и значок. Набор id — `Effects.NOTICES`.
const NOTICES: Dictionary = {
	"new_location": {"title": "Новая локация", "icon": "citymap"},
}

## Без экрана (тесты) — без движения.
static var animate: bool = DisplayServer.get_name() != "headless"

var _stack: VBoxContainer
## Ждут показа: вещь {kind, gained, count} показатель {stat, amount} или подсказка сюжета {notice}.
var _queue: Array[Dictionary] = []
var _wait: float = 0.0


func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_stack = VBoxContainer.new()
	_stack.name = "Stack"
	_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stack.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_stack.add_theme_constant_override("separation", 0)
	add_child(_stack)
	EventBus.item_gained.connect(func(kind: String) -> void: _add(kind, true))
	EventBus.item_lost.connect(func(kind: String) -> void: _add(kind, false))
	EventBus.stat_changed.connect(_add_stat)
	EventBus.notice_requested.connect(_add_notice)
	EventBus.game_loaded.connect(func(_slot: String) -> void: clear())
	EventBus.game_started.connect(clear)


## Одинаковые вещи, пока ждут показа, — одной строкой с количеством.
func _add(kind: String, gained: bool) -> void:
	for item: Dictionary in _queue:
		if item.get("kind", "") == kind and item["gained"] == gained:
			item["count"] = int(item["count"]) + 1
			return
	_queue.append({"kind": kind, "gained": gained, "count": 1})


## Один и тот же показатель, пока ждёт показа, — одной строкой с суммой.
func _add_stat(stat: String, amount: int) -> void:
	if not STATS.has(stat):
		push_error("ItemNotices: неизвестный показатель '%s'" % stat)
		return
	for item: Dictionary in _queue:
		if item.get("stat", "") == stat:
			item["amount"] = int(item["amount"]) + amount
			return
	_queue.append({"stat": stat, "amount": amount})


## Одна и та же подсказка, пока ждёт показа, не повторяется.
func _add_notice(id: String) -> void:
	if not _queue.any(func(item: Dictionary) -> bool: return item.get("notice", "") == id):
		_queue.append({"notice": id})


func _process(delta: float) -> void:
	_wait = maxf(0.0, _wait - delta)
	if _queue.is_empty() or _wait > 0.0:
		return
	_wait = STEP_SECONDS
	_show(_queue.pop_front() as Dictionary)


func clear() -> void:
	_queue.clear()
	_wait = 0.0
	for row: Node in _stack.get_children():
		_stack.remove_child(row)
		row.queue_free()


static func text_of(item: Dictionary) -> String:
	if item.has("notice"):
		return Loc.t(str((NOTICES[item["notice"]] as Dictionary)["title"]))
	if item.has("stat"):
		return "%s %+d" % [Loc.t(str((STATS[item["stat"]] as Dictionary)["title"])), int(item["amount"])]
	var title: String = Inventory.name_of(str(item["kind"]))
	if int(item["count"]) > 1:
		title += " ×%d" % int(item["count"])
	return (Loc.t("Получено: %s") if bool(item["gained"]) else Loc.t("Потеряно: %s")) % title


static func icon_of(item: Dictionary) -> String:
	if item.has("notice"):
		return str((NOTICES[item["notice"]] as Dictionary)["icon"])
	return str((STATS[item["stat"]] as Dictionary)["icon"]) if item.has("stat") else "inventory"


func _show(item: Dictionary) -> void:
	var view: Vector2 = get_viewport().get_visible_rect().size
	var unit: float = RoomHud.unit_for(view)
	# Низ на месте: верх и низ в одной точке, стопка растёт вверх.
	_stack.offset_left = roundf(MARGIN * unit)
	_stack.offset_right = _stack.offset_left
	_stack.offset_top = roundf(view.y * BOTTOM)
	_stack.offset_bottom = _stack.offset_top
	while _stack.get_child_count() >= MAX_SHOWN:
		var oldest: Node = _stack.get_child(0)
		_stack.remove_child(oldest)
		oldest.queue_free()
	var plate: PanelContainer = _plate(text_of(item), icon_of(item), unit)
	# Обёртка растёт от нуля до высоты плашки — так прежние строки плавно уезжают вверх.
	var row := Control.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(plate)
	_stack.add_child(row)
	var height: float = plate.get_combined_minimum_size().y + roundf(GAP * unit)
	var tween: Tween = row.create_tween()
	if animate:
		row.modulate.a = 0.0
		tween.tween_property(row, "custom_minimum_size:y", height, SLIDE_SECONDS).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tween.parallel().tween_property(row, "modulate:a", 1.0, SLIDE_SECONDS)
	else:
		row.custom_minimum_size.y = height
	tween.tween_interval(SECONDS)
	tween.tween_property(row, "modulate:a", 0.0, SLIDE_SECONDS)
	tween.tween_callback(row.queue_free)


func _plate(text: String, icon: String, unit: float) -> PanelContainer:
	var plate := PanelContainer.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_theme_stylebox_override("panel", DialogueSkin.plate_box(unit))
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", roundi(8 * unit))
	plate.add_child(line)
	var glyph := TextureRect.new()
	glyph.texture = GameTheme.glyph(icon, GameTheme.DEFAULT_ID)
	glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	glyph.custom_minimum_size = Vector2(GLYPH_SIZE, GLYPH_SIZE) * unit
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(glyph)
	var label := Label.new()
	label.name = "Text"
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", DialogueSkin.color("text"))
	label.add_theme_font_size_override("font_size", roundi(FONT_SIZE * unit))
	line.add_child(label)
	# Длинное название обрезается многоточием: правее в разговоре стоят варианты ответа.
	var limit: float = MAX_WIDTH * unit
	if plate.get_combined_minimum_size().x > limit:
		var rest: float = plate.get_combined_minimum_size().x - label.get_combined_minimum_size().x
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.custom_minimum_size.x = limit - rest
	return plate


# --- Для тестов --------------------------------------------------------------------------

func shown_texts() -> PackedStringArray:
	var result: PackedStringArray = []
	for row: Node in _stack.get_children():
		if not row.is_queued_for_deletion():
			result.append((row.find_child("Text", true, false) as Label).text)
	return result


func stack_rect() -> Rect2:
	return _stack.get_global_rect()
