extends Node
## Фон места: играет по кругу, пока на экране картинка, к которой он приписан, — кадр локации или разговора
## (docs/art/sound-list.md, «Фон палаты»). Что с чем звучит — `data/ambience.json`: начало пути картинки →
## звук и громкость. На чёрном экране тишина.
##
## В квартире круга нет: там тихо, и только изредка, через случайные паузы, доносится далёкая машина или птица
## (раздел `rare`). Паузы идут по часам игрока, а не по игровым.
##
## На меню паузы всё замирает и потом продолжается с того же места.

const DATA: String = "res://data/ambience.json"
const FADE_PER_SECOND: float = 1.2

var _player: AudioStreamPlayer
var _sound: String = ""
var _gain: float = 0.0
var _far: AudioStreamPlayer
## Секунды до следующего далёкого звука; меньше нуля — пауза ещё не выбрана.
var _rare_wait: float = -1.0
## Сколько раз донеслось и что последним (для тестов).
var rare_count: int = 0
var rare_last: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = AudioStreamPlayer.new()
	_player.bus = AppSettings.BUS_SOUNDS
	add_child(_player)
	_far = AudioStreamPlayer.new()
	_far.bus = AppSettings.BUS_SOUNDS
	add_child(_far)


## Что звучит сейчас; "" — тишина.
func playing() -> String:
	return _sound if _player.playing else ""


func _process(delta: float) -> void:
	var held: bool = Clock.is_paused_by(PauseMenu.PAUSE_REASON)
	_player.stream_paused = held
	_far.stream_paused = held
	if held:
		return
	_tick_rare(delta)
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
	var image: String = _image()
	if image.is_empty():
		return {}
	var known: Dictionary = _data().get("backgrounds", {}) as Dictionary
	for start: String in known:
		if image.begins_with(start):
			return known[start] as Dictionary
	return {}


static func _data() -> Dictionary:
	return DataLoader.load_json(DATA) as Dictionary


## Картинка, которая сейчас перед героем: кадр разговора или места. За ПК он в том же месте.
## Меню, титры и чёрный экран — пусто.
func _image() -> String:
	var run: DialogueRun = DialogueManager.current
	if run != null and run.node().has("fade"):
		return ""
	if run != null and not run.background.is_empty():
		return run.background
	var scene: Node = get_tree().current_scene
	if scene == null or not (scene is Desktop or scene.has_method("monitor_screen_quad")):
		return ""
	return Locations.background_image(Locations.current(), GameState.minute, PcPower.is_on())


## Отсчёт до далёкого звука. Вне квартиры он стоит, начатый звук доигрывает.
func _tick_rare(delta: float) -> void:
	var image: String = _image()
	var rare: Dictionary = _data().get("rare", {}) as Dictionary
	if image.is_empty() \
			or not (rare.get("places", []) as Array).any(func(start: String) -> bool: return image.begins_with(start)):
		return
	if _rare_wait < 0.0:
		_rare_wait = _pause(rare)
	_rare_wait -= delta
	if _rare_wait > 0.0:
		return
	_rare_wait = _pause(rare)
	var fitting: Array = (rare.get("sounds", []) as Array).filter(func(sound: Dictionary) -> bool:
		return not sound.has("times") or (sound["times"] as Array).has(Locations.time_of_day(GameState.minute)))
	if fitting.is_empty():
		return
	var chosen: Dictionary = fitting[Rng.stream("ambient_sound").randi_range(0, fitting.size() - 1)] as Dictionary
	rare_last = str(chosen["sound"])
	rare_count += 1
	_far.stream = load(rare_last) as AudioStream
	_far.volume_db = float(chosen.get("db", 0.0))
	_far.play()


static func _pause(rare: Dictionary) -> float:
	var range_seconds: Array = rare.get("pause", [90, 240]) as Array
	return Rng.stream("ambient_sound").randf_range(float(range_seconds[0]), float(range_seconds[1]))


## Для тестов: далёкий звук — прямо сейчас.
func hurry_rare() -> void:
	_rare_wait = 0.0
