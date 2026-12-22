class_name PcMonitorView
extends TextureRect
## Живой экран ПК на мониторе в кадре комнаты: стол, от которого герой отошёл (`PcScreen`),
## натянут на углы монитора (поле `screen` в данных локации). Лежит поверх фона и под предметами.
##
## Загрузку, выключение и ошибку загрузки рисует `BootOverlay`; здесь — только работающий ПК.

## Углы монитора на экране игрока; пусто — монитора в кадре нет.
var _quad: Callable
## Кадр вот-вот сменится, а место уже новое: показываем прежнее.
var _is_frozen: Callable
var _screen: PcScreen
var _perspective: ShaderMaterial


func _init(quad: Callable, is_frozen: Callable) -> void:
	name = "PcMonitor"
	_quad = quad
	_is_frozen = is_frozen
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_perspective = ShaderMaterial.new()
	_perspective.shader = load("res://src/ui/boot/screen_quad.gdshader") as Shader
	material = _perspective


func _process(_delta: float) -> void:
	if not bool(_is_frozen.call()):
		refresh()


func refresh() -> void:
	var quad := PackedVector2Array()
	if PcPower.is_on():
		quad = _quad.call() as PackedVector2Array
	_watch(Desktop.on_monitor(get_tree()) if quad.size() == 4 else null)
	if _screen == null:
		return
	var to_screen: Basis = ScreenQuad.square_to_quad(ScreenQuad.over_edge(quad, size.y))
	_perspective.set_shader_parameter("screen_to_uv", to_screen.inverse())
	_perspective.set_shader_parameter("view_size", size)


func _watch(screen: PcScreen) -> void:
	if is_instance_valid(_screen) and _screen != screen:
		_screen.live = false
	if screen != null and (_screen != screen or texture == null):
		texture = screen.get_texture()
	if screen == null:
		texture = null
	else:
		screen.live = true
	_screen = screen
	visible = screen != null


func _exit_tree() -> void:
	_watch(null)
