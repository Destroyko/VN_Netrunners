class_name TimeSkip
extends CenterContainer
## Экран промотки времени (docs/gameplay/time.md, «Экран промотки»): на чёрном значок фазы суток, бегущие часы и под
## ними полоска энергии с числом. Один на сон, ожидание и дела, которые занимают часы. Пропустить нельзя
## (разработчик, 24.12.2026).
##
## Правил здесь нет. Что сейчас на часах и сколько сил, говорит `step`: сон и ожидание проматывают настоящие минуты
## (`RestSession`), диалог называет «было» и «стало» (`between`). Темноту и ввод держит `ScreenVeil` или окно диалога.
## Длительности — `balance.json`, `rest.sleep_screen`.

## Часы проявляются, бегут (сколько — зависит от числа часов), стоят на последней минуте, гаснут.
const APPEAR_SECONDS: float = 0.22
const STAY_SECONDS: float = 0.6
const VANISH_SECONDS: float = 0.18
## Темнота ещё держится после промотки: телефон с будильником успевает уехать.
const HOLD_SECONDS: float = 0.4
const ICON_SIZE: float = 52.0
const TIME_FONT_SIZE: int = 72
const DATE_FONT_SIZE: int = 20
const VITAL_FONT_SIZE: int = 18
const VITAL_ICON_SIZE: float = 22.0
const VITAL_SIZE: Vector2 = Vector2(240, 10)
const VITAL_NUMBER_WIDTH: float = 40.0

var _minutes: int
var _run: float
## step(минут от начала) → {total, energy, satiety, stopped, hurry}.
var _step: Callable
var _passed: float = 0.0
## Когда показ кончится; -1 — часы ещё бегут.
var _end_at: float = -1.0
var _icon: TextureRect
var _time: Label
var _date: Label
var _energy: ProgressBar
var _satiety: ProgressBar
var _numbers: Dictionary = {}
var _phase: String = ""


## Герой ложится до `alarm` (минуты от начала суток). Сюжет может не пустить — тогда мысль героя и
## false. `woke` зовётся ещё в темноте, сразу после сна.
static func fall_asleep(tree: SceneTree, alarm: int, woke: Callable = Callable()) -> bool:
	var allowed: Dictionary = StoryEngine.attempt("attempt.sleep")
	if not bool(allowed["ok"]):
		if not str(allowed["text"]).is_empty():
			EventBus.hero_thought.emit(str(allowed["text"]))
		return false
	return _cover(tree, Rest.sleeping(alarm), woke)


## Герой ждёт до `alarm`; `sitting` — на скамейке.
static func wait(tree: SceneTree, alarm: int, sitting: bool, done: Callable = Callable()) -> bool:
	return _cover(tree, Rest.waiting(alarm, sitting), done)


static func _cover(tree: SceneTree, session: RestSession, done: Callable) -> bool:
	var finish := func() -> void:
		session.begin()
		session.run_all()
		session.finish()
		if done.is_valid():
			done.call()
	return ScreenVeil.cover(tree, seconds_of("fade_out"), finish, HOLD_SECONDS, seconds_of("fade_in"),
		func() -> TimeSkip: return of_session(session))


static func of_session(session: RestSession) -> TimeSkip:
	session.begin()
	return TimeSkip.new(session.minutes, func(minute: int) -> Dictionary:
		var goes: bool = session.step_to(minute)
		# Начался разговор: он уже на экране, часы под ним не нужны.
		return now().merged({"stopped": not goes, "hurry": DialogueManager.is_active()}))


## Минуты уже прошли, показать дорогу от `from` до `to` (оба — `now()`).
static func between(from: Dictionary, to: Dictionary) -> TimeSkip:
	var minutes: int = int(to["total"]) - int(from["total"])
	return TimeSkip.new(minutes, func(minute: int) -> Dictionary:
		var share: float = float(minute) / maxi(1, minutes)
		return {
			"total": int(from["total"]) + minute,
			"energy": lerpf(float(from["energy"]), float(to["energy"]), share),
			"satiety": lerpf(float(from["satiety"]), float(to["satiety"]), share),
			"stopped": minute >= minutes,
		})


static func now() -> Dictionary:
	return {"total": Clock.total_minutes(), "energy": Needs.energy(), "satiety": Needs.satiety()}


static func seconds_of(part: String) -> float:
	var rest: Dictionary = DataLoader.balance().get("rest", {}) as Dictionary
	return maxf(0.01, float((rest.get("sleep_screen", {}) as Dictionary).get(part, 0.6)))


## Сколько секунд бегут часы: скорость одна на любую промотку, но короткая успевает прочитаться.
static func run_seconds(minutes: int) -> float:
	return maxf(seconds_of("min_run"), minutes / 60.0 * seconds_of("seconds_per_hour"))


