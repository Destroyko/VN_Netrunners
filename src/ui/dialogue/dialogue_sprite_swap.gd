class_name DialogueSpriteSwap
extends Control
## Спрайт собеседника с плавными переходами (docs/tech/dialogue-format.md, «Спрайт меняется плавно»):
## поза или эмоция — новый кадр проявляется поверх старого, старый непрозрачен и гаснет последним: будь
## оба полупрозрачны, сквозь персонажа мелькал бы фон; другой персонаж — растворение одного в другого;
## первое появление — выезд сбоку. Новая смена посреди перехода сначала доводит прежний до конца —
## быстрый клик не ждёт анимации.
##
## Тон времени суток — в `modulate`, прозрачность перехода — в `self_modulate`: не мешают друг другу.
## Отсчёт свой, с ограничением шага: кадр, в котором грузится картинка, длинный — Tween проскочил бы
## выезд целиком за один шаг.

const SWAP_SECONDS: float = 0.2
## Старый кадр того же персонажа убирается, когда новый уже закрыл его: виден только там, где торчит силуэт.
const LEAVE_SECONDS: float = 0.1
const SWAP_OTHER_SECONDS: float = 0.35
const SLIDE_SECONDS: float = 0.3
## На сколько (доля ширины экрана) спрайт сдвинут вправо перед выездом.
const SLIDE_SHIFT: float = 0.06
## Самый длинный шаг анимации за кадр, с.
const MAX_STEP: float = 1.0 / 30.0

## Тот, кто на экране; уходящий кадр — под ним, только на время перехода.
var current: TextureRect
var ghost: TextureRect
var _who: String = ""
var _target: Rect2
## Идёт переход: сколько прошло, сколько всего, выезд ли это и откуда.
var _elapsed: float = 0.0
var _duration: float = 0.0
var _sliding: bool = false
## Тот же персонаж: старый кадр ждёт под новым.
var _covering: bool = false
var _slide_from: float = 0.0


func _init() -> void:
	name = "SpriteSwap"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	ghost = _make("SpriteLeaving")
	current = _make("Sprite")


func _make(node_name: String) -> TextureRect:
	var rect := TextureRect.new()
	rect.name = node_name
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.visible = false
	add_child(rect)
	return rect


## Показать `texture` персонажа `who` в прямоугольнике `rect` с тоном `tone`.
func change(who: String, texture: Texture2D, tone: Color, rect: Rect2) -> void:
	var was_shown: bool = current.visible and current.texture != null
	if was_shown and current.texture == texture and who == _who:
		# Та же реплика показана заново — идущий переход не трогаем.
		current.modulate = tone
		if rect != _target:
			place(rect)
		return
	finish()
	var same_person: bool = who == _who
	if was_shown:
		ghost.texture = current.texture
		ghost.modulate = current.modulate
		ghost.position = current.position
		ghost.size = current.size
		ghost.self_modulate.a = 1.0
		ghost.visible = true
	_who = who
	_target = rect
	current.texture = texture
	current.modulate = tone
	current.size = rect.size
	current.position = rect.position
	current.self_modulate.a = 0.0
	current.visible = true
	_elapsed = 0.0
	_sliding = not was_shown
	_covering = was_shown and same_person
	if _sliding:
		_duration = SLIDE_SECONDS
		_slide_from = rect.position.x + get_viewport_rect().size.x * SLIDE_SHIFT
		current.position.x = _slide_from
	else:
		_duration = SWAP_SECONDS if same_person else SWAP_OTHER_SECONDS


func _process(delta: float) -> void:
	if _duration <= 0.0:
		return
	_elapsed += minf(delta, MAX_STEP)
	var t: float = clampf(_elapsed / _duration, 0.0, 1.0)
	current.self_modulate.a = t
	if _sliding:
		current.position.x = lerpf(_slide_from, _target.position.x, 1.0 - pow(1.0 - t, 3.0))
	elif _covering:
		ghost.self_modulate.a = 1.0 - clampf((_elapsed - _duration) / LEAVE_SECONDS, 0.0, 1.0)
		if _elapsed < _duration + LEAVE_SECONDS:
			return
	else:
		ghost.self_modulate.a = 1.0 - t
	if t >= 1.0:
		finish()


## Новое место (окно сменило размер): переход доводится до конца, спрайт встаёт на место.
func place(rect: Rect2) -> void:
	finish()
	_target = rect
	current.size = rect.size
	current.position = rect.position


## Довести переход до конца сразу.
func finish() -> void:
	_duration = 0.0
	ghost.visible = false
	ghost.texture = null
	current.self_modulate.a = 1.0
	if current.visible:
		current.position = _target.position


## Сменить картинку без перехода и без сдвига — рот «говорит / молчит» в том же кадре. Идущий переход
## продолжается с новой картинкой.
func set_face(texture: Texture2D) -> void:
	if current.visible and texture != null:
		current.texture = texture


func hide_sprite() -> void:
	finish()
	current.visible = false
	_who = ""


func is_changing() -> bool:
	return _duration > 0.0
