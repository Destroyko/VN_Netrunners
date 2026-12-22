extends Node
## Щелчок интерфейса: один общий звук на всё, что нажимается (docs/art/sound-list.md, «Щелчок»).
##
## Подключается сам к каждой кнопке, пункту меню и строке списка, которые появляются в дереве: экранам
## и окнам о звуке думать не нужно, и новые кнопки звучат сразу. Неактивная кнопка `pressed` не шлёт —
## поэтому молчит. Что нажимается без кнопки (плашки уведомлений, строка цели), зовёт `click()` само.
##
## Автозагрузка: кнопка часто исчезает вместе с экраном от своего же нажатия, а звук должен доиграть.

const SOUND: String = "res://assets/audio/sfx_ui_click.wav"

## Сколько раз щёлкнуло (для тестов).
var clicks: int = 0
var _player: AudioStreamPlayer
var _last_frame: int = -1


func _ready() -> void:
	# Меню игры ставит дерево на паузу, а его кнопки должны звучать.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = AudioStreamPlayer.new()
	_player.stream = load(SOUND) as AudioStream
	_player.max_polyphony = 2
	add_child(_player)
	get_tree().node_added.connect(_attach)


## Щёлкнуть. Одно нажатие может задеть две кнопки (кнопка нажимает другую) — за кадр звук один.
func click() -> void:
	var frame: int = Engine.get_process_frames()
	if frame == _last_frame:
		return
	_last_frame = frame
	clicks += 1
	_player.play()


## Узел появился в дереве. Он мог быть здесь и раньше (окно спрятали и вернули) — второй раз не цепляем.
func _attach(node: Node) -> void:
	if node is BaseButton:
		_connect_once((node as BaseButton).pressed, click)
	elif node is PopupMenu:
		_connect_once((node as PopupMenu).index_pressed, _on_menu_item)
	elif node is ItemList:
		_connect_once((node as ItemList).item_clicked, _on_list_item)


func _connect_once(source: Signal, target: Callable) -> void:
	if not source.is_connected(target):
		source.connect(target)


func _on_menu_item(_index: int) -> void:
	click()


func _on_list_item(_index: int, _at: Vector2, mouse_button: int) -> void:
	if mouse_button == MOUSE_BUTTON_LEFT:
		click()
