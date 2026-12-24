extends Node
## Клавиатура: нажатие слышно, пока игрок печатает в поле — консоль, письмо, пароль, имя
## (docs/art/sound-list.md, «Клавиши»). Восемь записей вперемешку: звучат все по разу, потом заново.

const FILES: String = "res://assets/audio/sfx_key_%d.wav"
const COUNT: int = 8
## Нажатия идут часто: тише разовых звуков.
const DB: float = -6.0
const MODIFIERS: Array[Key] = [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META, KEY_CAPSLOCK]

## Сколько раз нажато и какая запись прозвучала последней (для тестов).
var presses: int = 0
var last: int = -1
var _players: Array[AudioStreamPlayer] = []
var _bag: Array[int] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i: int in COUNT:
		var player := AudioStreamPlayer.new()
		player.stream = load(FILES % (i + 1)) as AudioStream
		player.volume_db = DB
		player.bus = AppSettings.BUS_INTERFACE
		add_child(player)
		_players.append(player)


func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	# Удержание клавиши — одно нажатие, как у настоящей.
	if key == null or not key.pressed or key.echo or MODIFIERS.has(key.keycode):
		return
	if _is_typing(get_viewport().gui_get_focus_owner()):
		press()


static func _is_typing(focus: Control) -> bool:
	if focus is LineEdit:
		return (focus as LineEdit).editable
	return focus is TextEdit and (focus as TextEdit).editable


func press() -> void:
	if _bag.is_empty():
		_bag = _shuffled()
	last = _bag.pop_back()
	presses += 1
	_players[last].play()


## Новая перемешка не начинается с записи, которой кончилась прежняя.
func _shuffled() -> Array[int]:
	var rng: RandomNumberGenerator = Rng.stream("ui_sound")
	var bag: Array[int] = []
	for i: int in COUNT:
		bag.insert(rng.randi_range(0, i), i)
	if bag.back() == last:
		bag.push_front(bag.pop_back())
	return bag
