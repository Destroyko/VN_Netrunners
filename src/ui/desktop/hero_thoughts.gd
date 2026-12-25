class_name HeroThoughts
extends Node
## Мысли героя, пока он за ПК: в том же окне диалога, что и в комнате, по клику (docs/tech/dialogue-format.md,
## «Комментарии героя»; разработчик, 25.12.2026). Тексты потребностей — `data/needs.json`.
##
## Разговор останавливает время и забирает ввод, поэтому мысль ждёт удобного момента: пока игрок печатает,
## держит кнопку мыши, идёт программа консоли (копирование) или отсчёт срочной цели — она в очереди.

## Столько секунд без нажатий — игрок закончил печатать; после Enter ждать почти нечего.
const TYPING_SECONDS: float = 1.5
const ENTER_SECONDS: float = 0.4

## Занят ли стол тем, что нельзя прервать: `func() -> bool`.
var is_busy: Callable
## Герой за этим ПК: `func() -> bool`. Из комнаты стол не думает — мысли показывает она.
var is_here: Callable

var _queue: PackedStringArray = []
var _typing_left: float = 0.0
## Где стоял курсор до мысли: окно диалога забирает ввод себе.
var _was_focused: Control


func _init() -> void:
	name = "HeroThoughts"


func _ready() -> void:
	set_process(false)
	EventBus.need_warned.connect(func(kind: String) -> void: say(thought(kind)))
	EventBus.order_delivered.connect(func(_id: String) -> void: say(thought("delivered")))
	EventBus.hero_thought.connect(say)
	EventBus.dialogue_ended.connect(func(_id: String) -> void: _give_focus_back.call_deferred())


static func thought(kind: String) -> String:
	return str((DataLoader.needs().get("thoughts", {}) as Dictionary).get(kind, ""))


func say(text: String) -> void:
	if text.is_empty() or _queue.has(text) or (is_here.is_valid() and not bool(is_here.call())):
		return
	_queue.append(text)
	set_process(true)
	if not must_wait():
		flush()


## Показать всё, что ждёт, не выбирая момента (герой отошёл от ПК).
func flush() -> void:
	var ready_now: PackedStringArray = _queue
	forget()
	if not DialogueManager.is_active():
		_was_focused = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	for text: String in ready_now:
		DialogueManager.think(text)


## Мысли устарели (герой вырубился).
func forget() -> void:
	_queue = []
	set_process(false)


func _give_focus_back() -> void:
	if DialogueManager.is_active() or not is_inside_tree():
		return
	if is_instance_valid(_was_focused) and _was_focused.is_visible_in_tree() and get_viewport().gui_get_focus_owner() == null:
		_was_focused.grab_focus()
	_was_focused = null


func waiting() -> PackedStringArray:
	return _queue


func must_wait() -> bool:
	return _typing_left > 0.0 or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) \
		or Planner.urgent_seconds(Planner.tracked()) >= 0.0 or (is_busy.is_valid() and bool(is_busy.call()))


func _process(_delta: float) -> void:
	if not must_wait():
		flush()


func _physics_process(delta: float) -> void:
	_typing_left = maxf(0.0, _typing_left - delta)


func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed:
		return
	var focus: Control = get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		var sent: bool = focus is LineEdit and [KEY_ENTER, KEY_KP_ENTER].has(key.keycode)
		_typing_left = ENTER_SECONDS if sent else TYPING_SECONDS
