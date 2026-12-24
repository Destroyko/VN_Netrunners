class_name DialogueTypingSound
extends AudioStreamPlayer
## Звук набора текста: очень тихий мягкий стук, пока реплика печатается (docs/art/sound-list.md,
## «Звук текста»). Окно диалога сообщает, сколько букв стало видно; здесь решается, стучать ли.

const SOUND: String = "res://assets/audio/sfx_text_tick.wav"
## Стук на каждую четвёртую букву; пробелы и знаки не считаются.
const LETTERS_PER_TICK: int = 4
## Быстрый текст: стуков в секунду не больше этого, иначе они сливаются в треск.
const MAX_TICKS_PER_SECOND: float = 10.0
## Разброс, чтобы стук не был механическим: полутоны в обе стороны и насколько тише, дБ.
const PITCH_SPREAD: float = 1.5
const LOUDNESS_SPREAD: float = 2.5
## Мысль героя — тише сказанного вслух.
const THOUGHT_DB: float = -6.0

## Выключатель из настроек.
var enabled: bool = true
## Сколько раз стукнуло за реплику (для тестов).
var ticks: int = 0
var _text: String = ""
var _step: int = LETTERS_PER_TICK
var _base_db: float = 0.0


func _init() -> void:
	name = "TypingSound"
	stream = load(SOUND) as AudioStream
	bus = AppSettings.BUS_INTERFACE


## Началась реплика: `text` — как его видит игрок, без разметки.
func begin(text: String, chars_per_second: float, thought: bool) -> void:
	stop()
	ticks = 0
	_text = text
	_step = step_for(chars_per_second)
	_base_db = THOUGHT_DB if thought else 0.0


## Видимых знаков было `from`, стало `to`. За кадр — не больше одного стука.
func advance(from: int, to: int) -> void:
	if not enabled or not crosses_tick(_text, from, to, _step):
		return
	ticks += 1
	var rng: RandomNumberGenerator = Rng.stream("typing_sound")
	pitch_scale = pow(2.0, rng.randf_range(-PITCH_SPREAD, PITCH_SPREAD) / 12.0)
	volume_db = _base_db - rng.randf_range(0.0, LOUDNESS_SPREAD)
	play()


## Через сколько букв стучать при такой скорости текста.
static func step_for(chars_per_second: float) -> int:
	return maxi(LETTERS_PER_TICK, ceili(chars_per_second / MAX_TICKS_PER_SECOND))


## Есть ли среди знаков [from, to) буква, на которую приходится стук: первая и дальше каждая `step`-я.
static func crosses_tick(text: String, from: int, to: int, step: int) -> bool:
	var letters: int = 0
	for i: int in mini(to, text.length()):
		if not is_letter(text[i]):
			continue
		if i >= from and letters % step == 0:
			return true
		letters += 1
	return false


## Буква любого алфавита (у неё есть два регистра) или цифра.
static func is_letter(ch: String) -> bool:
	return ch.to_upper() != ch.to_lower() or ch.is_valid_int()
