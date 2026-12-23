class_name SleepClock
extends CenterContainer
## Переход ко сну (docs/gameplay/locations.md, «Затемнение при смене кадра»): экран гаснет, на чёрном
## часы бегут от «лёг» к «встал», потом проявляется утро. Пропустить нельзя (разработчик, 24.12.2026).
##
## Это только показ: минуты проматывает `Rest` одним разом, когда часы добежали, — пока они бегут,
## в игре ничего не меняется. Темноту и ввод держит `ScreenVeil`. Длительности — `balance.json`, `rest.sleep_screen`.

## Часы проявляются, бегут (сколько — зависит от сна), стоят на времени подъёма, гаснут.
const APPEAR_SECONDS: float = 0.22
const STAY_SECONDS: float = 0.38
const VANISH_SECONDS: float = 0.18
## Темнота ещё держится после сна: телефон с будильником успевает уехать.
const HOLD_SECONDS: float = 0.4
const ICON_SIZE: float = 52.0
const TIME_FONT_SIZE: int = 72
const DATE_FONT_SIZE: int = 20

var _day: int
var _from: int
var _minutes: int
var _run: float
var _seconds: float
var _passed: float = 0.0
var _icon: TextureRect
var _time: Label
var _date: Label
var _phase: String = ""


## Герой ложится до `alarm` (минуты от начала суток). Сюжет может не пустить — тогда мысль героя и
## false. `woke` зовётся ещё в темноте, сразу после сна.
static func fall_asleep(tree: SceneTree, alarm: int, woke: Callable = Callable()) -> bool:
	var allowed: Dictionary = StoryEngine.attempt("attempt.sleep")
	if not bool(allowed["ok"]):
		if not str(allowed["text"]).is_empty():
			EventBus.hero_thought.emit(str(allowed["text"]))
		return false
	var minutes: int = Rest.minutes_until(alarm)
	var sleep := func() -> void:
		Rest.pass_time(minutes, Rest.MODE_SLEEP)
		if woke.is_valid():
			woke.call()
	return ScreenVeil.cover(tree, seconds_of("fade_out"), sleep, HOLD_SECONDS, seconds_of("fade_in"),
		func() -> SleepClock: return SleepClock.new(minutes, run_seconds(minutes)))


static func seconds_of(part: String) -> float:
	var rest: Dictionary = DataLoader.balance().get("rest", {}) as Dictionary
	return maxf(0.01, float((rest.get("sleep_screen", {}) as Dictionary).get(part, 0.6)))


## Сколько секунд бегут часы: скорость одна на любой сон, но короткий успевает прочитаться.
static func run_seconds(minutes: int) -> float:
	return maxf(seconds_of("min_run"), minutes / 60.0 * seconds_of("seconds_per_hour"))


func _init(minutes: int, run: float) -> void:
	name = "SleepClock"
	_day = GameState.day
	_from = GameState.minute
	_minutes = minutes
	_run = run
	_seconds = APPEAR_SECONDS + run + STAY_SECONDS + VANISH_SECONDS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 0.0
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rows)
	_icon = TextureRect.new()
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(_icon)
	_time = _label("text", rows)
	_time.add_theme_font_override("font", GameTheme.font("heading"))
	_date = _label("text_dim", rows)
	_show(0)


func _ready() -> void:
	var unit: float = RoomHud.unit_for(get_viewport_rect().size)
	theme = GameTheme.build(DialogueSkin.THEME_ID)
	_icon.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE) * unit
	_time.add_theme_font_size_override("font_size", roundi(TIME_FONT_SIZE * unit))
	_date.add_theme_font_size_override("font_size", roundi(DATE_FONT_SIZE * unit))


func _label(tone: String, parent: Control) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", DialogueSkin.color(tone))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func advance(step: float) -> void:
	_passed += step
	var run: float = clampf((_passed - APPEAR_SECONDS) / _run, 0.0, 1.0)
	# Разгон и торможение: у времени подъёма цифры успеваешь прочитать.
	_show(roundi(smoothstep(0.0, 1.0, run) * _minutes))
	modulate.a = clampf(minf(_passed / APPEAR_SECONDS, (_seconds - _passed) / VANISH_SECONDS), 0.0, 1.0)


func is_done() -> bool:
	return _passed >= _seconds


## Время через `passed` минут сна.
func _show(passed: int) -> void:
	var total: int = _from + passed
	var minute: int = total % Clock.minutes_per_day
	_time.text = "%02d:%02d" % [minute / 60, minute % 60]
	_date.text = Clock.format_date(_day + total / Clock.minutes_per_day)
	var phase: String = Clock.time_of_day(minute)
	if phase != _phase:
		_phase = phase
		_icon.texture = GameTheme.glyph(str((SceneCard.PHASES[phase] as Dictionary)["icon"]), GameTheme.DEFAULT_ID)


# --- Для тестов --------------------------------------------------------------------------

func time_text() -> String:
	return "%s %s" % [_date.text, _time.text]
