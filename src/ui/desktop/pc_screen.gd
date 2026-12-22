class_name PcScreen
extends SubViewport
## Экран ПК, от которого герой отошёл: стол живёт здесь, а не в окне игры, и рисуется в картинку —
## её показывает монитор в комнате (`PcMonitorView`). Ввода здесь нет: стол ничего не слышит.
##
## Размер — как у окна игры: раскладка стола та же, что видел игрок. Рисуется, только пока монитор
## в кадре (`live`); часы, загрузки и сообщения стола идут всегда.

## Монитор в кадре: рисовать каждый кадр.
var live: bool = false:
	set(on):
		live = on
		render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED


func _init() -> void:
	name = "PcScreen"
	gui_disable_input = true
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	# Стол вернулся в окно игры или уничтожен — пустой экран не нужен.
	child_exiting_tree.connect(func(_desktop: Node) -> void: queue_free())


func _ready() -> void:
	get_tree().root.size_changed.connect(_fit)
	_fit()


func _fit() -> void:
	size = Vector2i(get_tree().root.get_visible_rect().size)


## Узел сейчас на экране, за которым никого нет: на виду, но игрок за ПК не сидит.
static func holds(node: Node) -> bool:
	return node.is_inside_tree() and node.get_viewport() is PcScreen