func _init(minutes: int, step: Callable) -> void:
	name = "TimeSkip"
	_minutes = minutes
	_run = run_seconds(minutes)
	_step = step
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 0.0
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rows)
	_icon = _glyph("", rows)
	_time = _label("text", rows)
	_time.add_theme_font_override("font", GameTheme.font("heading"))
	_date = _label("text_dim", rows)
	_energy = _vital("Energy", "energy", "ok", rows)
	_satiety = _vital("Satiety", "food", "warn", rows)
	# Пока голода в игре нет, шкала стоит на месте и только сбивала бы с толку.
	(_satiety.get_parent() as Control).visible = Gates.is_open(Gates.HUNGER)
	_draw_moment(_step.call(0) as Dictionary)


func _ready() -> void:
	var unit: float = RoomHud.unit_for(get_viewport_rect().size)
	theme = GameTheme.build(DialogueSkin.THEME_ID)
	_icon.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE) * unit
	_time.add_theme_font_size_override("font_size", roundi(TIME_FONT_SIZE * unit))
	_date.add_theme_font_size_override("font_size", roundi(DATE_FONT_SIZE * unit))
	for bar: ProgressBar in [_energy, _satiety]:
		bar.custom_minimum_size = VITAL_SIZE * unit
		var row: HBoxContainer = bar.get_parent() as HBoxContainer
		row.add_theme_constant_override("separation", roundi(10 * unit))
		row.custom_minimum_size.y = roundf(44 * unit)
		(row.get_child(0) as Control).custom_minimum_size = Vector2(VITAL_ICON_SIZE, VITAL_ICON_SIZE) * unit
		var number: Label = _numbers[bar] as Label
		number.custom_minimum_size.x = roundf(VITAL_NUMBER_WIDTH * unit)
		number.add_theme_font_size_override("font_size", roundi(VITAL_FONT_SIZE * unit))


func _label(tone: String, parent: Control) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", DialogueSkin.color(tone))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _glyph(id: String, parent: Control) -> TextureRect:
	var icon := TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not id.is_empty():
		icon.texture = GameTheme.glyph(id, GameTheme.DEFAULT_ID)
	parent.add_child(icon)
	return icon


## Значок, полоска, число.
func _vital(node_name: String, glyph: String, tone: String, parent: Control) -> ProgressBar:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)
	_glyph(glyph, row)
	var bar: ProgressBar = VitalsRow.make_bar(node_name, DialogueSkin.color(tone))
	bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	# Шаг полоски по умолчанию — целая единица: двигалась бы рывками.
	bar.step = 0.0
	row.add_child(bar)
	_numbers[bar] = _label("text", row)
	return bar


func advance(step: float) -> void:
	_passed += step
	if _end_at < 0.0:
		var run: float = clampf((_passed - APPEAR_SECONDS) / _run, 0.0, 1.0)
		# Разгон и торможение: у последней минуты цифры успеваешь прочитать.
		var moment: Dictionary = _step.call(roundi(smoothstep(0.0, 1.0, run) * _minutes)) as Dictionary
		_draw_moment(moment)
		if bool(moment.get("hurry", false)):
			_end_at = _passed
		elif run >= 1.0 or bool(moment["stopped"]):
			_end_at = _passed + STAY_SECONDS + VANISH_SECONDS
	var leaving: float = (_end_at - _passed) / VANISH_SECONDS if _end_at >= 0.0 else 1.0
	modulate.a = clampf(minf(_passed / APPEAR_SECONDS, leaving), 0.0, 1.0)


func is_done() -> bool:
	return _end_at >= 0.0 and _passed >= _end_at


func _draw_moment(moment: Dictionary) -> void:
	var total: int = int(moment["total"])
	var minute: int = total % Clock.minutes_per_day
	_time.text = "%02d:%02d" % [minute / 60, minute % 60]
	_date.text = Clock.format_date(total / Clock.minutes_per_day + 1)
	var phase: String = Clock.time_of_day(minute)
	if phase != _phase:
		_phase = phase
		_icon.texture = GameTheme.glyph(str((SceneCard.PHASES[phase] as Dictionary)["icon"]), GameTheme.DEFAULT_ID)
	_fill(_energy, float(moment["energy"]), Needs.energy_max())
	(_energy.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = \
		DialogueSkin.color("danger" if Needs.is_red(float(moment["energy"])) else "ok")
	_fill(_satiety, float(moment["satiety"]), Needs.satiety_max())


func _fill(bar: ProgressBar, value: float, most: float) -> void:
	bar.max_value = most
	bar.value = value
	(_numbers[bar] as Label).text = str(roundi(value))


# --- Для тестов --------------------------------------------------------------------------

func time_text() -> String:
	return "%s %s" % [_date.text, _time.text]


func energy_text() -> String:
	return (_numbers[_energy] as Label).text


func satiety_shown() -> bool:
	return (_satiety.get_parent() as Control).visible
