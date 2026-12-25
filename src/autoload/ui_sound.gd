extends Node
## Щелчок интерфейса: один мягкий звук на всё, что нажимается (docs/art/sound-list.md, «Щелчок»).
##
## Подключается сам к каждой кнопке, пункту меню и строке списка, которые появляются в дереве: экранам
## и окнам о звуке думать не нужно, и новые кнопки звучат сразу. Неактивная кнопка `pressed` не шлёт —
## поэтому молчит. Что нажимается без кнопки (плашки уведомлений, строка цели), зовёт `click()` само.
##
## На рабочем столе ПК вместо него — кнопка настоящей мыши, три записи вперемешку: там герой щёлкает мышью
## сам. Стол говорит об этом группой `MOUSE_GROUP`, интерфейс игры поверх стола — `GAME_GROUP`.
##
## Автозагрузка: кнопка часто исчезает вместе с экраном от своего же нажатия, а звук должен доиграть.

const SOUND: String = "res://assets/audio/sfx_ui_click.wav"
const MOUSE_SOUNDS: PackedStringArray = ["res://assets/audio/sfx_mouse_click_1.wav",
	"res://assets/audio/sfx_mouse_click_2.wav", "res://assets/audio/sfx_mouse_click_3.wav"]
## Клик и наведение — пара из одной записи (выбрал разработчик, 25.12.2026), соотношение громкостей её же.
const HOVER_SOUND: String = "res://assets/audio/sfx_ui_hover.wav"
const CLICK_DB: float = 1.0
const HOVER_DB: float = 1.0
## Сразу после нажатия под курсором оказывается пункт нового экрана: это не наведение.
const HOVER_QUIET_MSEC: int = 150
const MOUSE_DB: float = -4.0
## Окно или папка открылись; закрытие — та же запись чуть ниже тоном.
const CLOSE_PITCH: float = 0.88
const MOUSE_GROUP: StringName = &"mouse_clicks"
const GAME_GROUP: StringName = &"game_clicks"

## Сколько раз щёлкнуло (для тестов).
var clicks: int = 0
## Сколько раз прозвучало наведение (для тестов).
var hovers: int = 0
## Какая запись мыши прозвучала последней; -1 — мягкий щелчок.
var last_mouse: int = -1
var _player: AudioStreamPlayer
var _hover: AudioStreamPlayer
var _clicked_at: int = -HOVER_QUIET_MSEC
var _mouse: Array[AudioStreamPlayer] = []
var _previous_mouse: int = -1
var _last_frame: int = -1


func _ready() -> void:
	# Меню игры ставит дерево на паузу, а его кнопки должны звучать.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = AudioStreamPlayer.new()
	_player.stream = load(SOUND) as AudioStream
	_player.max_polyphony = 2
	_player.volume_db = CLICK_DB
	_player.bus = AppSettings.BUS_INTERFACE
	add_child(_player)
	_hover = AudioStreamPlayer.new()
	_hover.stream = load(HOVER_SOUND) as AudioStream
	# Быстро провели по списку: касания не обрывают друг друга.
	_hover.max_polyphony = 4
	_hover.volume_db = HOVER_DB
	_hover.bus = AppSettings.BUS_INTERFACE
	add_child(_hover)
	for path: String in MOUSE_SOUNDS:
		var player := AudioStreamPlayer.new()
		player.stream = load(path) as AudioStream
		player.volume_db = MOUSE_DB
		player.bus = AppSettings.BUS_INTERFACE
		add_child(player)
		_mouse.append(player)
	get_tree().node_added.connect(_attach)


## Щёлкнуть; `from` — что нажали (решает, мышь это или интерфейс игры). Одно нажатие может задеть две кнопки (кнопка нажимает другую) — за кадр звук один.
func click(from: Node = null) -> void:
	var frame: int = Engine.get_process_frames()
	if frame == _last_frame:
		return
	_last_frame = frame
	clicks += 1
	_clicked_at = Time.get_ticks_msec()
	if not _on_pc(from):
		last_mouse = -1
		_player.play()
		return
	# Одна и та же запись дважды подряд звучит механически.
	last_mouse = Rng.stream("ui_sound").randi_range(0, _mouse.size() - 1)
	if last_mouse == _previous_mouse:
		last_mouse = (last_mouse + 1) % _mouse.size()
	_previous_mouse = last_mouse
	_mouse[last_mouse].play()


## Мышь зашла на пункт меню игры (`MenuPanel`). Неактивный пункт меню сюда не зовёт.
func hover() -> void:
	if Time.get_ticks_msec() - _clicked_at < HOVER_QUIET_MSEC:
		return
	hovers += 1
	_hover.play()


## Открылась папка или окно: звучит только это, щелчок того же нажатия молчит — раньше он прозвучал или
## позже, зависит от порядка подписок кнопки.
func window(opened: bool) -> void:
	var frame: int = Engine.get_process_frames()
	if frame == _last_frame:
		_player.stop()
		for player: AudioStreamPlayer in _mouse:
			player.stop()
	_last_frame = frame
	GameSound.play("window", 1.0 if opened else CLOSE_PITCH)


static func _on_pc(from: Node) -> bool:
	var node: Node = from
	while node != null:
		if node.is_in_group(GAME_GROUP):
			return false
		if node.is_in_group(MOUSE_GROUP):
			return true
		node = node.get_parent()
	return false


## Узел появился в дереве. Он мог быть здесь и раньше (окно спрятали и вернули) — второй раз не цепляем.
func _attach(node: Node) -> void:
	if node is BaseButton:
		_connect_once((node as BaseButton).pressed, click.bind(node))
	elif node is PopupMenu:
		_connect_once((node as PopupMenu).index_pressed, _on_menu_item.bind(node))
	elif node is ItemList:
		_connect_once((node as ItemList).item_clicked, _on_list_item.bind(node))


func _connect_once(source: Signal, target: Callable) -> void:
	if not source.is_connected(target):
		source.connect(target)


func _on_menu_item(_index: int, from: Node) -> void:
	click(from)


func _on_list_item(_index: int, _at: Vector2, mouse_button: int, from: Node) -> void:
	if mouse_button == MOUSE_BUTTON_LEFT:
		click(from)
