class_name ScreenVeil
extends CanvasLayer
## Короткое затемнение для смены кадра вне диалогов: дверь, сон, «пора к себе» (docs/gameplay/locations.md,
## «Затемнение при смене кадра»). Экран гаснет, в полной темноте выполняется действие, экран проясняется.
## Живёт в корне дерева, поэтому переживает смену сцены.
##
## Пока темнеет, ввод не действует: второй клик не уведёт героя в другую дверь. Пока проясняется — уже
## действует, и новое затемнение идёт с того места, где застало прежнее: быстрая ходьба не ждёт.
##
## Отсчёт свой, с ограничением шага: длинный кадр загрузки фона не съедает переход.

const DOOR_SECONDS: float = 0.2
const EVICT_SECONDS: float = 0.4
const MAX_STEP: float = 1.0 / 30.0
const PAUSE_REASON: String = "screen_veil"
## Над телефоном и инвентарём, под окном диалога.
const LAYER: int = 48

enum Phase { DARKENING, INTERLUDE, HOLDING, CLEARING }

## Без экрана (тесты) — сразу действие; тест самого затемнения включает анимацию.
static var animate: bool = DisplayServer.get_name() != "headless"
static var _active: ScreenVeil = null

var _black: ColorRect
var _phase: Phase = Phase.DARKENING
var _seconds: float = DOOR_SECONDS
var _clear_seconds: float = DOOR_SECONDS
var _hold: float = 0.0
var _action: Callable
## Показ на чёрном до действия (бегущие часы): сперва — как его создать, потом — он сам.
var _make_interlude: Callable
var _interlude: TimeSkip = null
var _acting: bool = false


## Погасить экран, выполнить `action`, прояснить. false — экран уже гаснет, просьба не принята.
## `clear_seconds` — проясняться не так, как гаснуть; `interlude` создаёт показ на чёрном перед действием.
static func cover(tree: SceneTree, seconds: float, action: Callable, hold: float = 0.0,
		clear_seconds: float = -1.0, interlude: Callable = Callable()) -> bool:
	if not animate:
		action.call()
		return true
	if not is_instance_valid(_active):
		_active = ScreenVeil.new()
		tree.root.add_child(_active)
	return _active._start(seconds, action, hold, clear_seconds, interlude)


## Экран гаснет или чёрный: ввод не действует.
static func is_dark() -> bool:
	return is_instance_valid(_active) and _active._phase != Phase.CLEARING


## Уже темно — не проясняться ещё `seconds`: поверх темноты проявляется свой кадр разговора, и новое
## место под ним мелькнуть не должно. Экран не гасили — ничего не делает.
static func stay_dark(seconds: float) -> void:
	if is_dark():
		_active._hold = maxf(_active._hold, seconds)


static func darkness() -> float:
	return _active._black.color.a if is_instance_valid(_active) else 0.0


func _init() -> void:
	name = "ScreenVeil"
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_black = ColorRect.new()
	_black.color = Color(0, 0, 0, 0)
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_black)
	_phase = Phase.CLEARING
	EventBus.game_loaded.connect(_on_game_loaded)


## Загрузили игру, пока экран гаснет: просьба осталась в прежней партии, просто проясняемся.
func _on_game_loaded(_slot: String) -> void:
	_action = Callable()
	_make_interlude = Callable()
	if _interlude != null:
		_interlude.queue_free()
		_interlude = null
	if _phase == Phase.INTERLUDE:
		_phase = Phase.HOLDING


func _start(seconds: float, action: Callable, hold: float, clear_seconds: float, interlude: Callable) -> bool:
	if _acting:
		# Действие само попросило сменить кадр (во сне комната закрылась): уже темно.
		action.call()
		return true
	if _phase != Phase.CLEARING:
		return false
	_phase = Phase.DARKENING
	_seconds = seconds
	_clear_seconds = clear_seconds if clear_seconds > 0.0 else seconds
	_make_interlude = interlude
	_hold = hold
	_action = action
	# Условия, проверенные по клику, не меняются, пока экран гаснет.
	Clock.pause(PAUSE_REASON)
	return true


func _input(_event: InputEvent) -> void:
	if _phase != Phase.CLEARING:
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	var step: float = minf(delta, MAX_STEP)
	match _phase:
		Phase.DARKENING:
			_black.color.a = minf(1.0, _black.color.a + step / _seconds)
			if _black.color.a >= 1.0:
				_phase = Phase.INTERLUDE if _make_interlude.is_valid() else Phase.HOLDING
		Phase.INTERLUDE:
			if _interlude == null:
				_interlude = _make_interlude.call() as TimeSkip
				add_child(_interlude)
			_interlude.advance(step)
			if _interlude.is_done():
				_interlude.queue_free()
				_interlude = null
				_make_interlude = Callable()
				_phase = Phase.HOLDING
		Phase.HOLDING:
			# Полностью чёрный кадр уже нарисован — теперь можно менять.
			# Действие забираем до вызова, и `_acting` сбрасываем заново: сцену, которая его просила, могли удалить,
			# вызов оборвёт этот кадр — следующий всё равно прояснит экран.
			var action: Callable = _action
			_action = Callable()
			_acting = action.is_valid() and is_instance_valid(action.get_object())
			if _acting:
				action.call()
			_acting = false
			_hold -= step
			if _hold <= 0.0:
				_phase = Phase.CLEARING
				Clock.resume(PAUSE_REASON)
		Phase.CLEARING:
			_black.color.a -= step / _clear_seconds
			if _black.color.a <= 0.0:
				queue_free()
				_active = null


func _exit_tree() -> void:
	Clock.resume(PAUSE_REASON)
