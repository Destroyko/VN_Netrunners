extends Node
## Фон места: играет по кругу, пока на экране картинка разговора, к которой он приписан
## (docs/art/sound-list.md, «Фон палаты»). Что с чем звучит — `data/ambience.json`: начало пути картинки →
## звук и громкость. На чёрном экране тишина.

const DATA: String = "res://data/ambience.json"
const FADE_PER_SECOND: float = 1.2

var _player: AudioStreamPlayer
var _sound: String = ""
var _gain: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = AudioStreamPlayer.new()
	add_child(_player)


## Что звучит сейчас; "" — тишина.
func playing() -> String:
	return _sound if _player.playing else ""


func _process(delta: float) -> void:
	var wanted: Dictionary = _wanted()
	var sound: String = str(wanted.get("sound", ""))
	# Другой фон начинается, когда прежний утих.
	if _sound != sound and _gain <= 0.0:
		_sound = sound
		_player.stop()
		if not sound.is_empty():
			_player.stream = load(sound) as AudioStream
			_player.play()
	var target: float = db_to_linear(float(wanted.get("db", 0.0))) if not sound.is_empty() and _sound == sound else 0.0
	_gain = move_toward(_gain, target, delta * FADE_PER_SECOND)
	_player.volume_db = linear_to_db(maxf(_gain, 0.0001))


func _wanted() -> Dictionary:
	var run: DialogueRun = DialogueManager.current
	if run == null or run.background.is_empty() or run.node().has("fade"):
		return {}
	var known: Dictionary = (DataLoader.load_json(DATA) as Dictionary).get("backgrounds", {}) as Dictionary
	for start: String in known:
		if run.background.begins_with(start):
			return known[start] as Dictionary
	return {}
