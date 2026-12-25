extends Node
## Разовые звуки игры (docs/art/sound-list.md): слушает события и включает запись. Имя → файл, громкость и группа
## настроек — `data/sounds.json`. Системы о звуке не знают; окно, у которого своего события нет, зовёт `play` само.
##
## Щелчок и открытие окон — `UiSound`, клавиши — `KeySound`, свой ПК — `PcSound`, фон места — `AmbientSound`.

const DATA: String = "res://data/sounds.json"
## Пачка писем и сообщений — один звук: следующий не раньше.
const PACK_SECONDS: float = 2.5
## Вынуть флешку — та же запись, чуть выше тоном.
const UNPLUG_PITCH: float = 1.15

## Что звучало, по порядку (для тестов).
var played: PackedStringArray = []
var _players: Dictionary = {}
## Уведомление пришло, пока герой спал или говорил: прозвучит одно, последнее.
var _held: String = ""
var _since_notice: float = PACK_SECONDS
var _place: String = ""
## Проход, чей звук уже прозвучал по клику: место сменится позже, в темноте.
var _heard_to: String = ""
var _plugged: String = ""
## Открыто меню паузы.
var _paused: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	EventBus.notification_shown.connect(func(kind: String) -> void: notice("mail" if kind == "mail" else "message_in"))
	# За ПК у письма нет уведомления, меняется только счётчик; в комнате о нём говорит телефон.
	EventBus.mail_received.connect(func(_uid: String, _id: String) -> void:
		if get_tree().current_scene is Desktop:
			notice("mail"))
	EventBus.message_sent.connect(func(_contact: String, _topic: String) -> void: play("message_out"))
	EventBus.message_replied.connect(func(_uid: String, _id: String, _reply: String) -> void: play("message_out"))
	EventBus.rested.connect(func(_mode: String, _minutes: int, _woke: String) -> void: _release())
	EventBus.dialogue_ended.connect(func(_id: String) -> void: _release())
	EventBus.dialogue_node_changed.connect(_on_node_changed)
	EventBus.passage_taken.connect(_on_passage_taken)
	EventBus.location_entered.connect(_on_location_entered)
	EventBus.inventory_changed.connect(_on_inventory_changed)
	EventBus.game_started.connect(_look_around)
	EventBus.game_loaded.connect(func(_slot: String) -> void: _look_around())


func _process(delta: float) -> void:
	_since_notice += delta
	var paused: bool = Clock.is_paused_by(PauseMenu.PAUSE_REASON)
	if paused == _paused:
		return
	# Начатый звук (гудок, стук) замирает. Только на смене: образцы громкости в настройках звучат и на паузе.
	_paused = paused
	for player: AudioStreamPlayer in _players.values():
		player.stream_paused = paused


static func known(id: String) -> bool:
	return (DataLoader.load_json(DATA) as Dictionary).get(id) is Dictionary


## `db` — прибавка к громкости из данных: звук из соседнего места тише.
func play(id: String, pitch: float = 1.0, db: float = 0.0) -> void:
	if not known(id):
		push_error("GameSound: нет звука '%s'" % id)
		return
	var def: Dictionary = (DataLoader.load_json(DATA) as Dictionary)[id] as Dictionary
	var player: AudioStreamPlayer = _players.get(id) as AudioStreamPlayer
	if player == null:
		player = AudioStreamPlayer.new()
		player.stream = load(str(def["file"])) as AudioStream
		player.bus = AppSettings.BUS_INTERFACE if bool(def.get("interface", false)) else AppSettings.BUS_SOUNDS
		add_child(player)
		_players[id] = player
	player.volume_db = float(def.get("db", 0.0)) + db
	player.pitch_scale = pitch
	player.stream_paused = false
	player.play(float(def.get("from", 0.0)))
	played.append(id)


func stop(id: String) -> void:
	if _players.has(id):
		(_players[id] as AudioStreamPlayer).stop()


func seconds_of(id: String) -> float:
	var def: Dictionary = (DataLoader.load_json(DATA) as Dictionary)[id] as Dictionary
	return (load(str(def["file"])) as AudioStream).get_length()


## Звук письма или сообщения.
func notice(id: String) -> void:
	if Rest.is_asleep() or DialogueManager.is_active():
		_held = id
		return
	if _since_notice < PACK_SECONDS:
		return
	_since_notice = 0.0
	play(id)


func _release() -> void:
	if _held.is_empty() or Rest.is_asleep() or DialogueManager.is_continuing():
		return
	var id: String = _held
	_held = ""
	notice(id)


## Новая игра или загрузка: где герой и что в гнезде, запоминаем молча.
func _look_around() -> void:
	_held = ""
	_heard_to = ""
	_place = Locations.current()
	_plugged = str(Room.inserted().get("uid", ""))


## Звук у реплики — поле узла `sound` (docs/tech/dialogue-format.md).
func _on_node_changed(_dialogue: String, _node: String) -> void:
	var run: DialogueRun = DialogueManager.current
	if run != null and run.node().has("sound"):
		play(str(run.node()["sound"]))


## Клик по двери: звук сразу, не дожидаясь, пока экран погаснет (разработчик, 25.12.2026).
func _on_passage_taken(to: String) -> void:
	_heard_to = to
	_play_passage(Locations.current(), to)


## Герой мог перейти и не кликом, а сюжетом: тогда звук — на входе.
func _on_location_entered(id: String) -> void:
	var from: String = _place
	_place = id
	var heard: bool = _heard_to == id
	_heard_to = ""
	if not heard and not _is_dark():
		_play_passage(from, id)


## Экран чёрный: «спустя полтора часа» или вырубание. Двери герой не открывал (разработчик, 25.12.2026).
func _is_dark() -> bool:
	var run: DialogueRun = DialogueManager.current
	return (run != null and run.node().has("fade")) or NeedsManager.is_pass_out_pending()


## Звук у прохода — поле `sound` в данных локации: смотрим, какой проход связывает два места.
func _play_passage(from: String, id: String) -> void:
	for object: Dictionary in Locations.def_of(from).get("objects", []) as Array:
		if str(object.get("to", "")) == id and object.has("sound"):
			play(str(object["sound"]))
			return


func _on_inventory_changed(container: String) -> void:
	if container != Inventory.PC:
		return
	var plugged: String = str(Room.inserted().get("uid", ""))
	if plugged == _plugged:
		return
	_plugged = plugged
	play("usb", UNPLUG_PITCH if plugged.is_empty() else 1.0)
