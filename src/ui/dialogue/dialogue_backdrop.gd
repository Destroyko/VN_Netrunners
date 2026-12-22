class_name DialogueBackdrop
extends Control
## Кадр под окном диалога: своя картинка (`image`) поверх сцены и размытие (docs/tech/dialogue-format.md,
## «Диалог на своём фоне»). Кадры перетекают: новый проявляется поверх старого, старый непрозрачен до
## конца — без просвета. Размытие меняется вместе с кадром.
##
## Отсчёт свой, с ограничением шага, как у `DialogueSpriteSwap`: длинный кадр загрузки картинки не
## съедает переход.

const CHANGE_SECONDS: float = 0.5
const MAX_STEP: float = 1.0 / 30.0
const BLUR_SHADER: String = "res://src/ui/dialogue/dialogue_blur.gdshader"

## Новый кадр и прежний под ним; null в текстуре — видна сцена.
var _current: TextureRect
var _old: TextureRect
var _blur: ColorRect
var _path: String = ""
var _blurred: bool = false
var _blur_from: float = 0.0
var _strength: float = 0.0
var _elapsed: float = 0.0
var _seconds: float = CHANGE_SECONDS
var _running: bool = false


func _init() -> void:
	name = "Backdrop"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_old = _make("Leaving")
	_current = _make("Image")
	_blur = ColorRect.new()
	_blur.name = "Blur"
	_blur.set_anchors_preset(Control.PRESET_FULL_RECT)
	_blur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var blur_material := ShaderMaterial.new()
	blur_material.shader = load(BLUR_SHADER) as Shader
	_blur.material = blur_material
	_blur.visible = false
	add_child(_blur)


func _make(node_name: String) -> TextureRect:
	var rect := TextureRect.new()
	rect.name = node_name
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)
	return rect


## Показать картинку `path` ("" или нет файла — сцена). `blur` null — как обычно: сцена размыта, своя
## картинка резкая. `instant` — без перетекания (кадр меняется под чёрным).
func change(path: String, blur: Variant, instant: bool = false, seconds: float = CHANGE_SECONDS) -> void:
	var shown: String = path if not path.is_empty() and ResourceLoader.exists(path) else ""
	var blurred: bool = shown.is_empty() if blur == null else bool(blur)
	if shown != _path or blurred != _blurred:
		# Размытие идёт с того места, где сейчас, даже если прежний переход не закончен.
		var strength: float = _strength
		_finish()
		_set_strength(strength)
		if shown != _path:
			_old.texture = _current.texture
			_old.modulate.a = 1.0
			_current.texture = load(shown) as Texture2D if not shown.is_empty() else null
			_current.modulate.a = 0.0
		_path = shown
		_blurred = blurred
		_blur_from = _strength
		_elapsed = 0.0
		_seconds = seconds
		_running = true
		_blur.visible = blurred or _strength > 0.0
	if instant:
		_finish()


## Диалог закрыт: видна сцена, как есть.
func reset() -> void:
	_running = false
	_path = ""
	_blurred = false
	_old.texture = null
	_current.texture = null
	_set_strength(0.0)
	_blur.visible = false


func path() -> String:
	return _path


func is_blurred() -> bool:
	return _blurred


func is_changing() -> bool:
	return _running


func _process(delta: float) -> void:
	if not _running:
		return
	_elapsed += minf(delta, MAX_STEP)
	var t: float = smoothstep(0.0, 1.0, _elapsed / _seconds)
	if _elapsed >= _seconds:
		_finish()
		return
	if _current.modulate.a < 1.0:
		_current.modulate.a = t
	# Уходим к сцене: проявлять нечего, гаснет сама картинка.
	if _current.texture == null:
		_old.modulate.a = 1.0 - t
	_set_strength(lerpf(_blur_from, 1.0 if _blurred else 0.0, t))


func _finish() -> void:
	_running = false
	_old.texture = null
	_current.modulate.a = 1.0
	_set_strength(1.0 if _blurred else 0.0)
	_blur.visible = _blurred


func _set_strength(value: float) -> void:
	_strength = value
	(_blur.material as ShaderMaterial).set_shader_parameter("strength", value)
