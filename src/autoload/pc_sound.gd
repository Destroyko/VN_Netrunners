extends Node
## Звук своего ПК: раскрутка при включении, писк проверки железа и гул, пока он работает
## (docs/art/sound-list.md, «Запуск и гул»). Правил здесь нет: включён ли ПК, решает `PcPower`.
##
## Запуск и гул — один файл: сначала раскрутка, дальше отрезок, который играет по кругу (точки круга —
## в настройках импорта). Поэтому между ними нет стыка. Гул идёт мимо шины `PC`: она глохнет, когда
## герой отходит от стола, а системный блок в комнате слышно и тогда.
##
## Насколько слышно, зависит от места: за столом — в полную силу, в локации — поле `pc_sound` в её данных
## (дБ), нет поля — тишина.

const RUN_SOUND: String = "res://assets/audio/sfx_pc_run.wav"
const BEEP_SOUND: String = "res://assets/audio/sfx_pc_beep.wav"
## Где в файле кончается раскрутка и начинается гул.
const HUM_FROM: float = 2.8
## Писк — после щелчка кнопки, поверх раскрутки.
const BEEP_DELAY: float = 0.5
## Запись писка тихая, а звучит она поверх раскрутки.
const BEEP_DB: float = 6.0
const OFF_SOUND: String = "res://assets/audio/sfx_pc_off.wav"
const SILENT_DB: float = -80.0
## За столом гул через несколько секунд отходит на второй план, чтобы не утомлять.
const SETTLE_AFTER: float = 6.0
const SETTLE_SECONDS: float = 4.0
const SETTLED_DB: float = -5.0
## Смена места и выключение: доля громкости в секунду. Вентилятор затихает дольше.
const FADE_PER_SECOND: float = 2.5
## При выключении гул уступает записи затихания: конец гула в неё уже подмешан.
const CUT_PER_SECOND: float = 5.0
const STOP_PER_SECOND: float = 0.8

## Сколько раз пискнуло (для тестов).
var beeps: int = 0
var _run: AudioStreamPlayer
var _beep: AudioStreamPlayer
var _off: AudioStreamPlayer
## Питание сняли на этом кадре. Перезагрузка снимает его и сразу возвращает: ей затихание не нужно.
var _cut: bool = false
var _gain: float = 0.0
var _running: bool = false
var _at_desk: float = 0.0
## Писк ждёт: секунды после кнопки или, при перезагрузке, доля отрезка, которую занимает выключение.
var _beep_wait: float = -1.0
var _beep_share: float = -1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run = _player(RUN_SOUND)
	_beep = _player(BEEP_SOUND)
	_off = _player(OFF_SOUND)
	EventBus.pc_boot_started.connect(_on_boot_started)
	EventBus.pc_power_changed.connect(_on_power_changed)


func _player(path: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = load(path) as AudioStream
	player.bus = AppSettings.BUS_SOUNDS
	add_child(player)
	return player


## Слышно ли ПК сейчас.
func is_sounding() -> bool:
	return _run.playing


## Перезагрузка вентиляторы не останавливает: гул идёт дальше, пищит только новая проверка железа.
func _on_boot_started(_install: bool, minutes: int) -> void:
	if _running:
		var down: float = float((DataLoader.balance().get("pc", {}) as Dictionary).get("shutdown_minutes", 1))
		_beep_share = down / maxf(1.0, down + float(minutes))
		return
	_running = true
	_gain = db_to_linear(_place_db())
	_run.play()
	_beep_wait = BEEP_DELAY


## Система загрузилась — звук входа, не загрузилась — ошибки. Есть экран пароля — вход прозвучит после него.
func _on_power_changed(on: bool) -> void:
	if not on:
		_cut = true
		return
	var db: float = _place_db()
	if db <= SILENT_DB:
		return
	if not bool(Room.monitor(Filesystem.for_node(Network.HOME_ID))["desktop"]):
		GameSound.play("error", 1.0, db)
	elif not PcPassword.needs_setup() and not PcPassword.login_pending():
		GameSound.play("login", 1.0, db)


## Слышно ли, как ПК затихает (для тестов).
func is_stopping() -> bool:
	return _off.playing


func _process(delta: float) -> void:
	# На меню паузы ПК замирает вместе с игрой и продолжает с того же места.
	var held: bool = Clock.is_paused_by(PauseMenu.PAUSE_REASON)
	for player: AudioStreamPlayer in [_run, _beep, _off]:
		player.stream_paused = held
	if held:
		return
	var on: bool = PcPower.is_on() or PcPower.is_booting()
	if not on:
		_beep_wait = -1.0
		_beep_share = -1.0
		if _cut and _gain > 0.0:
			_off.volume_db = linear_to_db(_gain)
			_off.play()
	_cut = false
	_running = on
	_wait_for_beep(delta)
	var db: float = _place_db()
	_at_desk = _at_desk + delta if is_zero_approx(db) else 0.0
	if _at_desk > SETTLE_AFTER:
		db = lerpf(0.0, SETTLED_DB, minf(1.0, (_at_desk - SETTLE_AFTER) / SETTLE_SECONDS))
	var target: float = db_to_linear(db) if on and db > SILENT_DB else 0.0
	_gain = move_toward(_gain, target, delta * (FADE_PER_SECOND if on else CUT_PER_SECOND if _off.playing else STOP_PER_SECOND))
	if _gain <= 0.0:
		_run.stop()
		return
	_run.volume_db = linear_to_db(_gain)
	# Раскрутка была только при включении: вернулся в комнату, загрузил сейв — сразу ровный гул.
	if not _run.playing:
		_run.play(HUM_FROM)


func _wait_for_beep(delta: float) -> void:
	if _beep_wait > 0.0:
		_beep_wait -= delta
		if _beep_wait > 0.0:
			return
	elif _beep_share >= 0.0:
		if Clock.is_fast_forwarding() and Clock.fast_progress() < _beep_share:
			return
	else:
		return
	_beep_wait = -1.0
	_beep_share = -1.0
	beeps += 1
	var db: float = _place_db()
	if db > SILENT_DB:
		_beep.volume_db = db + BEEP_DB
		_beep.play()


## Громкость для места, где сейчас герой.
func _place_db() -> float:
	var scene: Node = get_tree().current_scene
	if scene is Desktop or BootOverlay.is_seated():
		return 0.0
	# Локация на экране, а не меню и не картинка из разговора во весь экран.
	if scene == null or not scene.has_method("monitor_screen_quad"):
		return SILENT_DB
	var run: DialogueRun = DialogueManager.current
	if run != null and not run.background.is_empty():
		return SILENT_DB
	return float(Locations.def_of(Locations.current()).get("pc_sound", SILENT_DB))
